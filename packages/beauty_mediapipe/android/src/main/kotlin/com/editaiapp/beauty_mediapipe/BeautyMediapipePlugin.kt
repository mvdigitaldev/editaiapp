package com.editaiapp.beauty_mediapipe

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

class BeautyMediapipePlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private var applicationContext: android.content.Context? = null
    private var faceBridge: FaceLandmarkerBridge? = null
    private var poseBridge: PoseLandmarkerBridge? = null
    private var segmenterBridge: ImageSegmenterBridge? = null
    private var segmenterModelPath: String? = null
    private var facePartsModelPath: String? = null
    private var personSegmenterDisabled = false
    private var facePartsSegmenterDisabled = false
    private var exportBackend: BodyReshapeVulkanBackend? = null
    private var skinBackend: SkinRetouchBackend? = null
    private var faceMeshBackend: FaceMeshGlesBackend? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
        faceBridge = FaceLandmarkerBridge(binding.applicationContext)
        poseBridge = PoseLandmarkerBridge(binding.applicationContext)
        segmenterBridge = ImageSegmenterBridge(binding.applicationContext)
        exportBackend = BodyReshapeVulkanBackend()
        skinBackend = SkinRetouchBackend()
        faceMeshBackend = FaceMeshGlesBackend()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        applicationContext = null
        faceBridge?.dispose()
        faceBridge = null
        poseBridge?.dispose()
        poseBridge = null
        segmenterBridge?.dispose()
        segmenterBridge = null
        exportBackend?.dispose()
        exportBackend = null
        skinBackend?.dispose()
        skinBackend = null
        faceMeshBackend = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "initialize" -> {
                val facePath = call.argument<String>("faceModelPath")
                val posePath = call.argument<String>("poseModelPath")
                val segmenterPath = call.argument<String>("segmenterModelPath")
                val facePartsPath = call.argument<String>("facePartsModelPath")
                if (facePath.isNullOrBlank()) {
                    result.error("invalid_args", "faceModelPath is required", null)
                    return
                }
                run(result, "init_failed") {
                    segmenterBridge?.dispose()
                    personSegmenterDisabled = false
                    facePartsSegmenterDisabled = false
                    segmenterModelPath = segmenterPath
                    facePartsModelPath = facePartsPath
                    // Rosto e pose primeiro. O segmenter abre um shader GLES
                    // mesmo em CPU; no telemóvel esse shader falha e, se
                    // correr aqui, o detect seguinte devolve zero pontos.
                    faceBridge?.initialize(facePath)
                    if (!posePath.isNullOrBlank()) {
                        poseBridge?.initialize(posePath)
                    }
                    null
                }
            }

            "detectFace" -> {
                val bridge = faceBridge
                if (bridge == null) {
                    result.error("not_initialized", "Face bridge unavailable", null)
                    return
                }
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0
                if (bytes == null || bytes.isEmpty()) {
                    result.error("invalid_args", "bytes is required", null)
                    return
                }
                run(result, "detect_failed") {
                    bridge.detectFace(bytes, width, height, rotation)
                }
            }

            "detectFaces" -> {
                val bridge = faceBridge
                if (bridge == null) {
                    result.error("not_initialized", "Face bridge unavailable", null)
                    return
                }
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0
                if (bytes == null || bytes.isEmpty()) {
                    result.error("invalid_args", "bytes is required", null)
                    return
                }
                run(result, "detect_failed") {
                    bridge.detectFaces(bytes, width, height, rotation)
                }
            }

            "detectPose" -> {
                val bridge = poseBridge
                if (bridge == null) {
                    result.error("not_initialized", "Pose bridge unavailable", null)
                    return
                }
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0
                if (bytes == null || bytes.isEmpty()) {
                    result.error("invalid_args", "bytes is required", null)
                    return
                }
                run(result, "detect_failed") {
                    bridge.detectPose(bytes, width, height, rotation)
                }
            }

            "detectPersonMask" -> {
                val bridge = segmenterBridge
                if (bridge == null) {
                    result.error("not_initialized", "Segmenter bridge unavailable", null)
                    return
                }
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0
                if (bytes == null || bytes.isEmpty()) {
                    result.error("invalid_args", "bytes is required", null)
                    return
                }
                run(result, "detect_failed") {
                    ensurePersonSegmenter()
                    bridge.detectPersonMask(bytes, width, height, rotation)
                }
            }

            "detectFaceParts" -> {
                val bridge = segmenterBridge
                if (bridge == null) {
                    result.error("not_initialized", "Segmenter bridge unavailable", null)
                    return
                }
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0
                if (bytes == null || bytes.isEmpty()) {
                    result.error("invalid_args", "bytes is required", null)
                    return
                }
                run(result, "detect_failed") {
                    ensureFacePartsSegmenter()
                    bridge.detectFaceParts(bytes, width, height, rotation)
                }
            }

            "detectFaceParsing" -> {
                // BiSeNet TFLite ainda não empacotado — mapper Dart assume (Sprint 4).
                result.success(null)
            }

            "dispose" -> {
                faceBridge?.dispose()
                poseBridge?.dispose()
                segmenterBridge?.dispose()
                result.success(null)
            }

            "probeExportCapabilities" -> {
                val base: MutableMap<String, Any> =
                    exportBackend?.capabilities()?.toMutableMap()
                        ?: mutableMapOf(
                            "metal" to false,
                            "vulkan" to false,
                            "openGlEs" to false,
                            "nativeJpegEncode" to false,
                        )
                val skin = skinBackend
                base["skinRetouch"] = skin?.isAvailable() == true
                base["skinGpu"] = skin?.isGpuAvailable() == true
                base["faceMeshMetal"] = false
                base["faceMeshGles"] = faceMeshBackend?.isAvailable() == true
                result.success(base)
            }

            "faceMeshWarpExport" -> {
                val backend = faceMeshBackend
                if (backend == null || !backend.isAvailable()) {
                    result.error("unavailable", "Face mesh GLES export unavailable", null)
                    return
                }
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                if (args == null) {
                    result.error("invalid_args", "args required", null)
                    return
                }
                try {
                    result.success(backend.warpExport(args))
                } catch (e: Throwable) {
                    result.error("face_mesh_warp_failed", e.message ?: e.toString(), null)
                }
            }

            "skinRetouchExport" -> {
                val backend = skinBackend
                if (backend == null || !backend.isAvailable()) {
                    result.error("unavailable", "Skin retouch unavailable", null)
                    return
                }
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                if (args == null) {
                    result.error("invalid_args", "args required", null)
                    return
                }
                try {
                    result.success(backend.skinRetouch(args))
                } catch (e: Throwable) {
                    result.error("skin_failed", e.message ?: e.toString(), null)
                }
            }

            "warpExport" -> {
                val backend = exportBackend
                if (backend == null || !backend.isAvailable()) {
                    result.error("unavailable", "GLES export unavailable", null)
                    return
                }
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                if (args == null) {
                    result.error("invalid_args", "args required", null)
                    return
                }
                try {
                    result.success(backend.warpExport(args))
                } catch (e: Throwable) {
                    result.error("warp_failed", e.message ?: e.toString(), null)
                }
            }

            "encodeJpeg" -> {
                val backend = exportBackend
                if (backend == null) {
                    result.error("unavailable", "JPEG encode unavailable", null)
                    return
                }
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                if (args == null) {
                    result.error("invalid_args", "args required", null)
                    return
                }
                try {
                    result.success(backend.encodeJpeg(args))
                } catch (e: Throwable) {
                    result.error("encode_failed", e.message ?: e.toString(), null)
                }
            }

            "releaseExportResource" -> result.success(null)

            "getThermalState" -> {
                val ctx = applicationContext
                val status = if (ctx != null && android.os.Build.VERSION.SDK_INT >= 29) {
                    val pm = ctx.getSystemService(android.content.Context.POWER_SERVICE)
                        as? android.os.PowerManager
                    pm?.currentThermalStatus
                        ?: android.os.PowerManager.THERMAL_STATUS_NONE
                } else {
                    android.os.PowerManager.THERMAL_STATUS_NONE
                }
                val mapped = when (status) {
                    android.os.PowerManager.THERMAL_STATUS_NONE,
                    android.os.PowerManager.THERMAL_STATUS_LIGHT -> "nominal"
                    android.os.PowerManager.THERMAL_STATUS_MODERATE -> "fair"
                    android.os.PowerManager.THERMAL_STATUS_SEVERE -> "serious"
                    android.os.PowerManager.THERMAL_STATUS_CRITICAL,
                    android.os.PowerManager.THERMAL_STATUS_EMERGENCY,
                    android.os.PowerManager.THERMAL_STATUS_SHUTDOWN -> "critical"
                    else -> "nominal"
                }
                result.success(mapped)
            }

            "probeHotPathCapabilities" -> {
                result.success(
                    mapOf(
                        "ffiAvailable" to false,
                        "sharedMemorySupported" to false,
                    ),
                )
            }

            else -> result.notImplemented()
        }
    }

    /// A máscara corre depois do rosto e da pose. Se o shader falhar, fica
    /// desligada: não volta a tentar em cada slider.
    private fun ensurePersonSegmenter() {
        if (personSegmenterDisabled) {
            return
        }
        val bridge = segmenterBridge ?: return
        if (bridge.isPersonReady) {
            return
        }
        val path = segmenterModelPath
        if (path.isNullOrBlank()) {
            return
        }
        try {
            bridge.initialize(path)
        } catch (e: Throwable) {
            personSegmenterDisabled = true
            android.util.Log.w(CHANNEL_NAME, "person segmenter unavailable: ${e.message}")
        }
    }

    private fun ensureFacePartsSegmenter() {
        if (facePartsSegmenterDisabled) {
            return
        }
        val bridge = segmenterBridge ?: return
        if (bridge.isFacePartsReady) {
            return
        }
        val path = facePartsModelPath
        if (path.isNullOrBlank()) {
            return
        }
        try {
            bridge.initializeFaceParts(path)
        } catch (e: Throwable) {
            facePartsSegmenterDisabled = true
            android.util.Log.w(CHANNEL_NAME, "faceParts segmenter unavailable: ${e.message}")
        }
    }

    /// Corre na thread principal. Fora dela o MediaPipe do telemóvel não
    /// devolve e a foto fica na espera. A foto já está no ecrã antes disto.
    private fun run(result: Result, code: String, block: () -> Any?) {
        try {
            result.success(block())
        } catch (e: Throwable) {
            result.error(code, e.message ?: e.toString(), null)
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.editaiapp/beauty_mediapipe"
    }
}
