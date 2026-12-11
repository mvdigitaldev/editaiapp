import AVFoundation
import Flutter
import UIKit

public class EditaiCameraPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private let registry: FlutterTextureRegistry
  private var session: EditaiCameraSession?
  private var eventSink: FlutterEventSink?

  init(registry: FlutterTextureRegistry) {
    self.registry = registry
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = EditaiCameraPlugin(registry: registrar.textures())
    let channel = FlutterMethodChannel(
      name: "com.editaiapp/editai_camera", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)
    let events = FlutterEventChannel(
      name: "com.editaiapp/editai_camera/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  // MARK: - Eventos

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  // MARK: - Métodos

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "availableCameras":
      result([
        "back": EditaiCameraSession.findDevice(front: false) != nil,
        "front": EditaiCameraSession.findDevice(front: true) != nil,
      ])

    case "open":
      let front = args["front"] as? Bool ?? false
      let maxResolution = args["maxResolution"] as? Bool ?? false
      let faceModelPath = args["faceModelPath"] as? String
      ensurePermission { [weak self] granted in
        guard let self = self else { return }
        guard granted else {
          result(FlutterError(code: "permission_denied", message: "Sem acesso à câmera", details: nil))
          return
        }
        self.closeSession()
        let session = EditaiCameraSession(
          front: front, maxResolution: maxResolution, registry: self.registry)
        session.onStats = { [weak self] stats in
          DispatchQueue.main.async {
            var payload: [String: Any] = ["type": "stats"]
            stats.forEach { payload[$0.key] = $0.value }
            self?.eventSink?(payload)
          }
        }
        session.sceneAnalyzer.configureBlink(modelPath: faceModelPath)
        DispatchQueue.global(qos: .userInitiated).async {
          LipFinder.shared.configure(modelPath: faceModelPath)
        }
        session.sceneAnalyzer.onScene = { [weak self] scene in
          DispatchQueue.main.async { self?.eventSink?(scene) }
        }
        session.open { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let info):
              self.session = session
              result(info)
            case .failure(let error):
              session.close()
              result(FlutterError(code: error.code, message: error.message, details: nil))
            }
          }
        }
      }

    case "close":
      closeSession()
      result(nil)

    case "setFlash":
      session?.setFlash(args["mode"] as? String ?? "off")
      result(nil)

    case "setZoom":
      session?.setZoom(CGFloat(args["zoom"] as? Double ?? 1))
      result(nil)

    case "setFocusPoint":
      session?.setFocus(
        x: CGFloat(args["x"] as? Double ?? 0.5), y: CGFloat(args["y"] as? Double ?? 0.5))
      result(nil)

    case "setBeauty":
      session?.setBeauty(
        BeautySettings(
          smooth: (args["smooth"] as? NSNumber)?.doubleValue ?? 0,
          makeup: (args["makeup"] as? NSNumber)?.doubleValue ?? 0,
          lip: (
            (args["lipR"] as? NSNumber)?.doubleValue ?? 0.78,
            (args["lipG"] as? NSNumber)?.doubleValue ?? 0.30,
            (args["lipB"] as? NSNumber)?.doubleValue ?? 0.36
          )))
      result(nil)

    case "setPortrait":
      session?.setPortrait(
        args["enabled"] as? Bool ?? false,
        strength: (args["strength"] as? NSNumber)?.doubleValue ?? 0.5)
      result(nil)

    case "takePicture":
      guard let session = session else {
        result(FlutterError(code: "not_open", message: "Câmera fechada", details: nil))
        return
      }
      session.takePicture(
        deviceRotation: args["deviceRotation"] as? Int ?? 0,
        clarity: args["clarity"] as? Double ?? 0,
        grade: Self.grade(from: args),
        cropAspect: (args["cropAspect"] as? NSNumber)?.doubleValue ?? 0,
        onCaptured: { [weak self] in
          let id = args["requestId"] as? Int ?? 0
          DispatchQueue.main.async {
            self?.eventSink?(["type": "captured", "requestId": id])
          }
        }
      ) { outcome in
        DispatchQueue.main.async {
          switch outcome {
          case .success(let info): result(info)
          case .failure(let error):
            result(FlutterError(code: error.code, message: error.message, details: nil))
          }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func grade(from args: [String: Any]) -> PhotoGrade? {
    let matrix = (args["colorMatrix"] as? [NSNumber])?.map { $0.doubleValue } ?? []
    let vignette = (args["vignette"] as? NSNumber)?.doubleValue ?? 0
    let film = (args["filmLook"] as? NSNumber)?.doubleValue ?? 0
    let editai = (args["editaiGrade"] as? [NSNumber])?.map { $0.doubleValue } ?? []
    let grade = PhotoGrade(
      matrix: matrix.count == 20 ? matrix : [], vignette: vignette, film: film,
      editai: editai.count == 44 ? editai : [])
    return grade.isActive ? grade : nil
  }

  private func closeSession() {
    session?.close()
    session = nil
  }

  private func ensurePermission(_ completion: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      completion(true)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async { completion(granted) }
      }
    default:
      completion(false)
    }
  }
}

struct CameraError: Error {
  let code: String
  let message: String
}
