package com.editaiapp.editai_camera

import android.graphics.Bitmap
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.Segmentation
import com.google.mlkit.vision.segmentation.selfie.SelfieSegmenterOptions
import java.nio.ByteOrder
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Modo retrato na foto final: o ML Kit acha a pessoa e o fundo é desfocado.
 * Se não achar ninguém, a foto fica como está.
 */
object Portrait {
    /**
     * Aplica no próprio bitmap (mutável, ARGB_8888). [strength] 0–1, como a
     * abertura: 0 = f/16 (quase nada), 0,5 = f/4.5 (padrão), 1 = f/1.4.
     */
    fun apply(bitmap: Bitmap, strength: Float = 0.5f) {
        try {
            val mask = personMask(bitmap) ?: return
            blend(bitmap, mask, 0.0035f + 0.021f * strength.coerceIn(0f, 1f))
        } catch (_: OutOfMemoryError) {
            // Sem memória: entrega a foto sem o desfoque.
        }
    }

    /** Máscara 0–255 (pessoa = 255) no tamanho do bitmap. */
    private fun personMask(bitmap: Bitmap): IntArray? {
        val scale = min(1f, 1024f / max(bitmap.width, bitmap.height))
        val sw = max(1, (bitmap.width * scale).roundToInt())
        val sh = max(1, (bitmap.height * scale).roundToInt())
        val small = Bitmap.createScaledBitmap(bitmap, sw, sh, true)
        val segmenter = Segmentation.getClient(
            SelfieSegmenterOptions.Builder()
                .setDetectorMode(SelfieSegmenterOptions.SINGLE_IMAGE_MODE)
                .build(),
        )
        try {
            val result = Tasks.await(segmenter.process(InputImage.fromBitmap(small, 0)))
            val mw = result.width
            val mh = result.height
            val buf = result.buffer
            buf.order(ByteOrder.nativeOrder())
            buf.rewind()
            // Máscara pequena em bitmap (canal azul), suavizada ao ampliar.
            val px = IntArray(mw * mh)
            var on = 0
            for (i in 0 until mw * mh) {
                val v = (buf.float.coerceIn(0f, 1f) * 255).roundToInt()
                if (v > 127) on++
                px[i] = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
            }
            if (on < mw * mh * 0.03f) return null
            val maskSmall = Bitmap.createBitmap(px, mw, mh, Bitmap.Config.ARGB_8888)
            val full = Bitmap.createScaledBitmap(maskSmall, bitmap.width, bitmap.height, true)
            if (full !== maskSmall) maskSmall.recycle()
            val out = IntArray(bitmap.width * bitmap.height)
            full.getPixels(out, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            full.recycle()
            return out
        } catch (_: Exception) {
            return null
        } finally {
            segmenter.close()
            if (small !== bitmap) small.recycle()
        }
    }

    private fun blend(bitmap: Bitmap, mask: IntArray, amount: Float) {
        val w = bitmap.width
        val h = bitmap.height
        // Fundo desfocado: reduz bastante e amplia de volta (2 passadas).
        val f = max(2, (max(w, h) * amount).roundToInt())
        val s1 = Bitmap.createScaledBitmap(bitmap, max(1, w / f), max(1, h / f), true)
        val s2 = Bitmap.createScaledBitmap(s1, max(1, w / (f * 2)), max(1, h / (f * 2)), true)
        val s3 = Bitmap.createScaledBitmap(s2, max(1, w / f), max(1, h / f), true)
        val blurred = Bitmap.createScaledBitmap(s3, w, h, true)
        for (b in setOf(s1, s2, s3)) if (b !== blurred && b !== bitmap && !b.isRecycled) b.recycle()

        val band = 256
        val row = IntArray(w * band)
        val rowBlur = IntArray(w * band)
        var y = 0
        while (y < h) {
            val rows = minOf(band, h - y)
            bitmap.getPixels(row, 0, w, 0, y, w, rows)
            blurred.getPixels(rowBlur, 0, w, 0, y, w, rows)
            val offset = y * w
            for (i in 0 until w * rows) {
                val m = (mask[offset + i] and 0xFF) / 255f
                if (m >= 0.999f) continue
                val p = row[i]; val b = rowBlur[i]
                fun ch(sh: Int): Int {
                    val pv = p shr sh and 0xFF
                    val bv = b shr sh and 0xFF
                    return (bv + (pv - bv) * m).roundToInt().coerceIn(0, 255)
                }
                row[i] = (p and -0x1000000) or (ch(16) shl 16) or (ch(8) shl 8) or ch(0)
            }
            bitmap.setPixels(row, 0, w, 0, y, w, rows)
            y += rows
        }
        blurred.recycle()
    }
}
