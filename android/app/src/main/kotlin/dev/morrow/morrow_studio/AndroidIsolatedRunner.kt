package dev.morrow.morrow_studio

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Message
import android.os.Messenger
import android.os.ParcelFileDescriptor
import android.os.Process
import android.util.Log
import java.util.UUID
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

internal object AndroidRunnerMessage {
    const val RUN = 1
    const val FINISHED = 2
    const val PDF_PAGE = 3
    const val PDF_FINISHED = 4
    const val MAX_FRAME_BYTES = 128 * 1024
    const val MAX_RESULT_BYTES = MAX_FRAME_BYTES + 8
    const val GENERATION = "generation"
    const val DIGEST = "digest"
    const val FRAME = "frame"
    const val PROBE_FILE = "probeFile"
    const val PROBE_PORT = "probePort"
    const val DOCUMENT = "document"
    const val PAGE_INDEX = "pageIndex"
    const val PAGE_COUNT = "pageCount"
    const val PAGE_TEXT = "pageText"
    const val PAGE_IMAGE = "pageImage"
    const val MAX_PAGE_IMAGE_BYTES = 384 * 1024
}

/** A fresh callback and isolated instance carry exactly one read-only task. */
internal class AndroidIsolatedRunner(private val context: Context) {
    fun run(task: ByteArray, digest: String, qualify: Boolean): ByteArray {
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) { "Isolated workbench tasks require API 29" }
        require(task.size in 1..AndroidRunnerMessage.MAX_FRAME_BYTES)
        return if (qualify) {
            AndroidRunnerQualification.open(context.cacheDir).use {
                it.verifyPresent()
                runBound(task, digest, it).also { _ -> it.verifyPresent() }
            }
        } else {
            runBound(task, digest, null)
        }
    }

    private fun runBound(task: ByteArray, digest: String, qualification: AndroidRunnerQualification?): ByteArray {
        return exchange(AndroidRunnerMessage.RUN, AndroidRunnerMessage.FINISHED, digest, {
            putByteArray(AndroidRunnerMessage.FRAME, task)
            qualification?.attach(this)
        }) { reply, uid ->
            val completion = reply.getByteArray(AndroidRunnerMessage.FRAME)
            check(completion != null && completion.size in 9..AndroidRunnerMessage.MAX_RESULT_BYTES)
            Log.i("MorrowAndroidRunner", "Workbench task completed with host UID ${Process.myUid()} and isolated UID $uid")
            completion
        }
    }

    fun renderPdf(document: ParcelFileDescriptor, index: Int): Map<String, Any> {
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
        return exchange(AndroidRunnerMessage.PDF_PAGE, AndroidRunnerMessage.PDF_FINISHED, null, {
            putParcelable(AndroidRunnerMessage.DOCUMENT, document)
            putInt(AndroidRunnerMessage.PAGE_INDEX, index)
        }) { reply, uid ->
            val count = reply.getInt(AndroidRunnerMessage.PAGE_COUNT)
            val text = reply.getString(AndroidRunnerMessage.PAGE_TEXT)
            val image = reply.getByteArray(AndroidRunnerMessage.PAGE_IMAGE)
            check(count > index && text != null && text.length <= 12000 &&
                image != null && image.size in 1..AndroidRunnerMessage.MAX_PAGE_IMAGE_BYTES)
            Log.i("MorrowAndroidRunner", "PDF page rendered with host UID ${Process.myUid()} and isolated UID $uid")
            mapOf("pages" to count, "text" to text, "image" to image)
        }
    }

    private fun <T> exchange(
        requestKind: Int,
        resultKind: Int,
        digest: String?,
        write: Bundle.() -> Unit,
        read: (Bundle, Int) -> T,
    ): T {
        val generation = UUID.randomUUID().toString().replace("-", "")
        val answer = CompletableFuture<T>()
        val callback = Messenger(Handler(context.mainLooper) { message ->
            if (!answer.isDone && message.what == resultKind &&
                message.sendingUid >= 0 && message.sendingUid != Process.myUid() &&
                message.data.getString(AndroidRunnerMessage.GENERATION) == generation &&
                message.data.getString(AndroidRunnerMessage.DIGEST) == digest
            ) {
                try {
                    answer.complete(read(message.data, message.sendingUid))
                } catch (error: Exception) {
                    answer.completeExceptionally(error)
                }
            }
            true
        })
        val connection = object : ServiceConnection {
            private var sent = false

            override fun onServiceConnected(name: ComponentName, service: IBinder) {
                if (sent || answer.isDone) return
                sent = true
                val request = Message.obtain().apply {
                    what = requestKind
                    replyTo = callback
                    data = Bundle().apply {
                        putString(AndroidRunnerMessage.GENERATION, generation)
                        putString(AndroidRunnerMessage.DIGEST, digest)
                        write()
                    }
                }
                try {
                    Messenger(service).send(request)
                } catch (error: Exception) {
                    answer.completeExceptionally(error)
                }
            }

            override fun onServiceDisconnected(name: ComponentName) = disconnected()
            override fun onBindingDied(name: ComponentName) = disconnected()
            override fun onNullBinding(name: ComponentName) = disconnected()

            private fun disconnected() {
                answer.completeExceptionally(IllegalStateException("Isolated workbench service disconnected"))
            }
        }
        try {
            val accepted = context.bindIsolatedService(
                Intent(context, AndroidPluginService::class.java), Context.BIND_AUTO_CREATE,
                generation, context.mainExecutor, connection,
            )
            check(accepted) { "Isolated workbench service binding rejected" }
            return answer.get(15, TimeUnit.SECONDS)
        } finally {
            answer.cancel(false)
            try {
                context.unbindService(connection)
            } catch (_: IllegalArgumentException) {
                // The system did not register this connection.
            }
        }
    }
}
