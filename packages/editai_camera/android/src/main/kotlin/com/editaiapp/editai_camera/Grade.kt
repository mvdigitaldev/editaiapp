package com.editaiapp.editai_camera

import android.graphics.Bitmap
import kotlin.math.sqrt

/**
 * Filtro de cor da câmera aplicado na foto: a mesma matriz 4x5 do preview
 * (Flutter `ColorFilter.matrix`, deslocamentos em 0–255) e a mesma vinheta.
 */
data class PhotoGrade(val matrix: FloatArray?, val vignette: Float, val film: Float = 0f) {
    val isActive: Boolean get() = (matrix != null && matrix.size == 20) || vignette > 0f || film > 0f
}

object Grade {
    /** Aplica no próprio bitmap (precisa ser mutável, ARGB_8888). */
    fun apply(bitmap: Bitmap, grade: PhotoGrade) {
        val w = bitmap.width
        val h = bitmap.height
        val m = grade.matrix?.takeIf { it.size == 20 }
        val a = grade.vignette.coerceIn(0f, 1f)
        // Igual ao RadialGradient do preview: R = 0,95 × lado menor,
        // transparente até (0,5 − 0,2·a)·R e preto 0,75·a na borda.
        val radius = 0.95f * minOf(w, h)
        val r0 = radius * (0.5f - a * 0.2f)
        val k = 0.75f * a
        val cx = w / 2f
        val cy = h / 2f
        // Acabamento de filme (igual ao iOS): curva que segura os brancos e
        // lava os pretos + grão fino.
        val film = grade.film.coerceIn(0f, 1f)
        val curve = if (film > 0f) filmCurve(film) else null
        val grain = 20f * film // ±~4% em 0–255
        var seed = 0x2545F491

        val band = 256
        val row = IntArray(w * band)
        var y0 = 0
        while (y0 < h) {
            val rows = minOf(band, h - y0)
            bitmap.getPixels(row, 0, w, 0, y0, w, rows)
            for (yy in 0 until rows) {
                val dy = (y0 + yy) - cy
                val base = yy * w
                for (x in 0 until w) {
                    val p = row[base + x]
                    var r = ((p shr 16) and 0xFF).toFloat()
                    var g = ((p shr 8) and 0xFF).toFloat()
                    var b = (p and 0xFF).toFloat()
                    if (m != null) {
                        val nr = m[0] * r + m[1] * g + m[2] * b + m[3] * 255f + m[4]
                        val ng = m[5] * r + m[6] * g + m[7] * b + m[8] * 255f + m[9]
                        val nb = m[10] * r + m[11] * g + m[12] * b + m[13] * 255f + m[14]
                        r = nr; g = ng; b = nb
                    }
                    if (curve != null) {
                        r = curve[r.toInt().coerceIn(0, 255)]
                        g = curve[g.toInt().coerceIn(0, 255)]
                        b = curve[b.toInt().coerceIn(0, 255)]
                        seed = seed xor (seed shl 13); seed = seed xor (seed ushr 17); seed = seed xor (seed shl 5)
                        val n = ((seed and 0xFFFF) / 65535f - 0.5f) * grain
                        r += n; g += n; b += n
                    }
                    if (k > 0f) {
                        val dx = x - cx
                        val d = sqrt(dx * dx + dy * dy)
                        if (d > r0) {
                            val t = ((d - r0) / (radius - r0)).coerceAtMost(1f)
                            val mul = 1f - k * t
                            r *= mul; g *= mul; b *= mul
                        }
                    }
                    val ir = r.toInt().coerceIn(0, 255)
                    val ig = g.toInt().coerceIn(0, 255)
                    val ib = b.toInt().coerceIn(0, 255)
                    row[base + x] = (p and -0x1000000) or (ir shl 16) or (ig shl 8) or ib
                }
            }
            bitmap.setPixels(row, 0, w, 0, y0, w, rows)
            y0 += rows
        }
    }

    /** Curva de filme por pontos (0–255), interpolação linear. */
    private fun filmCurve(a: Float): FloatArray {
        val xs = floatArrayOf(0f, 0.25f, 0.5f, 0.78f, 1f)
        val ys = floatArrayOf(0.04f, 0.25f, 0.5f, 0.74f, 0.93f)
        return FloatArray(256) { i ->
            val x = i / 255f
            var j = 0
            while (j < 3 && x > xs[j + 1]) j++
            val t = (x - xs[j]) / (xs[j + 1] - xs[j])
            val y = ys[j] + (ys[j + 1] - ys[j]) * t
            (x + (y - x) * a) * 255f
        }
    }
}
