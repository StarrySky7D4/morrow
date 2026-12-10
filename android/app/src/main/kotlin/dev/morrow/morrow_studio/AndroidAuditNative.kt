package dev.morrow.morrow_studio

import java.io.File

internal object AndroidAuditNative {
    private val loaded by lazy { System.loadLibrary("morrow_android_host") }

    private external fun openLibrary(directory: String, seed: ByteArray, create: Boolean, qualify: Boolean): Int

    fun check(noBackupFilesDir: File, create: Boolean, qualify: Boolean): Int {
        loaded
        return AndroidAuditKey.withMaterial(noBackupFilesDir, create, qualify) { material ->
            openLibrary(material.directory, material.seed, material.create, qualify)
        }
    }
}
