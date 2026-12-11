package com.editaiapp.editai_camera

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.camera.core.CameraSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import io.flutter.view.TextureRegistry

class EditaiCameraPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var channel: MethodChannel
    private lateinit var events: EventChannel
    private lateinit var context: Context
    private lateinit var textures: TextureRegistry
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var eventSink: EventChannel.EventSink? = null
    private var session: CameraSession? = null
    private var pendingPermission: ((Boolean) -> Unit)? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        textures = binding.textureRegistry
        channel = MethodChannel(binding.binaryMessenger, "com.editaiapp/editai_camera")
        channel.setMethodCallHandler(this)
        events = EventChannel(binding.binaryMessenger, "com.editaiapp/editai_camera/events")
        events.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        events.setStreamHandler(null)
        closeSession()
    }

    // ---- Activity (permissão) ----

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermission?.invoke(granted)
        pendingPermission = null
        return true
    }

    private fun ensurePermission(callback: (Boolean) -> Unit) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            callback(true)
            return
        }
        val act = activity ?: return callback(false)
        pendingPermission = callback
        ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.CAMERA), PERMISSION_REQUEST)
    }

    // ---- Eventos ----

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    // ---- Métodos ----

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "availableCameras" -> {
                val future = ProcessCameraProvider.getInstance(context)
                future.addListener({
                    try {
                        val provider = future.get()
                        result.success(
                            mapOf(
                                "back" to provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA),
                                "front" to provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA),
                            ),
                        )
                    } catch (e: Exception) {
                        result.success(mapOf("back" to false, "front" to false))
                    }
                }, ContextCompat.getMainExecutor(context))
            }

            "open" -> {
                val front = call.argument<Boolean>("front") ?: false
                val maxResolution = call.argument<Boolean>("maxResolution") ?: false
                val faceModelPath = call.argument<String>("faceModelPath")
                ensurePermission { granted ->
                    if (!granted) {
                        result.error("permission_denied", "Sem acesso à câmera", null)
                        return@ensurePermission
                    }
                    closeSession()
                    val newSession = CameraSession(
                        context,
                        { activity },
                        textures,
                        onStats = { stats -> main.post { eventSink?.success(stats + ("type" to "stats")) } },
                        onScene = { scene -> main.post { eventSink?.success(scene) } },
                    )
                    session = newSession
                    newSession.faceModelPath = faceModelPath
                    newSession.open(front, maxResolution) { info, code, message ->
                        if (info != null) {
                            result.success(info)
                        } else {
                            if (session === newSession) closeSession()
                            result.error(code ?: "open_failed", message, null)
                        }
                    }
                }
            }

            "close" -> {
                closeSession()
                result.success(null)
            }

            "setFlash" -> {
                session?.setFlash(call.argument<String>("mode") ?: "off")
                result.success(null)
            }

            "setZoom" -> {
                session?.setZoom((call.argument<Double>("zoom") ?: 1.0).toFloat())
                result.success(null)
            }

            "setFocusPoint" -> {
                session?.setFocus(
                    (call.argument<Double>("x") ?: 0.5).toFloat(),
                    (call.argument<Double>("y") ?: 0.5).toFloat(),
                )
                result.success(null)
            }

            "setBeauty" -> {
                session?.beauty = BeautySettings(
                    (call.argument<Double>("smooth") ?: 0.0).toFloat(),
                    (call.argument<Double>("makeup") ?: 0.0).toFloat(),
                    (call.argument<Double>("lipR") ?: 0.78).toFloat(),
                    (call.argument<Double>("lipG") ?: 0.30).toFloat(),
                    (call.argument<Double>("lipB") ?: 0.36).toFloat(),
                )
                result.success(null)
            }

            "setPortrait" -> {
                session?.setPortrait(
                    call.argument<Boolean>("enabled") ?: false,
                    (call.argument<Double>("strength") ?: 0.5).toFloat().coerceIn(0f, 1f),
                )
                result.success(null)
            }

            "takePicture" -> {
                val current = session
                if (current == null) {
                    result.error("not_open", "Câmera fechada", null)
                    return
                }
                current.takePicture(
                    call.argument<Int>("deviceRotation") ?: 0,
                    (call.argument<Double>("clarity") ?: 0.0).toFloat(),
                    PhotoGrade(
                        call.argument<List<Double>>("colorMatrix")
                            ?.takeIf { it.size == 20 }
                            ?.map { it.toFloat() }
                            ?.toFloatArray(),
                        (call.argument<Double>("vignette") ?: 0.0).toFloat(),
                        (call.argument<Double>("filmLook") ?: 0.0).toFloat(),
                        call.argument<List<Double>>("editaiGrade")
                            ?.takeIf { it.size == 44 }
                            ?.map { it.toFloat() }
                            ?.toFloatArray(),
                    ),
                    (call.argument<Double>("cropAspect") ?: 0.0).toFloat(),
                    onCaptured = {
                        val id = call.argument<Int>("requestId") ?: 0
                        main.post { eventSink?.success(mapOf("type" to "captured", "requestId" to id)) }
                    },
                ) { info, code, message ->
                    main.post {
                        if (info != null) result.success(info) else result.error(code ?: "capture_failed", message, null)
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun closeSession() {
        session?.close()
        session = null
    }

    companion object {
        private const val PERMISSION_REQUEST = 4721
    }
}
