package dev.morrow.morrow_studio

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

/** Renders one selected page inside the file- and network-isolated service. */
internal object AndroidPdfPage {
    private const val MAX_DIMENSION = 1200
    private const val MAX_TEXT = 12000

    fun render(document: ParcelFileDescriptor, index: Int): Bundle {
        val renderer = try {
            PdfRenderer(document)
        } catch (error: Exception) {
            document.close()
            throw error
        }
        return renderer.use { pdf ->
            require(index in 0 until pdf.pageCount)
            pdf.openPage(index).use { page ->
                val scale = minOf(3.0, MAX_DIMENSION.toDouble() / maxOf(page.width, page.height))
                val width = (page.width * scale).roundToInt().coerceIn(1, MAX_DIMENSION)
                val height = (page.height * scale).roundToInt().coerceIn(1, MAX_DIMENSION)
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                try {
                    bitmap.eraseColor(Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    val output = ByteArrayOutputStream()
                    for (quality in intArrayOf(85, 65, 45)) {
                        output.reset()
                        check(bitmap.compress(Bitmap.CompressFormat.JPEG, quality, output))
                        if (output.size() <= AndroidRunnerMessage.MAX_PAGE_IMAGE_BYTES) break
                    }
                    check(output.size() <= AndroidRunnerMessage.MAX_PAGE_IMAGE_BYTES)
                    val text = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                        buildString {
                            for (entry in page.textContents) {
                                if (length == MAX_TEXT) break
                                if (isNotEmpty()) append('\n')
                                append(entry.text.take(MAX_TEXT - length))
                            }
                            if (isNotEmpty() && last().isHighSurrogate()) setLength(length - 1)
                        }
                    } else {
                        ""
                    }
                    Bundle().apply {
                        putInt(AndroidRunnerMessage.PAGE_COUNT, pdf.pageCount)
                        putString(AndroidRunnerMessage.PAGE_TEXT, text)
                        putByteArray(AndroidRunnerMessage.PAGE_IMAGE, output.toByteArray())
                    }
                } finally {
                    bitmap.recycle()
                }
            }
        }
    }
}
