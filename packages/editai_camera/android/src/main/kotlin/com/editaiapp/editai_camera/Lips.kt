package com.editaiapp.editai_camera

import android.content.Context
import android.graphics.Bitmap
import android.graphics.PointF
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import java.io.File

/**
 * Contorno exato dos lábios com o MediaPipe Face Landmarker (478 pontos).
 * O contorno do ML Kit fica por dentro da boca (batom "afina" a boca) e não
 * acompanha o sorriso (batom pega nos dentes). O de dentro do MediaPipe
 * segue a borda interna do lábio, então os dentes ficam de fora.
 */
object Lips {
    /** Contorno de fora (sentido horário, começa no canto esquerdo). */
    val OUTER = intArrayOf(
        61, 185, 40, 39, 37, 0, 267, 269, 270, 409, 291,
        375, 321, 405, 314, 17, 84, 181, 91, 146,
    )

    /** Contorno de dentro (abertura da boca). */
    val INNER = intArrayOf(
        78, 191, 80, 81, 82, 13, 312, 311, 310, 415, 308,
        324, 318, 402, 317, 14, 87, 178, 88, 95,
    )

    class Found(val outer: List<PointF>, val inner: List<PointF>, val centerX: Float, val centerY: Float)

    @Volatile private var landmarker: FaceLandmarker? = null
    @Volatile private var loadedPath: String? = null

    /** Carrega o modelo uma vez (chamar fora da thread principal). */
    @Synchronized
    fun ensure(context: Context, modelPath: String?) {
        if (modelPath == null || modelPath == loadedPath) return
        if (!File(modelPath).exists()) return
        try {
            val base = BaseOptions.builder()
                .setModelAssetPath(modelPath)
                // CPU: o caminho de GPU falha em vários celulares.
                .setDelegate(Delegate.CPU)
                .build()
            val options = FaceLandmarker.FaceLandmarkerOptions.builder()
                .setBaseOptions(base)
                .setRunningMode(RunningMode.IMAGE)
                .setNumFaces(4)
                .setMinFaceDetectionConfidence(0.5f)
                .setMinFacePresenceConfidence(0.5f)
                .build()
            landmarker?.close()
            landmarker = FaceLandmarker.createFromOptions(context, options)
            loadedPath = modelPath
        } catch (_: Throwable) {
            landmarker = null
        }
    }

    /**
     * Lábios de cada rosto em [bitmap], em pixels de uma imagem [scale]
     * vezes maior (o bitmap costuma ser uma cópia reduzida da foto).
     */
    @Synchronized
    fun find(bitmap: Bitmap, scale: Float): List<Found> {
        val detector = landmarker ?: return emptyList()
        val image = BitmapImageBuilder(bitmap).build()
        return try {
            val result = detector.detect(image)
            val w = bitmap.width.toFloat()
            val h = bitmap.height.toFloat()
            result.faceLandmarks().mapNotNull { lm ->
                if (lm.size < 400) return@mapNotNull null
                fun pts(idx: IntArray) = idx.map { PointF(lm[it].x() * w / scale, lm[it].y() * h / scale) }
                val outer = pts(OUTER)
                var cx = 0f
                var cy = 0f
                for (p in outer) { cx += p.x; cy += p.y }
                Found(outer, pts(INNER), cx / outer.size, cy / outer.size)
            }
        } catch (_: Throwable) {
            emptyList()
        } finally {
            image.close()
        }
    }
}
