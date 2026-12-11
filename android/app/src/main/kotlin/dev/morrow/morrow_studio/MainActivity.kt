package dev.morrow.morrow_studio

import io.flutter.embedding.android.FlutterActivity
import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val exportRequest = 4107
    private data class DocumentExport(
        val source: File,
        val bundle: Boolean,
        val result: MethodChannel.Result,
    )
    private var pendingExport: DocumentExport? = null
    private val fileWorker = Executors.newSingleThreadExecutor()
    private val workbench by lazy { AndroidWorkbenchNative(applicationContext) }
    private var workbenchChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        workbenchChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.morrow/android-workbench")
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    fileWorker.execute {
                        try {
                            val reply = when (call.method) {
                                "exists", "start" -> {
                                    val qualify = call.argument<Boolean>("qualify") == true
                                    check(!qualify || (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0)
                                    if (call.method == "exists") {
                                        workbench.exists(noBackupFilesDir, qualify)
                                    } else {
                                        workbench.start(noBackupFilesDir, call.argument<Boolean>("create") == true, qualify)
                                    }
                                }
                                "exchange" -> workbench.exchange(call.arguments as ByteArray)
                                "inspectLegacyCard" -> workbench.inspectLegacyCard(
                                    requireNotNull(call.argument<String>("card")),
                                    requireNotNull(call.argument<String>("operation")),
                                )
                                "stageAttachment" -> workbench.stageAttachment(
                                    requireNotNull(call.argument<String>("card")),
                                    requireNotNull(call.argument<String>("name")),
                                    requireNotNull(call.argument<String>("kind")),
                                    requireNotNull(call.argument<String>("path")),
                                    requireNotNull(call.argument<Number>("bytes")).toLong(),
                                )
                                "exportAttachment" -> workbench.exportAttachment(
                                    requireNotNull(call.argument<String>("card")),
                                    requireNotNull(call.argument<String>("asset")),
                                    requireNotNull(call.argument<String>("name")),
                                )
                                "renderAttachmentPdf" -> workbench.renderAttachmentPdf(
                                    requireNotNull(call.argument<String>("path")),
                                    requireNotNull(call.argument<Number>("index")).toInt(),
                                    requireNotNull(call.argument<Number>("bytes")).toLong(),
                                )
                                "close" -> workbench.close().let { null }
                                else -> {
                                    result.notImplemented()
                                    return@execute
                                }
                            }
                            result.success(reply)
                        } catch (error: Exception) {
                            result.error("workbench_failed", "Android 工作台操作失败。", error.message)
                        } catch (_: UnsatisfiedLinkError) {
                            result.error("workbench_unavailable", "Android 工作台宿主不可用。", null)
                        }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.morrow/android-audit")
            .setMethodCallHandler { call, result ->
                val qualify = call.method == "qualify"
                if (call.method != "open" && !qualify) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (qualify && (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) == 0) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val create = call.argument<Boolean>("create") == true
                fileWorker.execute {
                    try {
                        val status = AndroidAuditNative.check(noBackupFilesDir, create, qualify)
                        if (status <= 0) throw IllegalStateException("Invalid native audit result")
                        result.success(status)
                    } catch (error: AndroidAuditKey.Unavailable) {
                        result.error("audit_key_unavailable", error.message, null)
                    } catch (error: IllegalStateException) {
                        result.error("audit_open_failed", "Android 内容库验证失败，请保留原资料库。", error.message)
                    } catch (_: Exception) {
                        result.error("audit_key_unavailable", "Android 内容库保护材料无法打开。", null)
                    } catch (_: UnsatisfiedLinkError) {
                        result.error("audit_host_unavailable", "Android Rust 内容宿主不可用。", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.morrow/files")
            .setMethodCallHandler { call, result ->
                if (call.method != "open" && call.method != "export" && call.method != "exportDraft") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val requested = File(requireNotNull(call.argument<String>("path")))
                    val file = requested.canonicalFile
                    if (call.method == "exportDraft") {
                        val bundle = requireNotNull(call.argument<Boolean>("bundle"))
                        require(file == requested.absoluteFile && workbench.ownsDraftDocument(file, bundle))
                        val name = if (bundle) "morrow-draft-recovery.zip" else "morrow-draft-history.json"
                        val mime = if (bundle) "application/zip" else "application/json"
                        chooseExport(DocumentExport(file, bundle, result), name, mime)
                        return@setMethodCallHandler
                    }
                    val root = File(filesDir, "textures").canonicalFile
                    val previews = File(cacheDir, AndroidWorkbenchNative.PREVIEW_DIRECTORY).canonicalFile
                    val parent = file.parentFile
                    val draftAsset = parent != null && parent.parentFile == previews &&
                        parent.name.startsWith("drafts-") &&
                        file.name.matches(Regex("draft-(?:[0-9]+-[0-9]+\\.[a-z0-9]*|review-[0-9]+\\.bin)"))
                    require(file.isFile && (file.path.startsWith(root.path + File.separator) ||
                        (previews.parentFile == cacheDir.canonicalFile &&
                            (parent == previews || draftAsset)))) {
                        "已保存的附件不存在，请重新导入。"
                    }
                    val name = call.argument<String>("name")
                        ?.substringAfterLast('/')?.substringAfterLast('\\')
                        ?.takeIf { it.isNotBlank() } ?: file.name
                    val mime = MimeTypeMap.getSingleton()
                        .getMimeTypeFromExtension(name.substringAfterLast('.', file.extension).lowercase())
                        ?: "application/octet-stream"
                    if (call.method == "open") {
                        val uri = FileProvider.getUriForFile(
                            this, "$packageName.attachments", file, name
                        )
                        startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mime)
                            clipData = ClipData.newRawUri(name, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                        result.success(true)
                    } else {
                        chooseExport(DocumentExport(file, false, result), name, mime)
                    }
                } catch (error: android.content.ActivityNotFoundException) {
                    result.error("no_app", "没有可打开此文件的应用，请先另存附件。", null)
                } catch (error: Exception) {
                    result.error("file_error", "文件操作失败，请检查附件或存储空间。", null)
                }
            }
    }

    private fun chooseExport(export: DocumentExport, name: String, mime: String) {
        if (pendingExport != null) {
            export.result.error("busy", "请先完成当前另存操作。", null)
            return
        }
        pendingExport = export
        try {
            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, name)
            }, exportRequest)
        } catch (error: Exception) {
            pendingExport = null
            throw error
        }
    }

    @Deprecated("Required for the document picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != exportRequest) return
        val pending = pendingExport ?: return
        pendingExport = null
        val destination = data?.data
        if (resultCode != Activity.RESULT_OK || destination == null) {
            pending.result.success(false)
            return
        }
        // Large CAD/media attachments must not block the Android UI thread.
        fileWorker.execute {
            try {
                val output = contentResolver.openOutputStream(destination, "wt")
                    ?: error("Cannot write destination")
                if (pending.bundle) {
                    writeDraftBundle(pending.source, output)
                } else {
                    output.use { sink -> pending.source.inputStream().use { it.copyTo(sink) } }
                }
                runOnUiThread { pending.result.success(true) }
            } catch (error: Exception) {
                runOnUiThread {
                    pending.result.error("export_failed", "另存失败，请检查目标位置与可用空间。", null)
                }
            }
        }
    }

    override fun onDestroy() {
        pendingExport?.result?.error("cancelled", "文件操作已取消，请重试。", null)
        pendingExport = null
        workbenchChannel?.setMethodCallHandler(null)
        fileWorker.execute {
            runCatching { workbench.close() }.onFailure {
                Log.e("MorrowWorkbench", "Android workbench shutdown failed", it)
            }
        }
        fileWorker.shutdown()
        super.onDestroy()
    }
}
