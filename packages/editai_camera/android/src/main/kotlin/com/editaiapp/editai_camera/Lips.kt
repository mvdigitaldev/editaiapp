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

    /** Contorno do rosto (testa ao queixo; acompanha o rosto virado). */
    val OVAL = intArrayOf(
        10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365, 379, 378, 400, 377,
        152, 148, 176, 149, 150, 136, 172, 58, 132, 93, 234, 127, 162, 21, 54, 103, 67, 109,
    )
    val EYE_A = intArrayOf(263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466)
    val EYE_B = intArrayOf(33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246)
    val BROW_A = intArrayOf(276, 283, 282, 295, 285, 300, 293, 334, 296, 336)
    val BROW_B = intArrayOf(46, 53, 52, 65, 55, 70, 63, 105, 66, 107)
    /** Maçãs do rosto (média de dois pontos de cada lado). */
    val CHEEK_A = intArrayOf(280, 425)
    val CHEEK_B = intArrayOf(50, 205)

    class Found(
        val outer: List<PointF>,
        val inner: List<PointF>,
        val centerX: Float,
        val centerY: Float,
        val oval: List<PointF> = emptyList(),
        val eyes: List<List<PointF>> = emptyList(),
        val brows: List<List<PointF>> = emptyList(),
        val cheeks: List<PointF> = emptyList(),
    )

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
                fun mid(idx: IntArray): PointF {
                    val p = pts(idx)
                    return PointF(p.sumOf { it.x.toDouble() }.toFloat() / p.size, p.sumOf { it.y.toDouble() }.toFloat() / p.size)
                }
                Found(
                    outer, pts(INNER), cx / outer.size, cy / outer.size,
                    oval = pts(OVAL),
                    eyes = listOf(pts(EYE_A), pts(EYE_B)),
                    brows = listOf(pts(BROW_A), pts(BROW_B)),
                    cheeks = listOf(mid(CHEEK_A), mid(CHEEK_B)),
                )
            }
        } catch (_: Throwable) {
            emptyList()
        } finally {
            image.close()
        }
    }
}
