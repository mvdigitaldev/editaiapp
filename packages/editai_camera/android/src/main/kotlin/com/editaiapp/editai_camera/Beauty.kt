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
        /** Maçãs do rosto do MediaPipe (vazio sem ele). */
        val cheeks: List<PointF> = emptyList(),
        /** Contorno, olhos e sobrancelhas vieram do MediaPipe (rosto virado ok). */
        val mesh: Boolean = false,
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
            // Com o MediaPipe: contorno, olhos, sobrancelhas e bochechas que
            // acompanham o rosto virado de lado (os do ML Kit supõem de frente).
            val mesh = lips != null && lips.oval.size >= 20 && lips.eyes.size == 2 && lips.brows.size == 2
            return Face(
                box = Rect(
                    (b.left / scale).toInt(), (b.top / scale).toInt(),
                    (b.right / scale).toInt(), (b.bottom / scale).toInt(),
                ),
                oval = if (mesh) lips!!.oval else pts(FaceContour.FACE),
                leftEye = if (mesh) lips!!.eyes[0] else pts(FaceContour.LEFT_EYE),
                rightEye = if (mesh) lips!!.eyes[1] else pts(FaceContour.RIGHT_EYE),
                leftBrow = if (mesh) lips!!.brows[0] else pts(FaceContour.LEFT_EYEBROW_TOP) + pts(FaceContour.LEFT_EYEBROW_BOTTOM).reversed(),
                rightBrow = if (mesh) lips!!.brows[1] else pts(FaceContour.RIGHT_EYEBROW_TOP) + pts(FaceContour.RIGHT_EYEBROW_BOTTOM).reversed(),
                outerLips = lips?.outer ?: (pts(FaceContour.UPPER_LIP_TOP) + pts(FaceContour.LOWER_LIP_BOTTOM)),
                innerLips = lips?.inner ?: (pts(FaceContour.UPPER_LIP_BOTTOM) + pts(FaceContour.LOWER_LIP_TOP)),
                preciseLips = lips != null,
                cheeks = if (mesh) lips!!.cheeks else emptyList(),
                mesh = mesh,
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

        // Máscara de pele (como a do Photoshop): formato do rosto × cor da
        // pele. Tira olhos, cílios, sobrancelhas, boca, narinas, cabelo e fundo.
        val shape = drawMask(region, rw, rh, max(2f, faceW * if (face.mesh) 0.012f else 0.03f)) { c, p -> skinShape(c, p, face, faceW) }
        val skin = skinMask(px, shape, rw, rh, face, region, faceW)

        if (s.smooth > 0.01f) {
            // Desfoques por redução: "fino" (poros) e "grosso" (volume do rosto).
            val fine = IntArray(rw * rh)
            val coarse = IntArray(rw * rh)
            blurred(crop, max(1f, faceW * 0.006f)).also { it.getPixels(fine, 0, rw, 0, 0, rw, rh); it.recycle() }
            blurred(crop, max(4f, faceW * 0.04f)).also { it.getPixels(coarse, 0, rw, 0, 0, rw, rh); it.recycle() }
            // Pele "lisa": desfoque médio, misturado onde não há contorno.
            val mid = IntArray(rw * rh)
            blurred(crop, max(2f, faceW * 0.016f)).also { it.getPixels(mid, 0, rw, 0, 0, rw, rh); it.recycle() }
            // 0–1 é o normal; até 1.6 no topo da barrinha (mais forte).
            val a = s.smooth.coerceIn(0f, 1.6f)
            val extra = max(0f, a - 1f)
            val k = min(a * 1.1f, 1.3f)
            val lisa = 0.22f * min(a, 1f) + 0.4f * extra
            val lift = 1f + 0.07f * min(a, 1.3f)
            for (i in px.indices) {
                val m = skin[i]
                if (m <= 0.004f) continue
                px[i] = smoothPixel(px[i], fine[i], coarse[i], mid[i], k, lisa, lift, m)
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

        if (s.makeup > 0.01f) blush(px, rw, rh, skin, face, region, faceW, s.makeup)

        crop.setPixels(px, 0, rw, 0, 0, rw, rh)

        Canvas(bitmap).drawBitmap(crop, region.left.toFloat(), region.top.toFloat(), null)
        crop.recycle()
    }

    /**
     * Pele lisa sem perder contornos: tira as manchas (diferenças pequenas
     * entre os desfoques) e deixa as bordas fortes (pálpebra, narina, boca).
     * Depois mistura um desfoque médio só onde é "plano", devolvendo os poros.
     */
    private fun smoothPixel(p: Int, f: Int, c: Int, md: Int, k: Float, lisa: Float, lift: Float, m: Float): Int {
        val pr = p shr 16 and 0xFF; val pg = p shr 8 and 0xFF; val pb = p and 0xFF
        val fr = f shr 16 and 0xFF; val fg = f shr 8 and 0xFF; val fb = f and 0xFF
        val dr = (c shr 16 and 0xFF) - fr; val dg = (c shr 8 and 0xFF) - fg; val db = (c and 0xFF) - fb
        val t = 0.06f * 255f
        val keep = 1f - smoothstep(t, t * 2.5f, kotlin.math.abs(0.3f * dr + 0.59f * dg + 0.11f * db))
        val mr = md shr 16 and 0xFF; val mg = md shr 8 and 0xFF; val mb = md and 0xFF
        val e = kotlin.math.abs(0.3f * (mr - pr) + 0.59f * (mg - pg) + 0.11f * (mb - pb))
        val plain = 1f - smoothstep(t * 0.7f, t * 2f, e)
        val mix = (lisa * plain).coerceIn(0f, 1f)
        fun ch(v: Int, d: Int, fv: Int, mv: Int): Int {
            var o = v + k * d * keep
            val smooth = mv + (v - fv) * 0.65f
            o += (smooth - o) * mix
            o *= lift
            return (v + (o - v) * m).roundToInt().coerceIn(0, 255)
        }
        return (p and -0x1000000) or (ch(pr, dr, fr, mr) shl 16) or (ch(pg, dg, fg, mg) shl 8) or ch(pb, db, fb, mb)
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

    /**
     * Centro e raio do blush de cada lado. Com o MediaPipe, a bochecha de
     * trás (rosto virado) fica menor: o raio não passa da borda do rosto.
     */
    private fun cheeks(face: Face, faceW: Float): List<Pair<PointF, Float>> {
        if (face.mesh && face.cheeks.size == 2) {
            return face.cheeks.map { c ->
                val edge = face.oval.minOf { kotlin.math.hypot(it.x - c.x, it.y - c.y) }
                c to max(faceW * 0.03f, min(faceW * 0.16f, edge * 0.9f))
            }
        }
        if (face.outerLips.isEmpty()) return emptyList()
        val mouth = center(face.outerLips)
        return listOf(face.leftEye, face.rightEye).filter { it.isNotEmpty() }.map { eye ->
            val e = center(eye)
            val side = if (e.x < face.box.exactCenterX()) -1f else 1f
            PointF(e.x + (mouth.x - e.x) * 0.15f + side * faceW * 0.07f, e.y + (mouth.y - e.y) * 0.5f) to faceW * 0.16f
        }
    }

    /** Blush nas maçãs do rosto, só onde é pele (nunca no cabelo/fundo). */
    private fun blush(px: IntArray, rw: Int, rh: Int, skin: FloatArray, face: Face, region: Rect, faceW: Float, amount: Float) {
        val alpha = 0.22f * amount.coerceIn(0f, 1.6f)
        val br = Color.red(BLUSH); val bg = Color.green(BLUSH); val bb = Color.blue(BLUSH)
        for ((c, radius) in cheeks(face, faceW)) {
            val cx = c.x - region.left
            val cy = c.y - region.top
            val x0 = max(0, (cx - radius).toInt()); val x1 = min(rw - 1, (cx + radius).toInt())
            val y0 = max(0, (cy - radius).toInt()); val y1 = min(rh - 1, (cy + radius).toInt())
            for (y in y0..y1) for (x in x0..x1) {
                val i = y * rw + x
                val m = skin[i]
                if (m <= 0.004f) continue
                val d = kotlin.math.hypot(x - cx, y - cy) / radius
                if (d >= 1f) continue
                // Igual ao gradiente do iPhone: forte no centro, some na borda.
                val g = 1f - ((d - 0.1f) / 0.9f).coerceIn(0f, 1f)
                val a = alpha * g * m
                val p = px[i]
                fun ch(v: Int, b: Int) = (v + (b - v) * a).roundToInt().coerceIn(0, 255)
                px[i] = (p and -0x1000000) or (ch(p shr 16 and 0xFF, br) shl 16) or (ch(p shr 8 and 0xFF, bg) shl 8) or ch(p and 0xFF, bb)
            }
        }
    }

    /**
     * Pele: formato do rosto × "parece a pele desta pessoa" (cor comparada
     * com a média das bochechas; luz e sombra não importam). 0–1 por pixel.
     */
    private fun skinMask(px: IntArray, shape: IntArray, rw: Int, rh: Int, face: Face, region: Rect, faceW: Float): FloatArray {
        val out = FloatArray(rw * rh) { (shape[it] and 0xFF) / 255f }
        // Cor de referência: média de um quadrado em cada bochecha.
        var sr = 0.0; var sg = 0.0; var sb = 0.0; var n = 0
        val half = (faceW * 0.05f).toInt()
        for ((c, _) in cheeks(face, faceW)) {
            val cx = (c.x - region.left).toInt(); val cy = (c.y - region.top).toInt()
            for (y in max(0, cy - half)..min(rh - 1, cy + half) step 2) for (x in max(0, cx - half)..min(rw - 1, cx + half) step 2) {
                val p = px[y * rw + x]
                sr += (p shr 16 and 0xFF); sg += (p shr 8 and 0xFF); sb += (p and 0xFF); n++
            }
        }
        if (n == 0) return out
        val yr = ((0.299 * sr + 0.587 * sg + 0.114 * sb) / n / 255).toFloat()
        val cbr = ((-0.169 * sr - 0.331 * sg + 0.5 * sb) / n / 255).toFloat() / max(yr, 0.04f)
        val crr = ((0.5 * sr - 0.419 * sg - 0.081 * sb) / n / 255).toFloat() / max(yr, 0.04f)
        // Calcula numa grade reduzida (rápido) e suaviza a borda.
        val step = max(1, max(rw, rh) / 480)
        val gw = (rw + step - 1) / step; val gh = (rh + step - 1) / step
        val tone = Bitmap.createBitmap(gw, gh, Bitmap.Config.ARGB_8888)
        val row = IntArray(gw)
        for (gy in 0 until gh) {
            for (gx in 0 until gw) {
                val p = px[min(rh - 1, gy * step) * rw + min(rw - 1, gx * step)]
                val r = (p shr 16 and 0xFF) / 255f; val g = (p shr 8 and 0xFF) / 255f; val b = (p and 0xFF) / 255f
                val y = 0.299f * r + 0.587f * g + 0.114f * b
                val yy = max(y, 0.04f)
                val cb = (-0.169f * r - 0.331f * g + 0.5f * b) / yy
                val cr = (0.5f * r - 0.419f * g - 0.081f * b) / yy
                val d = kotlin.math.hypot(cb - cbr, cr - crr)
                val k = (1f - smoothstep(0.12f, 0.32f, d)) * smoothstep(0.28f, 0.5f, y / max(yr, 0.04f))
                val v = (k * 255).roundToInt()
                row[gx] = Color.rgb(v, v, v)
            }
            tone.setPixels(row, 0, gw, 0, gy, gw, 1)
        }
        val soft = blurred(tone, max(1f, faceW * 0.004f / step))
        tone.recycle()
        val full = Bitmap.createScaledBitmap(soft, rw, rh, true)
        if (full !== soft) soft.recycle()
        val t = IntArray(rw * rh)
        full.getPixels(t, 0, rw, 0, 0, rw, rh)
        full.recycle()
        for (i in out.indices) out[i] *= (t[i] and 0xFF) / 255f
        return out
    }

    // MARK: máscaras

    private fun skinShape(c: Canvas, p: Paint, face: Face, faceW: Float) {
        p.color = Color.WHITE
        if (face.mesh) {
            // Contorno do MediaPipe, um pouco para dentro (a borda fica no rosto).
            c.drawPath(polygon(face.oval, 0.97f), p)
        } else if (face.oval.size >= 8) {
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
        // Olhos com os cílios.
        val eyeScale = if (face.mesh) 1.7f else 1.5f
        c.drawPath(polygon(face.leftEye, eyeScale), p)
        c.drawPath(polygon(face.rightEye, eyeScale), p)
        c.drawPath(polygon(face.leftBrow, 1.25f), p)
        c.drawPath(polygon(face.rightBrow, 1.25f), p)
        c.drawPath(polygon(face.outerLips, 1.12f), p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = faceW * 0.04f
        c.drawPath(polygon(face.leftBrow, 1.25f), p)
        c.drawPath(polygon(face.rightBrow, 1.25f), p)
        p.strokeWidth = faceW * 0.03f
        c.drawPath(polygon(face.leftEye, eyeScale), p)
        c.drawPath(polygon(face.rightEye, eyeScale), p)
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
