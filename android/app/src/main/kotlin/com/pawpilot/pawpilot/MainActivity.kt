package com.pawpilot.pawpilot

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Reads the text of a bill photo or PDF on the phone (ML Kit bundled model, no internet).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petlee/bill_reader").setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            if (call.method != "read" || path == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            worker.execute {
                val lines = try {
                    if (path.lowercase().endsWith(".pdf")) readPdf(path) else readImage(path)
                } catch (e: Exception) {
                    emptyList()
                }
                Handler(Looper.getMainLooper()).post { result.success(lines) }
            }
        }
    }

    private fun readImage(path: String): List<Map<String, Any>> {
        val image = InputImage.fromFilePath(this, android.net.Uri.fromFile(File(path)))
        return recognize(image, image.width, image.height, 0)
    }

    private fun readPdf(path: String): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { pdf ->
                for (i in 0 until minOf(pdf.pageCount, 6)) {
                    pdf.openPage(i).use { page ->
                        val scale = 2000f / maxOf(page.width, page.height)
                        val bmp = Bitmap.createBitmap((page.width * scale).toInt(), (page.height * scale).toInt(), Bitmap.Config.ARGB_8888)
                        bmp.eraseColor(Color.WHITE)
                        page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        out += recognize(InputImage.fromBitmap(bmp, 0), bmp.width, bmp.height, i)
                        bmp.recycle()
                    }
                }
            }
        }
        return out
    }

    private fun recognize(image: InputImage, w: Int, h: Int, page: Int): List<Map<String, Any>> {
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val text = Tasks.await(recognizer.process(image))
        recognizer.close()
        // InputImage.fromFilePath applies EXIF rotation, so boxes match the upright size.
        val rotated = image.rotationDegrees == 90 || image.rotationDegrees == 270
        val fw = (if (rotated) h else w).toDouble().coerceAtLeast(1.0)
        val fh = (if (rotated) w else h).toDouble().coerceAtLeast(1.0)
        val out = mutableListOf<Map<String, Any>>()
        for (block in text.textBlocks) for (line in block.lines) {
            val b = line.boundingBox ?: continue
            // Tilt of the line (radians, y pointing down) so Dart can straighten a photo taken at an angle.
            val cp = line.cornerPoints
            val a = if (cp != null && cp.size >= 2) Math.atan2((cp[1].y - cp[0].y).toDouble(), (cp[1].x - cp[0].x).toDouble()) else 0.0
            out += mapOf("text" to line.text, "x" to b.left / fw, "y" to b.top / fh, "w" to b.width() / fw, "h" to b.height() / fh, "page" to page, "a" to a, "ar" to fw / fh)
        }
        return out
    }
}
