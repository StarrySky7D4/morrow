package dev.morrow.morrow_studio

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.DataInputStream
import java.io.File
import java.io.FileOutputStream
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

    class Material(val directory: String, val seed: ByteArray, val create: Boolean)
    class Unavailable(message: String) : Exception(message)

    fun <T> withMaterial(noBackupFilesDir: File, create: Boolean, qualify: Boolean, operation: (Material) -> T): T {
        val name = if (qualify) "rust-audit-qualification-2" else "rust-workbench-audited"
        val alias = if (qualify) "$ALIAS.qualification.2" else ALIAS
        val root = File(noBackupFilesDir, name)
        if (!root.isDirectory && !(create && root.mkdirs())) {
            throw Unavailable("Android 内容库目录缺失或不可用。")
        }
        // Hold the platform lock while Rust opens, writes, seals and closes the database.
        return FileOutputStream(File(root, "owner.lock"), true).channel.use { channel ->
            val lease = try {
                channel.tryLock()
            } catch (_: OverlappingFileLockException) {
                null
            } ?: throw Unavailable("Android 内容库正在使用。")
            lease.use {
                val material = openLocked(root, alias, create)
                try {
                    operation(material)
                } finally {
                    material.seed.fill(0)
                }
            }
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
