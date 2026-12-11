package com.editaiapp.editai_camera

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PointF
import android.graphics.Rect
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceContour
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Pele lisa e maquiagem (0 = desligado, 1 = máximo). */
data class BeautySettings(
    val smooth: Float = 0f,
    val makeup: Float = 0f,
    val lipR: Float = 0.78f,
    val lipG: Float = 0.30f,
    val lipB: Float = 0.36f,
) {
    val isActive get() = smooth > 0.01f || makeup > 0.01f
}

/**
 * Pele lisa e maquiagem natural na foto final, com os contornos do rosto do
 * ML Kit (mesma ideia do iPhone): tira só as manchas/marcas e mantém a
 * textura fina; batom que mantém o brilho dos lábios; blush suave.
 */
object Beauty {
    private val BLUSH = Color.rgb(237, 107, 120)

    private class Face(
        val box: Rect,
        val oval: List<PointF>,
        val leftEye: List<PointF>,
        val rightEye: List<PointF>,
        val leftBrow: List<PointF>,
        val rightBrow: List<PointF>,
        val outerLips: List<PointF>,
        val innerLips: List<PointF>,
        val preciseLips: Boolean = false,
    )

    /** Aplica no próprio bitmap (precisa ser mutável, ARGB_8888). */
    fun apply(bitmap: Bitmap, settings: BeautySettings) {
        if (!settings.isActive) return
        val face = detect(bitmap) ?: return
        val w = face.box.width().toFloat()
        val region = Rect(
            (face.box.left - w * 0.45f).toInt(),
            (face.box.top - face.box.height() * 0.6f).toInt(),
            (face.box.right + w * 0.45f).toInt(),
            (face.box.bottom + face.box.height() * 0.6f).toInt(),
        )
        if (!region.intersect(0, 0, bitmap.width, bitmap.height)) return
        try {
            process(bitmap, face, region, settings)
        } catch (_: OutOfMemoryError) {
            // Sem memória: entrega a foto sem o retoque.
        }
    }

