package dev.morrow.morrow_studio

import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.annotation.Keep
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.UUID

/** Each instance is used only from the Activity's single owner worker. */
internal class AndroidWorkbenchNative(private val context: Context) {
    private var lease: AndroidAuditKey.Lease? = null
    private val runner = AndroidIsolatedRunner(context)
    private var qualifyRunner = false
    @Volatile private var draftCache: File? = null

    private external fun startHost(directory: String, seed: ByteArray, create: Boolean, qualify: Boolean, canRunGuest: Boolean)
    private external fun exchangeHost(frame: ByteArray, draftCache: String): ByteArray
    private external fun legacyCardStatus(card: String, operation: String): String
    private external fun stageFile(card: String, name: String, kind: String, path: String, bytes: Long): String
    private external fun exportFile(card: String, attachment: String, path: String): ByteArray
    private external fun finishHost()

    @Keep
    @Suppress("unused")
    private fun cryptWorkbenchCredential(packed: ByteArray, decrypt: Boolean, qualify: Boolean): ByteArray {
        try {
            return AndroidCredentialKey.crypt(packed, decrypt, qualify)
        } finally {
            packed.fill(0)
        }
    }

    // The native owner calls this only after validating the bounded invocation.
    @Keep
    @Suppress("unused")
    private fun runWorkbenchTask(task: ByteArray, digest: String): ByteArray? = try {
        runner.run(task, digest, qualifyRunner)
    } catch (error: Exception) {
        Log.w("MorrowAndroidRunner", "Isolated workbench task failed", error)
        null
    }

    private fun library(qualify: Boolean) = if (qualify) {
        AndroidAuditKey.Library.WORKBENCH_QUALIFICATION
    } else {
        AndroidAuditKey.Library.WORKBENCH
    }

    fun exists(noBackupFilesDir: File, qualify: Boolean): Boolean =
        File(noBackupFilesDir, library(qualify).directory).exists()

    fun start(noBackupFilesDir: File, create: Boolean, qualify: Boolean): Map<String, String?> {
        check(lease == null) { "Android 内容库正在使用。" }
        System.loadLibrary("morrow_android_host")
        val acquired = AndroidAuditKey.acquire(noBackupFilesDir, create, library(qualify))
        try {
            val previews = File(context.cacheDir, PREVIEW_DIRECTORY).canonicalFile
            require(previews.parentFile == context.cacheDir.canonicalFile &&
                (previews.isDirectory || previews.mkdirs()))
            val cache = File(previews, "drafts-${UUID.randomUUID()}")
            check(cache.mkdir()) { "无法创建草稿临时目录。" }
            draftCache = cache
            val material = acquired.material
            val canRunGuest = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
            startHost(material.directory, material.seed, material.create, qualify, canRunGuest)
            lease = acquired
            qualifyRunner = qualify
            return mapOf(
                "draftCache" to cache.path,
                "codexLibrary" to material.directory.takeIf { canRunGuest },
            )
        } catch (error: Throwable) {
            runCatching { acquired.close() }.exceptionOrNull()?.let(error::addSuppressed)
            throw error
        } finally {
            acquired.material.seed.fill(0)
        }
    }

    fun exchange(frame: ByteArray): ByteArray {
        check(lease != null) { "Android 内容库尚未打开。" }
        try {
            return exchangeHost(frame, checkNotNull(draftCache).path)
        } finally {
            frame.fill(0)
        }
    }

    fun ownsDraftDocument(file: File, bundle: Boolean): Boolean {
        val cache = draftCache ?: return false
        return file.parentFile == cache && if (bundle) {
            file.isDirectory && file.name.matches(Regex("draft-bundle-[A-Za-z0-9_-]+"))
        } else {
            file.isFile && file.name.matches(Regex("draft-history-[0-9]+\\.json"))
        }
    }

    fun inspectLegacyCard(card: String, operation: String): String {
        check(lease != null) { "Android 内容库尚未打开。" }
        return legacyCardStatus(card, operation)
    }

    fun stageAttachment(card: String, name: String, kind: String, path: String, bytes: Long): String {
        check(lease != null) { "Android 内容库尚未打开。" }
        require(name.isNotBlank()) { "附件文件名不可用，请重新选择。" }
        val root = File(context.filesDir, "textures/workbench-selected").canonicalFile
        val selected = File(path).canonicalFile
        require(root.parentFile == File(context.filesDir, "textures").canonicalFile &&
            selected.parentFile?.parentFile == root && selected.isFile) {
            "附件来源无效，请重新选择。"
        }
        return stageFile(card, name, kind, selected.path, bytes)
    }

    fun exportAttachment(card: String, attachment: String, name: String): Map<String, Any> {
        check(lease != null) { "Android 内容库尚未打开。" }
        val root = File(context.cacheDir, PREVIEW_DIRECTORY).canonicalFile
        require(root.parentFile == context.cacheDir.canonicalFile && (root.isDirectory || root.mkdirs()))
        val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
            .takeIf { it.matches(Regex("[a-z0-9]{1,16}")) } ?: "bin"
        val file = File(root, "${UUID.randomUUID()}.$extension")
        val receipt = exportFile(card, attachment, file.path)
        check(receipt.size == 40)
        return mapOf(
            "path" to file.path,
            "bytes" to ByteBuffer.wrap(receipt).order(ByteOrder.LITTLE_ENDIAN).long,
            "sha256" to receipt.drop(8).joinToString("") { "%02x".format(it.toInt() and 0xff) },
        )
    }

    fun renderAttachmentPdf(path: String, index: Int, expectedBytes: Long): Map<String, Any> {
        check(lease != null)
        val root = File(context.cacheDir, PREVIEW_DIRECTORY).canonicalFile
        val requested = File(path)
        val file = requested.canonicalFile
        require(root.parentFile == context.cacheDir.canonicalFile &&
            file == requested.absoluteFile && file.parentFile == root &&
            file.name.matches(Regex("[0-9a-f-]{36}\\.pdf")) && file.isFile &&
            expectedBytes in 1L..(200L * 1024 * 1024) && index >= 0)
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use {
            require(it.statSize == expectedBytes)
            runner.renderPdf(it, index)
        }
    }

    fun close() {
        val acquired = lease ?: return
        lease = null
        qualifyRunner = false
        draftCache = null
        acquired.use { finishHost() }
    }

    companion object {
        const val PREVIEW_DIRECTORY = "workbench-previews"
    }
}
