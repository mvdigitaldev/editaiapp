package com.editaiapp.editai_camera

import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Size
import android.view.Display
import android.view.Surface
import android.view.WindowManager
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.DisplayOrientedMeteringPointFactory
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.MirrorMode
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.extensions.ExtensionMode
import androidx.camera.extensions.ExtensionsManager
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import io.flutter.view.TextureRegistry
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

typealias InfoCallback = (Map<String, Any?>?, String?, String?) -> Unit

/**
 * Uma sessão CameraX: preview numa SurfaceProducer do Flutter, foto em
 * qualidade máxima (com Camera Extensions do Google quando disponíveis)
 * e análise leve de brilho para as dicas.
 */
class CameraSession(
    private val context: Context,
    private val activityProvider: () -> Activity?,
    private val textures: TextureRegistry,
    private val onStats: (Map<String, Any>) -> Unit,
    onScene: (Map<String, Any?>) -> Unit,
) : LifecycleOwner {

    private val sceneAnalyzer = SceneAnalyzer(onScene)

    private val lifecycleRegistry = LifecycleRegistry(this)
    override val lifecycle: Lifecycle get() = lifecycleRegistry

    private val main = Handler(Looper.getMainLooper())
    private val mainExecutor = ContextCompat.getMainExecutor(context)
    private val io: ExecutorService = Executors.newSingleThreadExecutor()
    // Processa as fotos em outra fila: a câmera já pode tirar a próxima.
    private val processor: ExecutorService = Executors.newSingleThreadExecutor()
    private val analysisExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private var provider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var surfaceProducer: TextureRegistry.SurfaceProducer? = null
    private var isFront = false
    private var enhancement: String? = null
    private var closed = false

    private var extensions: ExtensionsManager? = null
    private var baseSelector: CameraSelector? = null
    private var normalSelector: CameraSelector? = null
    private var maxRes = false
    private var bokehActive = false

    /** O fabricante oferece o modo Bokeh (retrato de verdade) neste celular. */
    private var bokehAvailable = false

    private var resolution: Size? = null
    private var rotationDegrees: Int? = null
    private var openCallback: InfoCallback? = null
    private var lastStats = 0L

    fun open(front: Boolean, maxResolution: Boolean, callback: InfoCallback) {
        isFront = front
        openCallback = callback
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (closed) return@addListener
            val provider = try {
                future.get()
            } catch (e: Exception) {
                return@addListener fail("open_failed", e.message)
            }
            this.provider = provider
            val base = if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
            if (!provider.hasCamera(base)) return@addListener fail("no_camera", "Câmera não encontrada")

            // Extensions do fabricante (HDR / Noite automáticos).
            val extFuture = ExtensionsManager.getInstanceAsync(context, provider)
            extFuture.addListener({
                if (closed) return@addListener
                var selector = base
                try {
                    val manager = extFuture.get()
                    extensions = manager
                    bokehAvailable = manager.isExtensionAvailable(base, ExtensionMode.BOKEH)
                    val mode = when {
                        manager.isExtensionAvailable(base, ExtensionMode.AUTO) -> ExtensionMode.AUTO
                        manager.isExtensionAvailable(base, ExtensionMode.HDR) -> ExtensionMode.HDR
                        else -> null
                    }
                    if (mode != null) {
                        selector = manager.getExtensionEnabledCameraSelector(base, mode)
                        enhancement = if (mode == ExtensionMode.AUTO) "auto" else "hdr"
                    }
                } catch (_: Exception) {
                    // Sem Extensions: segue com a câmera normal.
                }
                baseSelector = base
                normalSelector = selector
                maxRes = maxResolution
                bind(provider, if (portrait) bokehSelector() ?: selector else selector, maxResolution)
            }, mainExecutor)
        }, mainExecutor)

        // Se o preview não informar a rotação a tempo, abre assim mesmo.
        main.postDelayed({ maybeReady(force = true) }, 2500)
    }

    private fun bokehSelector(): CameraSelector? {
        val manager = extensions ?: return null
        val base = baseSelector ?: return null
        if (!bokehAvailable) return null
        return try {
            manager.getExtensionEnabledCameraSelector(base, ExtensionMode.BOKEH)
        } catch (_: Exception) {
            null
        }
    }

    private fun bind(provider: ProcessCameraProvider, selector: CameraSelector, maxResolution: Boolean) {
        // Reaproveita a textura do Flutter quando religa (retrato liga/desliga).
        val producer = surfaceProducer ?: textures.createSurfaceProducer().also { surfaceProducer = it }
        bokehActive = selector !== normalSelector && selector !== baseSelector

        val previewSelector = ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
            .build()
        val previewBuilder = Preview.Builder()
        watchFocusDistance(previewBuilder)
        val preview = previewBuilder
            .setTargetRotation(Surface.ROTATION_0)
            // Espelho da frontal é feito no Dart (igual em todos os aparelhos).
            .setMirrorMode(MirrorMode.MIRROR_MODE_OFF)
            .setResolutionSelector(previewSelector)
            .build()

        preview.setSurfaceProvider(mainExecutor) { request ->
            request.setTransformationInfoListener(mainExecutor) { info ->
                rotationDegrees = info.rotationDegrees
                maybeReady()
            }
            producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
                override fun onSurfaceAvailable() {}

                @Deprecated("Mantido por compatibilidade com o embedder")
                override fun onSurfaceCleanup() {
                    request.invalidate()
                }
            })
            producer.setSize(request.resolution.width, request.resolution.height)
            request.provideSurface(producer.surface, mainExecutor) {}
            resolution = request.resolution
            maybeReady()
        }

        val captureResolution = if (maxResolution) {
            ResolutionStrategy.HIGHEST_AVAILABLE_STRATEGY
        } else {
            ResolutionStrategy(Size(4000, 3000), ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER)
        }
        val captureSelectorBuilder = ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
            .setResolutionStrategy(captureResolution)
        if (maxResolution) {
            captureSelectorBuilder.setAllowedResolutionMode(
                ResolutionSelector.PREFER_HIGHER_RESOLUTION_OVER_CAPTURE_RATE,
            )
        }
        val capture = ImageCapture.Builder()
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
            .setTargetRotation(Surface.ROTATION_0)
            .setResolutionSelector(captureSelectorBuilder.build())
            .setJpegQuality(97)
            .setFlashMode(flashModeValue)
            .build()
        imageCapture = capture

        val analysis = ImageAnalysis.Builder()
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setResolutionStrategy(
                        ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER),
                    )
                    .build(),
            )
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
        analysis.setAnalyzer(analysisExecutor) { image ->
            var handedOff = false
            try {
                val now = System.currentTimeMillis()
                if (now - lastStats > 330) {
                    lastStats = now
                    val plane = image.planes[0]
                    LumaStats.compute(
                        plane.buffer, image.width, image.height, plane.rowStride, plane.pixelStride,
                        image.imageInfo.rotationDegrees,
                    )?.let { stats -> onStats(stats + ("macro" to (!isFront && isMacro())) + ("macroNative" to (!isFront && isNativeMacro()))) }
                }
                // ML Kit fecha o frame quando terminar.
                handedOff = sceneAnalyzer.submit(image, isFront)
            } finally {
                if (!handedOff) image.close()
            }
        }

        lifecycleRegistry.currentState = Lifecycle.State.RESUMED
        provider.unbindAll()
        camera = try {
            provider.bindToLifecycle(this, selector, preview, capture, analysis)
        } catch (e: Exception) {
            // Alguns aparelhos não aceitam análise junto com Extensions.
            try {
                provider.bindToLifecycle(this, selector, preview, capture)
            } catch (e2: Exception) {
                return fail("open_failed", e2.message)
            }
        }
        // Religou (retrato): volta o zoom que estava.
        zoomValue?.let { z ->
            val state = camera?.cameraInfo?.zoomState?.value
            camera?.cameraControl?.setZoomRatio(z.coerceIn(state?.minZoomRatio ?: 1f, state?.maxZoomRatio ?: 1f))
        }
    }

    /** Distância de foco atual em dioptrias (1 / metros). */
    @Volatile private var focusDiopters: Float? = null

    /** Lê a distância de foco a cada quadro (Camera2). */
    @androidx.annotation.OptIn(androidx.camera.camera2.interop.ExperimentalCamera2Interop::class)
    private fun watchFocusDistance(builder: Preview.Builder) {
        try {
            androidx.camera.camera2.interop.Camera2Interop.Extender(builder).setSessionCaptureCallback(
                object : android.hardware.camera2.CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureCompleted(
                        session: android.hardware.camera2.CameraCaptureSession,
                        request: android.hardware.camera2.CaptureRequest,
                        result: android.hardware.camera2.TotalCaptureResult,
                    ) {
                        focusDiopters = result.get(android.hardware.camera2.CaptureResult.LENS_FOCUS_DISTANCE)
                    }
                },
            )
        } catch (_: Throwable) {
        }
    }

    /**
     * Foto macro: lente focando a menos de ~20 cm (5 dioptrias), perto do
     * foco mínimo da câmera.
     */
    private fun isMacro(): Boolean {
        val d = focusDiopters ?: return false
        return d >= 5f
    }

    /**
     * Macro de verdade: a câmera em uso foca a 5 cm ou menos (20 dioptrias).
     * A maioria dos Android foca a ~10 cm na câmera principal; as lentes
     * macro separadas (2 MP) não ficam acessíveis para outros apps.
     */
    @androidx.annotation.OptIn(androidx.camera.camera2.interop.ExperimentalCamera2Interop::class)
    private fun macroCapable(): Boolean {
        if (isFront) return false
        val info = camera?.cameraInfo ?: return false
        return try {
            val min = androidx.camera.camera2.interop.Camera2CameraInfo.from(info)
                .getCameraCharacteristic(android.hardware.camera2.CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE)
            min != null && min >= 20f
        } catch (_: Throwable) {
            false
        }
    }

    /** Macro de verdade ligado: lente capaz, focando a menos de ~10 cm. */
    private fun isNativeMacro(): Boolean {
        val d = focusDiopters ?: return false
        return d >= 10f && macroCapable()
    }

    private fun maybeReady(force: Boolean = false) {
        val callback = openCallback ?: return
        val producer = surfaceProducer ?: return
        val res = resolution ?: return
        val handles = producer.handlesCropAndRotation()
        if (!handles && rotationDegrees == null && !force) return
        openCallback = null

        val zoom = camera?.cameraInfo?.zoomState?.value
        val turns = if (handles) 0 else ((rotationDegrees ?: 0) / 90) % 4
        val photo = imageCapture?.resolutionInfo?.resolution
        callback(
            mapOf(
                "textureId" to producer.id(),
                "width" to res.width,
                "height" to res.height,
                "quarterTurns" to turns,
                "mirror" to isFront,
                "isFront" to isFront,
                "minZoom" to (zoom?.minZoomRatio ?: 1f).toDouble(),
                "maxZoom" to minOf(zoom?.maxZoomRatio ?: 1f, 10f).toDouble(),
                "hasFlash" to (camera?.cameraInfo?.hasFlashUnit() ?: false),
                "enhancement" to enhancement,
                "photoMegapixels" to photo?.let { it.width.toDouble() * it.height / 1_000_000.0 },
                "nativePortrait" to bokehAvailable,
                "macroCapable" to macroCapable(),
            ),
            null,
            null,
        )
    }

    private fun fail(code: String, message: String?) {
        val callback = openCallback ?: return
        openCallback = null
        callback(null, code, message)
    }

    private var flashModeValue = ImageCapture.FLASH_MODE_OFF
    private var zoomValue: Float? = null

    fun setFlash(mode: String) {
        flashModeValue = when (mode) {
            "auto" -> ImageCapture.FLASH_MODE_AUTO
            "on" -> ImageCapture.FLASH_MODE_ON
            else -> ImageCapture.FLASH_MODE_OFF
        }
        imageCapture?.flashMode = flashModeValue
    }

    fun setZoom(zoom: Float) {
        zoomValue = zoom
        val cam = camera ?: return
        val state = cam.cameraInfo.zoomState.value
        val clamped = zoom.coerceIn(state?.minZoomRatio ?: 1f, state?.maxZoomRatio ?: 1f)
        cam.cameraControl.setZoomRatio(clamped)
    }

    /** (x, y) normalizados como aparecem na tela (retrato, já espelhado). */
    fun setFocus(x: Float, y: Float) {
        val cam = camera ?: return
        val display = currentDisplay() ?: return
        val factory = DisplayOrientedMeteringPointFactory(display, cam.cameraInfo, 1f, 1f)
        val point = factory.createPoint(x, y)
        val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE)
            .setAutoCancelDuration(4, TimeUnit.SECONDS)
            .build()
        cam.cameraControl.startFocusAndMetering(action)
    }

    @Suppress("DEPRECATION")
    private fun currentDisplay(): Display? {
        val act = activityProvider()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            act?.display
        } else {
            (context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager)?.defaultDisplay
        }
    }

    @Volatile var beauty = BeautySettings()
    @Volatile var portrait = false
    @Volatile var portraitStrength = 0f

    /** Modelo do MediaPipe para achar os lábios com precisão (maquiagem). */
    @Volatile var faceModelPath: String? = null

    /**
     * Retrato: se o celular tem o modo Bokeh do fabricante, religa a câmera
     * com ele (desfoque do próprio aparelho). Senão, desfoque simulado.
     */
    fun setPortrait(on: Boolean, strength: Float) {
        val changed = portrait != on
        portrait = on
        portraitStrength = strength
        if (!changed || !bokehAvailable) return
        main.post {
            val provider = provider ?: return@post
            val normal = normalSelector ?: return@post
            if (closed) return@post
            val selector = if (on) bokehSelector() ?: normal else normal
            bind(provider, selector, maxRes)
        }
    }

    fun takePicture(deviceRotation: Int, clarity: Float, grade: PhotoGrade, cropAspect: Float, onCaptured: () -> Unit, callback: InfoCallback) {
        val beautyNow = beauty
        // Com o Bokeh do fabricante a foto já vem com o fundo desfocado.
        val portraitNow = portrait && !bokehActive
        val strengthNow = portraitStrength
        val modelPath = faceModelPath
        val capture = imageCapture ?: return callback(null, "not_open", "Câmera fechada")
        // Rotação da foto = como a pessoa segura o celular.
        capture.targetRotation = when ((deviceRotation % 360 + 360) % 360) {
            90 -> Surface.ROTATION_90
            180 -> Surface.ROTATION_180
            270 -> Surface.ROTATION_270
            else -> Surface.ROTATION_0
        }
        val raw = File(context.cacheDir, "editai_raw_${System.nanoTime()}.jpg")
        val metadata = ImageCapture.Metadata().apply { isReversedHorizontal = isFront }
        val options = ImageCapture.OutputFileOptions.Builder(raw).setMetadata(metadata).build()

        capture.takePicture(options, io, object : ImageCapture.OnImageSavedCallback {
            override fun onImageSaved(output: ImageCapture.OutputFileResults) {
                onCaptured()
                processor.execute {
                    try {
                        if (beautyNow.makeup > 0.01f) Lips.ensure(context, modelPath)
                        val out = File(context.cacheDir, "editai_camera_${System.currentTimeMillis()}.jpg")
                        val (w, h) = PhotoProcessor.process(raw, out, clarity, beautyNow, portraitNow, grade, cropAspect, strengthNow)
                        raw.delete()
                        callback(mapOf("path" to out.absolutePath, "width" to w, "height" to h), null, null)
                    } catch (e: Throwable) {
                        callback(null, "capture_failed", e.message)
                    }
                }
            }

            override fun onError(exception: ImageCaptureException) {
                onCaptured()
                callback(null, "capture_failed", exception.message)
            }
        })
    }

    fun close() {
        closed = true
        main.removeCallbacksAndMessages(null)
        main.post {
            try {
                provider?.unbindAll()
            } catch (_: Exception) {}
            if (lifecycleRegistry.currentState != Lifecycle.State.INITIALIZED) {
                lifecycleRegistry.currentState = Lifecycle.State.DESTROYED
            }
            surfaceProducer?.release()
            surfaceProducer = null
            sceneAnalyzer.close()
            analysisExecutor.shutdown()
            io.shutdown()
            processor.shutdown()
        }
    }
}
