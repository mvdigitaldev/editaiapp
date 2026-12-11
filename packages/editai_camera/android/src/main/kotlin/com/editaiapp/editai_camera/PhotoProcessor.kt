package com.editaiapp.editai_camera

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer

/** Brilho (0–255) médio, do centro e da borda a partir do plano Y. */
object LumaStats {
    fun compute(buffer: ByteBuffer, width: Int, height: Int, rowStride: Int, pixelStride: Int, rotationDegrees: Int = 0): Map<String, Any>? {
        if (width <= 0 || height <= 0) return null
        val step = maxOf(4, width / 40)
        val cx0 = width * 0.3; val cx1 = width * 0.7
        val cy0 = height * 0.3; val cy1 = height * 0.7
        var total = 0.0; var totalN = 0
        var center = 0.0; var centerN = 0
        var edge = 0.0; var edgeN = 0
        var bright = 0
        // Terço de cima da imagem em pé (o sensor costuma estar deitado).
        var top = 0.0; var topN = 0
        val limit = buffer.limit()
        var y = 0
        while (y < height) {
            var x = 0
            while (x < width) {
                val i = y * rowStride + x * pixelStride
                if (i >= limit) break
                val v = (buffer.get(i).toInt() and 0xFF).toDouble()
                total += v; totalN++
                if (v > 235) bright++
                if (x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1) {
                    center += v; centerN++
                } else {
                    edge += v; edgeN++
                }
                val isTop = when ((rotationDegrees % 360 + 360) % 360) {
                    90 -> x < width / 3
                    180 -> y > height * 2 / 3
                    270 -> x > width * 2 / 3
                    else -> y < height / 3
                }
                if (isTop) { top += v; topN++ }
                x += step
            }
            y += step
        }
        if (totalN == 0 || centerN == 0 || edgeN == 0) return null
        val out = mutableMapOf<String, Any>(
            "mean" to total / totalN,
            "center" to center / centerN,
            "edge" to edge / edgeN,
            "highlights" to bright.toDouble() / totalN,
        )
        if (topN > 0) out["top"] = top / topN
        return out
    }
}

/** Deixa a foto em pé (aplica o EXIF nos pixels) e aplica a clareza. */
object PhotoProcessor {
    /** Acima disso não aplica clareza (memória); só endireita. */
    private const val CLARITY_MAX_PIXELS = 26_000_000L

    fun process(input: File, output: File, clarity: Float, beauty: BeautySettings = BeautySettings(), portrait: Boolean = false, grade: PhotoGrade = PhotoGrade(null, 0f), cropAspect: Float = 0f, portraitStrength: Float = 0.5f): Pair<Int, Int> {
        val orientation = ExifInterface(input.absolutePath)
            .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(input.absolutePath, bounds)
        val pixels = bounds.outWidth.toLong() * bounds.outHeight

        val crop = cropAspect > 0f && cropAspect < 1f &&
            needsCrop(bounds.outWidth, bounds.outHeight, cropAspect)
        if (orientation == ExifInterface.ORIENTATION_NORMAL && !crop && !beauty.isActive && !portrait && !grade.isActive && (clarity <= 0f || pixels > CLARITY_MAX_PIXELS)) {
            input.copyTo(output, overwrite = true)
            return bounds.outWidth to bounds.outHeight
        }

        var bitmap = BitmapFactory.decodeFile(input.absolutePath)
            ?: throw IllegalStateException("Foto ilegível")
        bitmap = applyOrientation(bitmap, orientation)
        // Recorte no formato pedido (ex.: 9:16) antes do resto: menos pixels.
        if (crop) bitmap = centerCrop(bitmap, cropAspect)
        if (clarity > 0f && pixels <= CLARITY_MAX_PIXELS) {
            val before = bitmap
            bitmap = try {
                Clarity.apply(before, clarity)
            } catch (e: OutOfMemoryError) {
                before // a cópia não chegou a ser feita; o original segue válido
            }
        }
        val effects = (beauty.isActive || portrait) && pixels <= CLARITY_MAX_PIXELS
        if (effects || grade.isActive) {
            // Pele/maquiagem depois da nitidez (senão ela devolve as marcas).
            if (!bitmap.isMutable || bitmap.config != Bitmap.Config.ARGB_8888) {
                val copy = try {
                    bitmap.copy(Bitmap.Config.ARGB_8888, true)
                } catch (e: OutOfMemoryError) {
                    null
                }
                if (copy != null) {
                    bitmap.recycle()
                    bitmap = copy
                }
            }
            if (bitmap.isMutable) {
                if (effects) {
                    Beauty.apply(bitmap, beauty)
                    if (portrait) Portrait.apply(bitmap, portraitStrength)
                }
                // Filtro de cor (igual ao preview) por último.
                if (grade.isActive) Grade.apply(bitmap, grade)
            }
        }
        FileOutputStream(output).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        val size = bitmap.width to bitmap.height
        bitmap.recycle()
        return size
    }

