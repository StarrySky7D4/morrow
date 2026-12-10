package dev.morrow.morrow_studio

import android.content.Context
import android.util.Log
import androidx.annotation.Keep
import java.io.File

/** Each instance is used only from the Activity's single owner worker. */
internal class AndroidWorkbenchNative(context: Context) {
    private var lease: AndroidAuditKey.Lease? = null
    private val runner = AndroidIsolatedRunner(context)
    private var qualifyRunner = false

    private external fun startHost(directory: String, seed: ByteArray, create: Boolean, qualify: Boolean)
    private external fun exchangeHost(frame: ByteArray): ByteArray
    private external fun finishHost()

    // The native owner calls this only after forming a bounded Studio invocation.
    @Keep
    @Suppress("unused")
    private fun runStudioTask(task: ByteArray, digest: String): ByteArray? = try {
        runner.run(task, digest, qualifyRunner)
    } catch (error: Exception) {
        Log.w("MorrowAndroidRunner", "Isolated studio task failed", error)
        null
    }

    private fun library(qualify: Boolean) = if (qualify) {
        AndroidAuditKey.Library.WORKBENCH_QUALIFICATION
    } else {
        AndroidAuditKey.Library.WORKBENCH
    }

    fun exists(noBackupFilesDir: File, qualify: Boolean): Boolean =
        File(noBackupFilesDir, library(qualify).directory).exists()

    fun start(noBackupFilesDir: File, create: Boolean, qualify: Boolean) {
        check(lease == null) { "Android 内容库正在使用。" }
        System.loadLibrary("morrow_android_host")
        val acquired = AndroidAuditKey.acquire(noBackupFilesDir, create, library(qualify))
        try {
            val material = acquired.material
            startHost(material.directory, material.seed, material.create, qualify)
            lease = acquired
            qualifyRunner = qualify
        } catch (error: Throwable) {
            runCatching { acquired.close() }.exceptionOrNull()?.let(error::addSuppressed)
            throw error
        } finally {
            acquired.material.seed.fill(0)
        }
    }

    fun exchange(frame: ByteArray): ByteArray {
        check(lease != null) { "Android 内容库尚未打开。" }
        return exchangeHost(frame)
    }

    fun close() {
        val acquired = lease ?: return
        lease = null
        qualifyRunner = false
        acquired.use { finishHost() }
    }
}
