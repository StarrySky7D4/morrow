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
import android.os.Process
import android.util.Log
import java.util.UUID
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

internal object AndroidRunnerMessage {
    const val RUN = 1
    const val FINISHED = 2
    const val MAX_FRAME_BYTES = 128 * 1024
    const val MAX_RESULT_BYTES = MAX_FRAME_BYTES + 8
    const val GENERATION = "generation"
    const val DIGEST = "digest"
    const val FRAME = "frame"
    const val PROBE_FILE = "probeFile"
    const val PROBE_PORT = "probePort"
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
        val generation = UUID.randomUUID().toString().replace("-", "")
        val answer = CompletableFuture<ByteArray>()
        val callback = Messenger(Handler(context.mainLooper) { message ->
            if (!answer.isDone && message.what == AndroidRunnerMessage.FINISHED &&
                message.sendingUid >= 0 && message.sendingUid != Process.myUid() &&
                message.data.getString(AndroidRunnerMessage.GENERATION) == generation &&
                message.data.getString(AndroidRunnerMessage.DIGEST) == digest
            ) {
                val completion = message.data.getByteArray(AndroidRunnerMessage.FRAME)
                if (completion != null && completion.size in 9..AndroidRunnerMessage.MAX_RESULT_BYTES) {
                    Log.i("MorrowAndroidRunner", "Workbench task completed with host UID ${Process.myUid()} and isolated UID ${message.sendingUid}")
                    answer.complete(completion)
                } else {
                    answer.completeExceptionally(IllegalStateException("Isolated workbench task returned no completion"))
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
                    what = AndroidRunnerMessage.RUN
                    replyTo = callback
                    data = Bundle().apply {
                        putString(AndroidRunnerMessage.GENERATION, generation)
                        putString(AndroidRunnerMessage.DIGEST, digest)
                        putByteArray(AndroidRunnerMessage.FRAME, task)
                        qualification?.attach(this)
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
