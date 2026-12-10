package dev.morrow.morrow_studio

import android.os.Bundle
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.util.Log
import java.io.Closeable
import java.io.File
import java.net.InetAddress
import java.net.ServerSocket

/** The debug qualification checks access to temporary resources owned by this app. */
internal class AndroidRunnerQualification private constructor(
    private val file: File,
    private val listener: ServerSocket,
) : Closeable {
    fun attach(bundle: Bundle) {
        bundle.putString(AndroidRunnerMessage.PROBE_FILE, file.path)
        bundle.putInt(AndroidRunnerMessage.PROBE_PORT, listener.localPort)
    }

    fun verifyPresent() {
        check(file.readText() == FIXTURE)
    }

    override fun close() {
        try {
            listener.close()
        } finally {
            file.delete()
        }
    }

    companion object {
        private val loopback = InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1))
        private val probeName = Regex("morrow-runner-[0-9]+\\.probe")
        private const val FIXTURE = "private synthetic fixture"

        fun open(cache: File): AndroidRunnerQualification {
            val file = File.createTempFile("morrow-runner-", ".probe", cache)
            try {
                file.writeText(FIXTURE)
                return AndroidRunnerQualification(file.canonicalFile, ServerSocket(0, 1, loopback))
            } catch (error: Exception) {
                file.delete()
                throw error
            }
        }

        fun verify(packageName: String, filePath: String, port: Int) {
            val privateFile = File(filePath)
            require(privateFile.isAbsolute && probeName.matches(privateFile.name) &&
                privateFile.parentFile?.name == "cache" &&
                privateFile.parentFile?.parentFile?.name == packageName && port in 1..65535)
            // Android may omit the host's private directory from this mount namespace.
            val fileDenied = permissionDenied(allowHiddenPath = true) {
                Os.close(Os.open(privateFile.path, OsConstants.O_RDONLY, 0))
            }
            val socketDenied = permissionDenied {
                val socket = Os.socket(OsConstants.AF_INET, OsConstants.SOCK_STREAM, 0)
                try {
                    Os.connect(socket, loopback, port)
                } finally {
                    Os.close(socket)
                }
            }
            check(fileDenied && socketDenied) { "Isolated sandbox probe failed: file=$fileDenied socket=$socketDenied" }
            Log.i("MorrowAndroidRunner", "Isolated studio process was denied private file and socket access")
        }

        private fun permissionDenied(allowHiddenPath: Boolean = false, attempt: () -> Unit): Boolean = try {
            attempt()
            false
        } catch (error: ErrnoException) {
            if (error.errno != OsConstants.EACCES && error.errno != OsConstants.EPERM &&
                !(allowHiddenPath && error.errno == OsConstants.ENOENT)) throw error
            true
        }
    }
}
