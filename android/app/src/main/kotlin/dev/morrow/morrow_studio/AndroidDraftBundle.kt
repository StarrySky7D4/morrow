package dev.morrow.morrow_studio

import java.io.File
import java.io.OutputStream
import java.security.DigestInputStream
import java.security.MessageDigest
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.json.JSONObject

/** Write a verified recovery bundle to the document selected by the user. */
internal fun writeDraftBundle(directory: File, destination: OutputStream) {
    ZipOutputStream(destination).use { zip ->
        val manifest = bundleFile(directory, "manifest.json").readBytes()
        val copy = JSONObject(String(manifest, Charsets.UTF_8))
        require(copy.getInt("schema") == 1 && copy.getBoolean("complete") &&
            copy.getBoolean("read_only_recovery_copy"))
        val files = copy.getJSONArray("files")
        val names = mutableSetOf<String>()
        val assetName = Regex("asset-(?:[0-9]|1[0-9])\\.bin")
        for (index in 0 until files.length()) {
            val entry = files.getJSONObject(index)
            val name = entry.getString("file")
            require(names.add(name) && (name == "request.capnp" || name == "raw-values.json" ||
                name == "capture.pb" || name.matches(assetName)))
            val file = bundleFile(directory, name)
            val expectedBytes = entry.getLong("bytes")
            require(file.length() == expectedBytes)
            val digest = MessageDigest.getInstance("SHA-256")
            zip.putNextEntry(ZipEntry(name))
            val copied = DigestInputStream(file.inputStream(), digest).use { it.copyTo(zip) }
            val sha256 = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
            require(copied == expectedBytes && sha256 == entry.getString("sha256"))
            zip.closeEntry()
        }
        require("request.capnp" in names && "raw-values.json" in names)
        // Publish the manifest only after all declared entries are verified.
        zip.putNextEntry(ZipEntry("manifest.json"))
        zip.write(manifest)
        zip.closeEntry()
    }
}

private fun bundleFile(directory: File, name: String): File {
    val file = File(directory, name)
    require(file.isFile && file.canonicalFile == file && file.parentFile == directory)
    return file
}