    private fun needsCrop(w: Int, h: Int, r: Float): Boolean {
        val short = minOf(w, h).toFloat()
        val long = maxOf(w, h).toFloat()
        return long > 0 && kotlin.math.abs(short / long - r) > 0.01f
    }

    /** Recorta no centro para lado menor ÷ lado maior = [r], na mesma orientação. */
    private fun centerCrop(src: Bitmap, r: Float): Bitmap {
        val w = src.width
        val h = src.height
        var cw = w
        var ch = h
        if (w <= h) {
            if (w.toFloat() / h > r) cw = Math.round(h * r) else ch = Math.round(w / r)
        } else {
            if (h.toFloat() / w > r) ch = Math.round(w * r) else cw = Math.round(h / r)
        }
        if (cw == w && ch == h) return src
        val out = Bitmap.createBitmap(src, (w - cw) / 2, (h - ch) / 2, cw, ch)
        if (out !== src) src.recycle()
        return out
    }

    private fun applyOrientation(src: Bitmap, orientation: Int): Bitmap {
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { m.setRotate(90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> m.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { m.setRotate(-90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> m.setRotate(-90f)
            else -> return src
        }
        val out = Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        if (out !== src) src.recycle()
        return out
    }
}

/**
 * "Clareza": detalhe fino + contraste local, como as câmeras profissionais.
 * Desfoques obtidos por redução/ampliação (rápido, sem RenderScript).
 */
object Clarity {
    fun apply(src: Bitmap, amount: Float): Bitmap {
        val a = amount.coerceIn(0f, 1f)
        val w = src.width
        val h = src.height
        val bitmap = if (src.isMutable && src.config == Bitmap.Config.ARGB_8888) src
        else src.copy(Bitmap.Config.ARGB_8888, true).also { src.recycle() }

        val fine: Bitmap
        val coarse: Bitmap
        try {
            fine = blurred(bitmap, 2)
            coarse = try {
                blurred(bitmap, 24)
            } catch (e: OutOfMemoryError) {
                fine.recycle()
                throw e
            }
        } catch (e: OutOfMemoryError) {
            // Sem memória para a clareza: entrega a foto sem ela.
            return bitmap
        }
        val detail = 0.55f * a
        val local = 0.35f * a

        val band = 256
        val row = IntArray(w * band)
        val rowFine = IntArray(w * band)
        val rowCoarse = IntArray(w * band)
        var y = 0
        while (y < h) {
            val rows = minOf(band, h - y)
            bitmap.getPixels(row, 0, w, 0, y, w, rows)
            fine.getPixels(rowFine, 0, w, 0, y, w, rows)
            coarse.getPixels(rowCoarse, 0, w, 0, y, w, rows)
            for (i in 0 until w * rows) {
                val p = row[i]; val f = rowFine[i]; val c = rowCoarse[i]
                row[i] = (p and -0x1000000) or
                    (mix(p shr 16 and 0xFF, f shr 16 and 0xFF, c shr 16 and 0xFF, detail, local) shl 16) or
                    (mix(p shr 8 and 0xFF, f shr 8 and 0xFF, c shr 8 and 0xFF, detail, local) shl 8) or
                    mix(p and 0xFF, f and 0xFF, c and 0xFF, detail, local)
            }
            bitmap.setPixels(row, 0, w, 0, y, w, rows)
            y += rows
        }
        fine.recycle()
        coarse.recycle()
        return bitmap
    }

    private fun mix(v: Int, fine: Int, coarse: Int, detail: Float, local: Float): Int {
        val out = v + detail * (v - fine) + local * (v - coarse)
        return out.toInt().coerceIn(0, 255)
    }

    private fun blurred(src: Bitmap, factor: Int): Bitmap {
        val small = Bitmap.createScaledBitmap(src, maxOf(1, src.width / factor), maxOf(1, src.height / factor), true)
        val up = Bitmap.createScaledBitmap(small, src.width, src.height, true)
        if (small !== up) small.recycle()
        return up
    }
}
