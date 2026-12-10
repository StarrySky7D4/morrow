package dev.morrow.morrow_studio

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.Closeable
import java.io.DataInputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.channels.FileLock
import java.nio.channels.OverlappingFileLockException
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Trusted app bootstrap owns the wrapped seed. Key material stays in this process. */
internal object AndroidAuditKey {
    private const val PROVIDER = "AndroidKeyStore"
    private const val ALIAS = "dev.morrow.workbench.audit.v1"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val NONCE_BYTES = 12
    private const val SEED_BYTES = 32
    private const val TAG_BYTES = 16
    private val domain = "dev.morrow.workbench.audit-seed.v1".toByteArray(Charsets.UTF_8)
    private val leasedRoots = mutableSetOf<File>()

    class Material(val directory: String, val seed: ByteArray, val create: Boolean)
    class Unavailable(message: String) : Exception(message)

    enum class Library(val directory: String, val alias: String) {
        WORKBENCH("rust-workbench-audited", ALIAS),
        AUDIT_QUALIFICATION("rust-audit-qualification-2", "$ALIAS.qualification.2"),
        WORKBENCH_QUALIFICATION("rust-workbench-qualification-2", "$ALIAS.workbench-qualification.2"),
    }

    class Lease(
        private val root: File,
        private val stream: FileOutputStream,
        private val lock: FileLock,
        val material: Material,
    ) : Closeable {
        override fun close() {
            material.seed.fill(0)
            try {
                lock.release()
            } finally {
                try {
                    stream.close()
                } finally {
                    synchronized(leasedRoots) { leasedRoots.remove(root) }
                }
            }
        }
    }

    fun <T> withMaterial(noBackupFilesDir: File, create: Boolean, qualify: Boolean, operation: (Material) -> T): T {
        val library = if (qualify) Library.AUDIT_QUALIFICATION else Library.WORKBENCH
        return acquire(noBackupFilesDir, create, library).use { operation(it.material) }
    }

    fun acquire(noBackupFilesDir: File, create: Boolean, library: Library): Lease {
        val root = File(noBackupFilesDir, library.directory).canonicalFile
        if (!root.isDirectory && !(create && root.mkdirs())) {
            throw Unavailable("Android 内容库目录缺失或不可用。")
        }
        // Closing a second channel for the same file can release process-wide locks.
        if (!synchronized(leasedRoots) { leasedRoots.add(root) }) {
            throw Unavailable("Android 内容库正在使用。")
        }
        try {
            val stream = FileOutputStream(File(root, "owner.lock"), true)
            try {
                val lock = try {
                    stream.channel.tryLock()
                } catch (_: OverlappingFileLockException) {
                    null
                } ?: throw Unavailable("Android 内容库正在使用。")
                return Lease(root, stream, lock, openLocked(root, library.alias, create))
            } catch (error: Throwable) {
                runCatching { stream.close() }.exceptionOrNull()?.let(error::addSuppressed)
                throw error
            }
        } catch (error: Throwable) {
            synchronized(leasedRoots) { leasedRoots.remove(root) }
            throw error
        }
    }

    private fun openLocked(root: File, alias: String, create: Boolean): Material {
        val keys = KeyStore.getInstance(PROVIDER).apply { load(null) }
        val protectedSeed = AtomicFile(File(root, "audit-seed-v1"))
        val database = File(root, "workbench.db")
        val existingSeed = protectedSeed.baseFile.exists() || File(root, "audit-seed-v1.bak").exists()

        if (database.exists()) {
            if (!existingSeed || !keys.containsAlias(alias)) {
                throw Unavailable("Android 内容库保护密钥缺失，请保留原资料库。")
            }
            val key = checkNotNull(keys.getKey(alias, null) as? SecretKey)
            val sealed = ByteArray(NONCE_BYTES + SEED_BYTES + TAG_BYTES)
            DataInputStream(protectedSeed.openRead()).use {
                it.readFully(sealed)
                if (it.read() != -1) throw Unavailable("Android 内容库保护密钥格式无效。")
            }
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(8 * TAG_BYTES, sealed, 0, NONCE_BYTES))
            cipher.updateAAD(domain)
            return Material(root.canonicalPath, cipher.doFinal(sealed, NONCE_BYTES, sealed.size - NONCE_BYTES), false)
        }

        if (!create || existingSeed || keys.containsAlias(alias)) {
            throw Unavailable("Android 内容库尚未建立，或数据库与保护密钥状态不一致。")
        }
        val key = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build())
        }.generateKey()
        val seed = ByteArray(SEED_BYTES).also { SecureRandom().nextBytes(it) }
        try {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, key)
            cipher.updateAAD(domain)
            check(cipher.iv.size == NONCE_BYTES)
            val wrapped = cipher.doFinal(seed)
            val output = protectedSeed.startWrite()
            try {
                output.write(cipher.iv)
                output.write(wrapped)
                output.fd.sync()
                protectedSeed.finishWrite(output)
            } catch (error: Exception) {
                protectedSeed.failWrite(output)
                throw error
            }
            return Material(root.canonicalPath, seed, true)
        } catch (error: Exception) {
            seed.fill(0)
            throw error
        }
    }
}
