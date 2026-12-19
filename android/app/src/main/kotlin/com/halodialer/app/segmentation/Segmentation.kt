package com.halodialer.app.segmentation

import android.graphics.Bitmap
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.Segmentation
import com.google.mlkit.vision.segmentation.selfie.SelfieSegmenterOptions
import java.util.concurrent.Executors

/**
 * ML Kit Selfie Segmentation, single-image mode (spec 4.3).
 * Bundled model — works fully offline. Never called during an incoming call.
 * Callers get a grayscale alpha mask bitmap (white = subject), capped at
 * [MAX_MASK_DIM] px; Flutter scales it with the source transform, so masks stay
 * aligned under zoom/crop/rotation by construction.
 */
object Segmentation {
    private const val MAX_MASK_DIM = 1024
    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    fun segment(bitmap: Bitmap, callback: (mask: Bitmap?, error: String?) -> Unit) {
        val options = SelfieSegmenterOptions.Builder()
            .setDetectorMode(SelfieSegmenterOptions.SINGLE_IMAGE_MODE)
            .enableRawSizeMask()
            .build()
        val segmenter = Segmentation.getClient(options)
        val input = InputImage.fromBitmap(bitmap, 0)
        segmenter.process(input)
            .addOnSuccessListener(executor) { mask ->
                val result = runCatching { maskToBitmap(mask) }.getOrNull()
                segmenter.close()
                main.post { callback(result, if (result == null) "Mask conversion failed" else null) }
            }
            .addOnFailureListener(executor) { e ->
                segmenter.close()
                main.post { callback(null, e.message ?: "Segmentation unavailable") }
            }
    }

    private fun maskToBitmap(mask: com.google.mlkit.vision.segmentation.SegmentationMask?): Bitmap? {
        if (mask == null) return null
        val w0 = mask.width; val h0 = mask.height
        // ML Kit exposes confidence as a ByteBuffer of float32-wise values.
        val floatBuffer = mask.buffer.asFloatBuffer()
        val buffer = FloatArray(floatBuffer.remaining())
        floatBuffer.get(buffer)
        val scale = MAX_MASK_DIM.toFloat() / maxOf(w0, h0).toFloat()
        val w = if (scale < 1f) (w0 * scale).toInt().coerceAtLeast(1) else w0
        val h = if (scale < 1f) (h0 * scale).toInt().coerceAtLeast(1) else h0
        val pixels = IntArray(w * h)
        for (y in 0 until h) {
            val sy = if (scale < 1f) (y / scale).toInt().coerceIn(0, h0 - 1) else y
            for (x in 0 until w) {
                val sx = if (scale < 1f) (x / scale).toInt().coerceIn(0, w0 - 1) else x
                val idx = sy * w0 + sx
                val confidence = if (idx in buffer.indices) buffer[idx] else 0f
                val clamped = when {
                    confidence < 0f -> 0f
                    confidence > 1f -> 1f
                    else -> confidence
                }
                val alpha = (clamped * 255f).toInt()
                pixels[y * w + x] = Color.argb(255, alpha, alpha, alpha)
            }
        }
        // Light feather: one 3x3 box-blur pass over the alpha channel to soften edges.
        val feathered = IntArray(pixels.size)
        for (y in 0 until h) {
            for (x in 0 until w) {
                var sum = 0; var count = 0
                for (dy in -1..1) for (dx in -1..1) {
                    val nx = x + dx; val ny = y + dy
                    if (nx in 0 until w && ny in 0 until h) { sum += Color.red(pixels[ny * w + nx]); count++ }
                }
                val a = if (count == 0) 0 else sum / count
                feathered[y * w + x] = Color.rgb(a, a, a)
            }
        }
        return Bitmap.createBitmap(feathered, w, h, Bitmap.Config.ARGB_8888)
    }
}
