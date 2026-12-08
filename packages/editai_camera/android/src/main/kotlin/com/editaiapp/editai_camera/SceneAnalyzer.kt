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
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions

/**
 * Entende a cena com o ML Kit do Google, no aparelho (sem internet):
 * o que está sendo fotografado, rostos e olhos fechados.
 */
class SceneAnalyzer(private val onScene: (Map<String, Any?>) -> Unit) {
    private val labeler = ImageLabeling.getClient(
        ImageLabelerOptions.Builder().setConfidenceThreshold(0.4f).build(),
    )
    private val pose = PoseDetection.getClient(
        PoseDetectorOptions.Builder()
            .setDetectorMode(PoseDetectorOptions.SINGLE_IMAGE_MODE)
            .build(),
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
    fun submit(image: ImageProxy, isFront: Boolean = false): Boolean {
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
        val poseTask = if (isFront) null else pose.process(input)

        Tasks.whenAllComplete(listOfNotNull(labelTask, faceTask, poseTask)).addOnCompleteListener {
            try {
                val payload = mutableMapOf<String, Any?>("type" to "scene")
                payload["labels"] = (labelTask.result.takeIf { labelTask.isSuccessful } ?: emptyList())
                    .take(12)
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
                poseTask?.takeIf { it.isSuccessful }?.result?.let { p ->
                    if (p.allPoseLandmarks.isNotEmpty()) {
                        payload["bodies"] = 1
                        payload["feetCut"] = feetCut(p)
                    }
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

    /** Joelhos na foto, tornozelos fora: pés cortados (foto de corpo inteiro). */
    private fun feetCut(p: Pose): Boolean {
        fun seen(type: Int) = p.getPoseLandmark(type)?.takeIf { it.inFrameLikelihood >= 0.8f }
        val knees = listOfNotNull(seen(PoseLandmark.LEFT_KNEE), seen(PoseLandmark.RIGHT_KNEE))
        val hips = listOfNotNull(seen(PoseLandmark.LEFT_HIP), seen(PoseLandmark.RIGHT_HIP))
        if (knees.isEmpty() || hips.isEmpty()) return false
        val ankles = listOfNotNull(seen(PoseLandmark.LEFT_ANKLE), seen(PoseLandmark.RIGHT_ANKLE))
        return ankles.isEmpty()
    }

    fun close() {
        pose.close()
        labeler.close()
        faces.close()
    }
}
