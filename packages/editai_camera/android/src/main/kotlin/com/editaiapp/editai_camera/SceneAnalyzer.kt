package com.editaiapp.editai_camera

import androidx.annotation.OptIn
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageProxy
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions

/**
 * Entende a cena com o ML Kit do Google, no aparelho (sem internet):
 * o que está sendo fotografado, rostos e olhos fechados.
 */
class SceneAnalyzer(private val onScene: (Map<String, Any?>) -> Unit) {
    private val labeler = ImageLabeling.getClient(
        ImageLabelerOptions.Builder().setConfidenceThreshold(0.5f).build(),
    )
    private val faces = FaceDetection.getClient(
        FaceDetectorOptions.Builder()
            .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
            .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_ALL)
            .setMinFaceSize(0.12f)
            .build(),
    )

    @Volatile private var busy = false
    private var lastRun = 0L

    /** Retorna true se assumiu o frame (e vai fechá-lo depois). */
    @OptIn(ExperimentalGetImage::class)
    fun submit(image: ImageProxy): Boolean {
        val now = System.currentTimeMillis()
        if (busy || now - lastRun < 800) return false
        val media = image.image ?: return false
        busy = true
        lastRun = now

        val rotation = image.imageInfo.rotationDegrees
        val input = InputImage.fromMediaImage(media, rotation)
        val frameArea = (input.width * input.height).toFloat().coerceAtLeast(1f)
        val labelTask = labeler.process(input)
        val faceTask = faces.process(input)

        Tasks.whenAllComplete(labelTask, faceTask).addOnCompleteListener {
            try {
                val payload = mutableMapOf<String, Any?>("type" to "scene")
                payload["labels"] = (labelTask.result.takeIf { labelTask.isSuccessful } ?: emptyList())
                    .take(8)
                    .map { mapOf("id" to it.text.lowercase(), "confidence" to it.confidence.toDouble()) }

                val found = faceTask.result.takeIf { faceTask.isSuccessful } ?: emptyList()
                payload["faces"] = found.size
                found.maxByOrNull { it.boundingBox.width() * it.boundingBox.height() }?.let {
                    payload["faceArea"] = (it.boundingBox.width() * it.boundingBox.height()) / frameArea.toDouble()
                }
                val withEyes = found.filter { it.leftEyeOpenProbability != null && it.rightEyeOpenProbability != null }
                if (withEyes.isNotEmpty()) {
                    // Fechamento = 1 - o olho mais aberto; pega o pior rosto.
                    val closure = withEyes.maxOf {
                        1.0 - maxOf(it.leftEyeOpenProbability ?: 1f, it.rightEyeOpenProbability ?: 1f).toDouble()
                    }
                    payload["eyeClosure"] = closure
                    payload["eyesClosed"] = closure >= 0.7
                }
                onScene(payload)
            } catch (_: Exception) {
            } finally {
                image.close()
                busy = false
            }
        }
        return true
    }

    fun close() {
        labeler.close()
        faces.close()
    }
}
