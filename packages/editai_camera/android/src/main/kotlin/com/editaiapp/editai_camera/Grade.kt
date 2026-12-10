package com.editaiapp.editai_camera

import android.graphics.Bitmap
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Filtro de cor da câmera aplicado na foto: a mesma matriz 4x5 do preview
 * (Flutter `ColorFilter.matrix`, deslocamentos em 0–255) e a mesma vinheta.
 */
data class PhotoGrade(
    val matrix: FloatArray?,
    val vignette: Float,
    val film: Float = 0f,
    /** "Filtro Editaí": 44 valores na ordem de `gradeUniformOrder` (Dart). */
    val editai: FloatArray? = null,
) {
    val isActive: Boolean
        get() = (matrix != null && matrix.size == 20) || vignette > 0f || film > 0f ||
            (editai != null && editai.size == 44)
}

object Grade {
    /** Aplica no próprio bitmap (precisa ser mutável, ARGB_8888). */
    fun apply(bitmap: Bitmap, grade: PhotoGrade) {
        grade.editai?.takeIf { it.size == 44 }?.let { EditaiGrade.apply(bitmap, it) }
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

/**
 * "Filtro Editaí" — mesma conta de `editai_grade.frag` (prévia) e
 * `GradeRenderer.swift` (iPhone). Nitidez e clareza ficam de fora aqui
 * (caras demais por pixel em Kotlin); o resto é igual.
 */
object EditaiGrade {
    private const val WR = 0.2126f
    private const val WG = 0.7152f
    private const val WB = 0.0722f
    private val centers = floatArrayOf(0f, 30f, 60f, 120f, 180f, 225f, 270f, 315f).map { it / 360f }

    private fun sstep(x: Float) = x * x * (3f - 2f * x)

    private fun tone(x0: Float, v: FloatArray): Float {
        val x = x0.coerceIn(0f, 1f)
        val sw = 6.75f * x * (1 - x) * (1 - x)
        val hw = 6.75f * x * x * (1 - x)
        var y = x + 0.25f * v[3] * sw + 0.25f * v[2] * hw +
            0.2f * v[4] * x * x * x + 0.2f * v[5] * (1 - x) * (1 - x) * (1 - x)
        y = y.coerceIn(0f, 1f)
        val c = v[1]
        y = if (c >= 0f) y + (y * y * (3f - 2f * y) - y) * c else y + (0.5f + (y - 0.5f) * 0.5f - y) * (-c)
        return 0.12f * v[10] + y * (1f - 0.17f * v[10])
    }

    private fun hueRgb(h: Float, out: FloatArray) {
        val ks = floatArrayOf(0f, 2f / 3f, 1f / 3f)
        for (i in 0..2) {
            var f = (h + ks[i]) % 1f
            if (f < 0f) f += 1f
            out[i] = (abs(f * 6f - 3f) - 1f).coerceIn(0f, 1f)
        }
    }

    private fun weights(h: Float, w: FloatArray) {
        w.fill(0f)
        for (i in 0 until 8) {
            val a = centers[i]
            val b = if (i == 7) 1f else centers[i + 1]
            var d = (h - a) % 1f
            if (d < 0f) d += 1f
            val t = d / (b - a)
            if (t <= 1f) {
                w[i] += 1f - t
                w[(i + 1) % 8] += t
            }
        }
    }

    fun apply(bitmap: Bitmap, v: FloatArray) {
        val width = bitmap.width
        val height = bitmap.height
        // Curva de tons como tabela (entrada 0..1 em 1024 passos).
        val lut = FloatArray(1025) { tone(it / 1024f, v) }
        val ev = 2f.pow(v[0])
        val mr = ev * (1 + 0.18f * v[6] + 0.06f * v[7])
        val mg = ev * (1 - 0.12f * v[7])
        val mb = ev * (1 - 0.18f * v[6] + 0.06f * v[7])
        val sh = FloatArray(3).also { hueRgb(v[12], it) }
        val hl = FloatArray(3).also { hueRgb(v[14], it) }
        val shL = sh[0] * WR + sh[1] * WG + sh[2] * WB
        val hlL = hl[0] * WR + hl[1] * WG + hl[2] * WB
        for (i in 0..2) { sh[i] -= shL; hl[i] -= hlL }
        val hasHsl = (20 until 44).any { abs(v[it]) > 1e-4f }
        val w = FloatArray(8)
        val tmp = FloatArray(3)
        val cell = maxOf(1f, minOf(width, height) / 1100f)
        fun curve(x: Float): Float {
            val f = x.coerceIn(0f, 1f) * 1024f
            val i = f.toInt().coerceAtMost(1023)
            return lut[i] + (lut[i + 1] - lut[i]) * (f - i)
        }

        val band = 128
        val row = IntArray(width * band)
        var y0 = 0
        while (y0 < height) {
            val rows = minOf(band, height - y0)
            bitmap.getPixels(row, 0, width, 0, y0, width, rows)
            for (yy in 0 until rows) {
                val py = y0 + yy
                val base = yy * width
                for (x in 0 until width) {
                    val p = row[base + x]
                    var r = curve(((p shr 16) and 0xFF) / 255f * mr)
                    var g = curve(((p shr 8) and 0xFF) / 255f * mg)
                    var b = curve((p and 0xFF) / 255f * mb)

                    val gray = r * WR + g * WG + b * WB
                    val s = maxOf(r, g, b) - minOf(r, g, b)
                    val k = (1 + v[8]) * (1 + v[9] * (1 - s))
                    r = gray + (r - gray) * k
                    g = gray + (g - gray) * k
                    b = gray + (b - gray) * k

                    if (hasHsl) {
                        val cr = r.coerceIn(0f, 1f); val cg = g.coerceIn(0f, 1f); val cb = b.coerceIn(0f, 1f)
                        val mx = maxOf(cr, cg, cb); val mn = minOf(cr, cg, cb); val d = mx - mn
                        var h = 0f
                        if (d > 1e-6f) {
                            h = when (mx) {
                                cr -> { var q = ((cg - cb) / d) % 6f; if (q < 0f) q += 6f; q }
                                cg -> (cb - cr) / d + 2f
                                else -> (cr - cg) / d + 4f
                            } / 6f
                        }
                        val sat = if (mx > 1e-6f) d / mx else 0f
                        weights(h, w)
                        var dh = 0f; var ds = 0f; var dl = 0f
                        for (i in 0 until 8) {
                            dh += w[i] * v[20 + i]; ds += w[i] * v[28 + i]; dl += w[i] * v[36 + i]
                        }
                        var h2 = (h + dh * (30f / 360f)) % 1f
                        if (h2 < 0f) h2 += 1f
                        val s2 = (sat * (1 + ds)).coerceIn(0f, 1f)
                        val v2 = (mx * (1 + 0.5f * dl * sat)).coerceIn(0f, 1f)
                        hueRgb(h2, tmp)
                        r = v2 * (1 - s2 + s2 * tmp[0])
                        g = v2 * (1 - s2 + s2 * tmp[1])
                        b = v2 * (1 - s2 + s2 * tmp[2])
                    }

                    val L = (r * WR + g * WG + b * WB).coerceIn(0f, 1f)
                    val ws = 0.25f * v[13] * (1 - L) * (1 - L)
                    val wh = 0.25f * v[15] * L * L
                    r += sh[0] * ws + hl[0] * wh
                    g += sh[1] * ws + hl[1] * wh
                    b += sh[2] * ws + hl[2] * wh

                    if (v[11] > 0f) {
                        val u = (x + 0.5f) / width - 0.5f
                        val t = (py + 0.5f) / height - 0.5f
                        val dist = sqrt(u * u + t * t) * 1.41421356f
                        val vg = ((dist - 0.3f) / 0.7f).coerceIn(0f, 1f)
                        val mul = 1f - v[11] * 0.55f * sstep(vg)
                        r *= mul; g *= mul; b *= mul
                    }
                    if (v[16] > 0f) {
                        val qx = floor(x / cell); val qy = floor(py / cell)
                        val sn = sin(qx * 12.9898f + qy * 78.233f) * 43758.5453f
                        val n = sn - floor(sn) - 0.5f
                        r += v[16] * 0.10f * n; g += v[16] * 0.10f * n; b += v[16] * 0.10f * n
                    }

                    val ir = (r.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
                    val ig = (g.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
                    val ib = (b.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
                    row[base + x] = (p and -0x1000000) or (ir shl 16) or (ig shl 8) or ib
                }
            }
            bitmap.setPixels(row, 0, width, 0, y0, width, rows)
            y0 += rows
        }
    }
}