    private fun detect(bitmap: Bitmap): Face? {
        val scale = min(1f, 1280f / max(bitmap.width, bitmap.height))
        val small = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                bitmap, (bitmap.width * scale).roundToInt(), (bitmap.height * scale).roundToInt(), true,
            )
        } else {
            bitmap
        }
        val detector = FaceDetection.getClient(
            FaceDetectorOptions.Builder()
                .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_ACCURATE)
                .setContourMode(FaceDetectorOptions.CONTOUR_MODE_ALL)
                .build(),
        )
        try {
            val faces = Tasks.await(detector.process(InputImage.fromBitmap(small, 0)))
            // O ML Kit só dá o contorno do rosto principal.
            val f = faces.firstOrNull { it.getContour(FaceContour.FACE) != null } ?: return null
            fun pts(type: Int) = f.getContour(type)?.points?.map { PointF(it.x / scale, it.y / scale) } ?: emptyList()
            val b = f.boundingBox
            if (b.width() / scale < 60) return null
            // Lábios do MediaPipe (contorno exato) no rosto mais perto deste.
            val fx = b.exactCenterX() / scale
            val fy = b.exactCenterY() / scale
            val lips = Lips.find(small, scale)
                .filter { kotlin.math.hypot(it.centerX - fx, it.centerY - fy) < b.width() / scale * 0.6f }
                .minByOrNull { kotlin.math.hypot(it.centerX - fx, it.centerY - fy) }
            return Face(
                box = Rect(
                    (b.left / scale).toInt(), (b.top / scale).toInt(),
                    (b.right / scale).toInt(), (b.bottom / scale).toInt(),
                ),
                oval = pts(FaceContour.FACE),
                leftEye = pts(FaceContour.LEFT_EYE),
                rightEye = pts(FaceContour.RIGHT_EYE),
                leftBrow = pts(FaceContour.LEFT_EYEBROW_TOP) + pts(FaceContour.LEFT_EYEBROW_BOTTOM).reversed(),
                rightBrow = pts(FaceContour.RIGHT_EYEBROW_TOP) + pts(FaceContour.RIGHT_EYEBROW_BOTTOM).reversed(),
                outerLips = lips?.outer ?: (pts(FaceContour.UPPER_LIP_TOP) + pts(FaceContour.LOWER_LIP_BOTTOM)),
                innerLips = lips?.inner ?: (pts(FaceContour.UPPER_LIP_BOTTOM) + pts(FaceContour.LOWER_LIP_TOP)),
                preciseLips = lips != null,
            )
        } catch (_: Exception) {
            return null
        } finally {
            detector.close()
            if (small !== bitmap) small.recycle()
        }
    }

    private fun process(bitmap: Bitmap, face: Face, region: Rect, s: BeautySettings) {
        val rw = region.width()
        val rh = region.height()
        val faceW = face.box.width().toFloat()
        val crop = Bitmap.createBitmap(bitmap, region.left, region.top, rw, rh)

        val px = IntArray(rw * rh)
        crop.getPixels(px, 0, rw, 0, 0, rw, rh)

        if (s.smooth > 0.01f) {
            // Desfoques por redução: "fino" (poros) e "grosso" (volume do rosto).
            val fine = IntArray(rw * rh)
            val coarse = IntArray(rw * rh)
            blurred(crop, max(1f, faceW * 0.006f)).also { it.getPixels(fine, 0, rw, 0, 0, rw, rh); it.recycle() }
            blurred(crop, max(4f, faceW * 0.04f)).also { it.getPixels(coarse, 0, rw, 0, 0, rw, rh); it.recycle() }
            val mask = drawMask(region, rw, rh, max(2f, faceW * 0.03f)) { c, p -> skinShape(c, p, face, faceW) }
            // 0–1 é o normal; até 1.6 no topo da barrinha (mais forte).
            val k = s.smooth.coerceIn(0f, 1.6f)
            for (i in px.indices) {
                val m = (mask[i] and 0xFF) / 255f
                if (m <= 0f) continue
                val p = px[i]; val f = fine[i]; val c = coarse[i]
                px[i] = (p and -0x1000000) or
                    (smoothCh(p shr 16 and 0xFF, f shr 16 and 0xFF, c shr 16 and 0xFF, k, m) shl 16) or
                    (smoothCh(p shr 8 and 0xFF, f shr 8 and 0xFF, c shr 8 and 0xFF, k, m) shl 8) or
                    smoothCh(p and 0xFF, f and 0xFF, c and 0xFF, k, m)
            }
        }

        if (s.makeup > 0.01f && face.outerLips.size >= 6) {
            val a = s.makeup.coerceIn(0f, 1.6f)
            // Contorno exato (MediaPipe): borda bem fina. ML Kit: um pouco
            // maior, porque ele fica por dentro do lábio.
            val outerScale = if (face.preciseLips) 1.02f else 1.08f
            val mask = drawMask(region, rw, rh, max(1f, faceW * 0.0035f)) { c, p ->
                p.color = Color.WHITE
                c.drawPath(polygon(face.outerLips, outerScale), p)
                if (face.innerLips.size >= 4) {
                    p.color = Color.BLACK
                    c.drawPath(polygon(face.innerLips, 1f), p)
                }
            }
            for (i in px.indices) {
                var m = (mask[i] and 0xFF) / 255f
                if (m <= 0f) continue
                // Dentes (claros e sem cor) e o fundo escuro da boca ficam sem batom.
                m *= lipLikeness(px[i])
                m *= 0.38f * a
                if (m <= 0f) continue
                px[i] = lipstick(px[i], m, s.lipR, s.lipG, s.lipB)
            }
        }

        crop.setPixels(px, 0, rw, 0, 0, rw, rh)

        if (s.makeup > 0.01f) blush(crop, face, region, faceW, s.makeup)

        Canvas(bitmap).drawBitmap(crop, region.left.toFloat(), region.top.toFloat(), null)
        crop.recycle()
    }

    /** v + k·(grosso − fino) dentro da pele, + leve uniformização e brilho. */
    private fun smoothCh(v: Int, fine: Int, coarse: Int, k: Float, m: Float): Int {
        val extra = max(0f, k - 1f)
        var out = v + min(k, 1.2f) * (coarse - fine)
        out += (coarse - out) * (0.12f * min(k, 1f) + 0.25f * extra)
        out *= 1f + 0.08f * min(k, 1.3f)
        return (v + (out - v) * m).roundToInt().coerceIn(0, 255)
    }

    /**
     * 0 = não é lábio (dente: claro e quase sem cor; interior escuro da
     * boca), 1 = lábio. Transição suave para não marcar a borda.
     */
    private fun lipLikeness(p: Int): Float {
        val r = (p shr 16 and 0xFF) / 255f
        val g = (p shr 8 and 0xFF) / 255f
        val b = (p and 0xFF) / 255f
        val hi = max(r, max(g, b))
        val lo = min(r, min(g, b))
        val sat = if (hi > 0f) (hi - lo) / hi else 0f
        val lum = 0.3f * r + 0.59f * g + 0.11f * b
        val teeth = smoothstep(0.42f, 0.62f, lum) * (1f - smoothstep(0.14f, 0.30f, sat))
        val dark = 1f - smoothstep(0.06f, 0.14f, lum)
        return (1f - teeth) * (1f - dark)
    }

    private fun smoothstep(e0: Float, e1: Float, x: Float): Float {
        val t = ((x - e0) / (e1 - e0)).coerceIn(0f, 1f)
        return t * t * (3f - 2f * t)
    }

    /** Cor do batom com a luminosidade do lábio (+ um toque de "multiplicar"). */
    private fun lipstick(p: Int, m: Float, lr: Float, lg: Float, lb: Float): Int {
        val r = (p shr 16 and 0xFF) / 255f
        val g = (p shr 8 and 0xFF) / 255f
        val b = (p and 0xFF) / 255f
        val lum = 0.3f * r + 0.59f * g + 0.11f * b
        val lipLum = 0.3f * lr + 0.59f * lg + 0.11f * lb
        var cr = lr + (lum - lipLum)
        var cg = lg + (lum - lipLum)
        var cb = lb + (lum - lipLum)
        // Mantém dentro do intervalo sem mudar a luminosidade (ClipColor).
        val l = 0.3f * cr + 0.59f * cg + 0.11f * cb
        val lo = min(cr, min(cg, cb))
        val hi = max(cr, max(cg, cb))
        if (lo < 0f) {
            cr = l + (cr - l) * l / (l - lo); cg = l + (cg - l) * l / (l - lo); cb = l + (cb - l) * l / (l - lo)
        }
        if (hi > 1f) {
            cr = l + (cr - l) * (1 - l) / (hi - l); cg = l + (cg - l) * (1 - l) / (hi - l); cb = l + (cb - l) * (1 - l) / (hi - l)
        }
        cr = cr * 0.85f + r * lr * 0.15f
        cg = cg * 0.85f + g * lg * 0.15f
        cb = cb * 0.85f + b * lb * 0.15f
        fun ch(o: Float, n: Float) = ((o + (n - o) * m) * 255f).roundToInt().coerceIn(0, 255)
        return (p and -0x1000000) or (ch(r, cr) shl 16) or (ch(g, cg) shl 8) or ch(b, cb)
    }

    private fun blush(crop: Bitmap, face: Face, region: Rect, faceW: Float, amount: Float) {
        if (face.outerLips.isEmpty()) return
        val mouth = center(face.outerLips)
        val canvas = Canvas(crop)
        for (eye in listOf(face.leftEye, face.rightEye)) {
            if (eye.isEmpty()) continue
            val e = center(eye)
            val side = if (e.x < face.box.exactCenterX()) -1f else 1f
            val cx = e.x + (mouth.x - e.x) * 0.15f + side * faceW * 0.07f - region.left
            val cy = e.y + (mouth.y - e.y) * 0.5f - region.top
            val radius = faceW * 0.16f
            val alpha = (0.22f * amount.coerceIn(0f, 1.6f) * 255).roundToInt()
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = android.graphics.RadialGradient(
                    cx, cy, radius,
                    intArrayOf(Color.argb(alpha, Color.red(BLUSH), Color.green(BLUSH), Color.blue(BLUSH)), Color.TRANSPARENT),
                    floatArrayOf(0.1f, 1f),
                    android.graphics.Shader.TileMode.CLAMP,
                )
            }
            canvas.drawCircle(cx, cy, radius, paint)
        }
    }

    // MARK: máscaras

    private fun skinShape(c: Canvas, p: Paint, face: Face, faceW: Float) {
        p.color = Color.WHITE
        if (face.oval.size >= 8) {
            // O contorno do ML Kit já inclui a testa; sobe um pouco mais.
            val ctr = center(face.oval)
            val raised = face.oval.map { if (it.y < ctr.y) PointF(it.x, it.y - (ctr.y - it.y) * 0.08f) else it }
            c.drawPath(polygon(raised, 1f), p)
        } else {
            c.drawOval(
                face.box.left.toFloat(), face.box.top.toFloat(),
                face.box.right.toFloat(), face.box.bottom.toFloat(), p,
            )
        }
        p.color = Color.BLACK
        c.drawPath(polygon(face.leftEye, 1.5f), p)
        c.drawPath(polygon(face.rightEye, 1.5f), p)
        c.drawPath(polygon(face.leftBrow, 1.25f), p)
        c.drawPath(polygon(face.rightBrow, 1.25f), p)
        c.drawPath(polygon(face.outerLips, 1.12f), p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = faceW * 0.04f
        c.drawPath(polygon(face.leftBrow, 1.25f), p)
        c.drawPath(polygon(face.rightBrow, 1.25f), p)
        p.style = Paint.Style.FILL
    }

    /** Máscara (canal azul 0–255) do tamanho da região, com borda suave. */
    private fun drawMask(region: Rect, rw: Int, rh: Int, feather: Float, draw: (Canvas, Paint) -> Unit): IntArray {
        val s = min(1f, 384f / max(rw, rh))
        val mw = max(1, (rw * s).roundToInt())
        val mh = max(1, (rh * s).roundToInt())
        val small = Bitmap.createBitmap(mw, mh, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(small)
        canvas.drawColor(Color.BLACK)
        canvas.scale(s, s)
        canvas.translate(-region.left.toFloat(), -region.top.toFloat())
        draw(canvas, Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL })
        // Borda suave: reduz mais e amplia de volta.
        val soft = blurred(small, max(1f, feather * s))
        small.recycle()
        val full = Bitmap.createScaledBitmap(soft, rw, rh, true)
        if (full !== soft) soft.recycle()
        val out = IntArray(rw * rh)
        full.getPixels(out, 0, rw, 0, 0, rw, rh)
        full.recycle()
        return out
    }

    private fun polygon(pts: List<PointF>, scale: Float): Path {
        val path = Path()
        if (pts.size < 3) return path
        val c = center(pts)
        pts.forEachIndexed { i, p ->
            val x = c.x + (p.x - c.x) * scale
            val y = c.y + (p.y - c.y) * scale
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        path.close()
        return path
    }

    private fun center(pts: List<PointF>): PointF {
        var x = 0f; var y = 0f
        for (p in pts) { x += p.x; y += p.y }
        return PointF(x / pts.size, y / pts.size)
    }

    /** Desfoque aproximado (raio em px) por redução + ampliação suave. Sempre um bitmap novo. */
    private fun blurred(src: Bitmap, radius: Float): Bitmap {
        val f = max(1f, radius)
        val w = max(1, (src.width / f).roundToInt())
        val h = max(1, (src.height / f).roundToInt())
        val small = Bitmap.createScaledBitmap(src, w, h, true)
        val tiny = Bitmap.createScaledBitmap(small, max(1, w / 2), max(1, h / 2), true)
        val mid = Bitmap.createScaledBitmap(tiny, w, h, true)
        var up = Bitmap.createScaledBitmap(mid, src.width, src.height, true)
        if (up === src) up = src.copy(Bitmap.Config.ARGB_8888, true)
        for (b in setOf(small, tiny, mid)) {
            if (b !== src && b !== up && !b.isRecycled) b.recycle()
        }
        return up
    }
}
