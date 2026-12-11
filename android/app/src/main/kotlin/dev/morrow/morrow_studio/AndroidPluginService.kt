package dev.morrow.morrow_studio

import android.Manifest
import android.app.Service
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.ParcelFileDescriptor
import android.os.Process
import android.util.Log
import java.util.concurrent.Executors

class AndroidPluginService : Service() {
    private val worker = Executors.newSingleThreadExecutor()
    private var received = false
    private val endpoint = Messenger(Handler(Looper.getMainLooper(), ::receive))

    private external fun executeTask(expectedDigest: String, task: ByteArray): ByteArray

    override fun onBind(intent: Intent): IBinder? = endpoint.binder.takeIf {
        Process.isIsolated() && checkSelfPermission(Manifest.permission.INTERNET) != PackageManager.PERMISSION_GRANTED
    }

    private fun receive(message: Message): Boolean {
        if (received || message.sendingUid != applicationInfo.uid) return true
        val callback = message.replyTo ?: return true
        val generation = message.data.getString(AndroidRunnerMessage.GENERATION) ?: return true
        if (generation.length != 32) return true
        if (message.what == AndroidRunnerMessage.PDF_PAGE) {
            receivePdf(message.data, generation, callback)
            return true
        }
        if (message.what != AndroidRunnerMessage.RUN) return true
        val digest = message.data.getString(AndroidRunnerMessage.DIGEST) ?: return true
        val task = message.data.getByteArray(AndroidRunnerMessage.FRAME) ?: return true
        val probePath = message.data.getString(AndroidRunnerMessage.PROBE_FILE)
        val probePort = message.data.getInt(AndroidRunnerMessage.PROBE_PORT)
        if (digest.length != 64 || task.size !in 1..AndroidRunnerMessage.MAX_FRAME_BYTES) return true
        received = true
        worker.execute {
            val result = try {
                if (probePath != null || probePort != 0) {
                    check((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0)
                    AndroidRunnerQualification.verify(packageName, requireNotNull(probePath), probePort)
                }
                System.loadLibrary("morrow_android_runner")
                executeTask(digest, task)
            } catch (error: Exception) {
                Log.w("MorrowAndroidRunner", "Isolated workbench task rejected", error)
                null
            } catch (error: LinkageError) {
                Log.w("MorrowAndroidRunner", "Isolated workbench engine unavailable", error)
                null
            }
            val response = Message.obtain().apply {
                what = AndroidRunnerMessage.FINISHED
                data = Bundle().apply {
                    putString(AndroidRunnerMessage.GENERATION, generation)
                    putString(AndroidRunnerMessage.DIGEST, digest)
                    putByteArray(AndroidRunnerMessage.FRAME, result)
                }
            }
            send(callback, response)
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun receivePdf(data: Bundle, generation: String, callback: Messenger) {
        val document = data.getParcelable<ParcelFileDescriptor>(AndroidRunnerMessage.DOCUMENT) ?: return
        val index = data.getInt(AndroidRunnerMessage.PAGE_INDEX, -1)
        received = true
        worker.execute {
            val result = try {
                AndroidPdfPage.render(document, index)
            } catch (_: Exception) {
                Bundle()
            }
            result.putString(AndroidRunnerMessage.GENERATION, generation)
            send(callback, Message.obtain().apply {
                what = AndroidRunnerMessage.PDF_FINISHED
                this.data = result
            })
        }
    }

    private fun send(callback: Messenger, response: Message) {
        try {
            callback.send(response)
        } catch (_: android.os.RemoteException) {
            // The Activity stopped waiting before the task completed.
        }
    }

    override fun onDestroy() {
        worker.shutdownNow()
        super.onDestroy()
    }
}
