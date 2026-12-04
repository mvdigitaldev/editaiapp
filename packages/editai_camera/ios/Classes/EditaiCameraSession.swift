import AVFoundation
import CoreImage
import Flutter
import UIKit

/// Uma sessão de câmera: preview numa textura do Flutter + foto em qualidade
/// máxima processada com Core Image.
final class EditaiCameraSession: NSObject, FlutterTexture,
  AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate
{
  typealias Completion = (Result<[String: Any], CameraError>) -> Void

  let isFront: Bool
  var onStats: (([String: Double]) -> Void)?
  let sceneAnalyzer = SceneAnalyzer()

  private let maxResolution: Bool
  private let registry: FlutterTextureRegistry
  private let session = AVCaptureSession()
  private let sessionQueue = DispatchQueue(label: "editai.camera.session")
  private let videoQueue = DispatchQueue(label: "editai.camera.video")
  private let processQueue = DispatchQueue(label: "editai.camera.process", qos: .userInitiated)
  private let videoOutput = AVCaptureVideoDataOutput()
  private let photoOutput = AVCapturePhotoOutput()
  private var device: AVCaptureDevice?
  private var textureId: Int64 = 0

  private let bufferLock = NSLock()
  private var latestBuffer: CVPixelBuffer?
  private var lastStatsTime: CFAbsoluteTime = 0

  private var flashMode: AVCaptureDevice.FlashMode = .off
  /// Fator de zoom do aparelho que corresponde ao "1×" da interface.
  /// Em câmeras virtuais com ultra-angular, 1.0 é o 0,5×.
  private var zoomBase: CGFloat = 1
  private var photoDimensions: CMVideoDimensions?
  private var firstFrameSize: CGSize?
  private let firstFrame = DispatchSemaphore(value: 0)

  private var photoCompletion: Completion?
  private var pendingClarity: Double = 0

  private lazy var ciContext = CIContext(options: [.cacheIntermediates: false])

  init(front: Bool, maxResolution: Bool, registry: FlutterTextureRegistry) {
    self.isFront = front
    self.maxResolution = maxResolution
    self.registry = registry
    super.init()
  }

  // MARK: - Dispositivo

  static func findDevice(front: Bool) -> AVCaptureDevice? {
    let types: [AVCaptureDevice.DeviceType] =
      front
      // iPhone 17 / Air: a frontal "Center Stage" (sensor quadrado em
      // retrato) aparece como ultra-angular. Sem isso o preview sai torto.
      ? [.builtInUltraWideCamera, .builtInTrueDepthCamera, .builtInWideAngleCamera]
      : [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: types, mediaType: .video, position: front ? .front : .back)
    for type in types {
      if let d = discovery.devices.first(where: { $0.deviceType == type }) { return d }
    }
    return discovery.devices.first
  }

  // MARK: - Abrir / fechar

  func open(_ completion: @escaping Completion) {
    sessionQueue.async { [self] in
      do {
        var info = try configure()
        session.startRunning()
        // Usa o tamanho real do primeiro quadro (não supõe a orientação).
        if firstFrame.wait(timeout: .now() + 2) == .success, let size = firstFrameSize {
          info["width"] = Int(size.width)
          info["height"] = Int(size.height)
        }
        completion(.success(info))
      } catch let error as CameraError {
        completion(.failure(error))
      } catch {
        completion(.failure(CameraError(code: "open_failed", message: error.localizedDescription)))
      }
    }
  }

  private func configure() throws -> [String: Any] {
    guard let device = Self.findDevice(front: isFront) else {
      throw CameraError(code: "no_camera", message: "Câmera não encontrada")
    }
    self.device = device

    session.beginConfiguration()
    session.sessionPreset = .photo

    let input = try AVCaptureDeviceInput(device: device)
    guard session.canAddInput(input) else {
      session.commitConfiguration()
      throw CameraError(code: "open_failed", message: "Entrada da câmera indisponível")
    }
    session.addInput(input)

    videoOutput.videoSettings = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ]
    videoOutput.alwaysDiscardsLateVideoFrames = true
    videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
    if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

    if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
    photoOutput.maxPhotoQualityPrioritization = .quality
    configurePhotoDimensions(device)

    // Preview sempre em retrato; frontal espelhada (como o app Câmera).
    if let connection = videoOutput.connection(with: .video) {
      Self.setOrientation(connection, .portrait)
      if connection.isVideoMirroringSupported {
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = isFront
      }
    }
    session.commitConfiguration()

    // Zoom: em câmeras com ultra-angular, o "1×" é a grande-angular.
    if device.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }),
      let first = device.virtualDeviceSwitchOverVideoZoomFactors.first
    {
      zoomBase = CGFloat(truncating: first)
    }

    try device.lockForConfiguration()
    device.videoZoomFactor = min(zoomBase, device.maxAvailableVideoZoomFactor)
    if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
    if device.isExposureModeSupported(.continuousAutoExposure) {
      device.exposureMode = .continuousAutoExposure
    }
    if device.isLowLightBoostSupported { device.automaticallyEnablesLowLightBoostWhenAvailable = true }
    if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = true }
    device.unlockForConfiguration()

    textureId = registry.register(self)

    let dims = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
    let maxZoomFactor = min(device.maxAvailableVideoZoomFactor, zoomBase * 10)
    var info: [String: Any] = [
      "textureId": textureId,
      // Buffer já chega em retrato (rotação 90° na conexão).
      "width": Int(min(dims.width, dims.height)),
      "height": Int(max(dims.width, dims.height)),
      "quarterTurns": 0,
      "mirror": false,
      "isFront": isFront,
      "minZoom": Double(device.minAvailableVideoZoomFactor / zoomBase),
      "maxZoom": Double(maxZoomFactor / zoomBase),
      "hasFlash": device.hasFlash,
      "enhancement": "quality",
    ]
    if let p = photoDimensions {
      info["photoMegapixels"] = Double(p.width) * Double(p.height) / 1_000_000
    }
    return info
  }

  private func configurePhotoDimensions(_ device: AVCaptureDevice) {
    if #available(iOS 16.0, *) {
      let all = device.activeFormat.supportedMaxPhotoDimensions.sorted {
        Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height)
      }
      guard let largest = all.last else { return }
      photoOutput.maxPhotoDimensions = largest
      if maxResolution {
        photoDimensions = largest
      } else {
        // Até ~24 MP: nitidez ótima e arquivo leve (padrão do iPhone).
        photoDimensions =
          all.last(where: { Int64($0.width) * Int64($0.height) <= 25_000_000 }) ?? all.first
      }
    } else {
      photoOutput.isHighResolutionCaptureEnabled = true
    }
  }

  func close() {
    let id = textureId
    sessionQueue.async { [self] in
      if session.isRunning { session.stopRunning() }
      videoOutput.setSampleBufferDelegate(nil, queue: nil)
      DispatchQueue.main.async {
        if id != 0 { self.registry.unregisterTexture(id) }
      }
    }
  }

  /// Orientação da imagem. Usa `videoOrientation` (e não o ângulo em graus)
  /// porque assim o iOS compensa sozinho sensores montados de outro jeito,
  /// como a frontal Center Stage do iPhone 17 (bug conhecido do ângulo).
  @available(iOS, deprecated: 17.0)
  private static func setOrientation(
    _ connection: AVCaptureConnection, _ orientation: AVCaptureVideoOrientation
  ) {
    if connection.isVideoOrientationSupported {
      connection.videoOrientation = orientation
    }
  }

  /// Rotação do aparelho (graus anti-horário) → orientação da foto.
  static func orientation(forDeviceRotation rotation: Int) -> AVCaptureVideoOrientation {
    switch (rotation % 360 + 360) % 360 {
    case 90: return .landscapeRight  // topo para a esquerda
    case 180: return .portraitUpsideDown
    case 270: return .landscapeLeft  // topo para a direita
    default: return .portrait
    }
  }

  // MARK: - Controles

  func setFlash(_ mode: String) {
    switch mode {
    case "auto": flashMode = .auto
    case "on": flashMode = .on
    default: flashMode = .off
    }
  }

  func setZoom(_ zoom: CGFloat) {
    sessionQueue.async { [self] in
      guard let device = device else { return }
      let factor = max(
        device.minAvailableVideoZoomFactor,
        min(zoom * zoomBase, device.maxAvailableVideoZoomFactor))
      do {
        try device.lockForConfiguration()
        device.ramp(toVideoZoomFactor: factor, withRate: 8)
        device.unlockForConfiguration()
      } catch {}
    }
  }

  /// (x, y) como aparece na tela em retrato.
  func setFocus(x: CGFloat, y: CGFloat) {
    sessionQueue.async { [self] in
      guard let device = device else { return }
      // Sensor é paisagem: girar 90° (e desfazer o espelho da frontal).
      let point = isFront ? CGPoint(x: y, y: x) : CGPoint(x: y, y: 1 - x)
      do {
        try device.lockForConfiguration()
        if device.isFocusPointOfInterestSupported {
          device.focusPointOfInterest = point
          if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
        }
        if device.isExposurePointOfInterestSupported {
          device.exposurePointOfInterest = point
          if device.isExposureModeSupported(.autoExpose) { device.exposureMode = .autoExpose }
        }
        device.isSubjectAreaChangeMonitoringEnabled = true
        device.unlockForConfiguration()
      } catch {}
    }
  }

  // MARK: - Foto

  func takePicture(deviceRotation: Int, clarity: Double, completion: @escaping Completion) {
    sessionQueue.async { [self] in
      guard photoCompletion == nil else {
        completion(.failure(CameraError(code: "busy", message: "Foto em andamento")))
        return
      }
      guard let connection = photoOutput.connection(with: .video) else {
        completion(.failure(CameraError(code: "capture_failed", message: "Sem conexão de foto")))
        return
      }

      // Foto em pé conforme o jeito que a pessoa segura o celular.
      Self.setOrientation(connection, Self.orientation(forDeviceRotation: deviceRotation))
      if connection.isVideoMirroringSupported {
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = isFront
      }

      let settings: AVCapturePhotoSettings
      if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
        settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
      } else {
        settings = AVCapturePhotoSettings()
      }
      settings.photoQualityPrioritization = .quality
      if photoOutput.supportedFlashModes.contains(flashMode) {
        settings.flashMode = flashMode
      }
      if #available(iOS 16.0, *) {
        if let dims = photoDimensions { settings.maxPhotoDimensions = dims }
      } else {
        settings.isHighResolutionPhotoEnabled = true
      }

      pendingClarity = clarity
      photoCompletion = completion
      photoOutput.capturePhoto(with: settings, delegate: self)
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    let completion = photoCompletion
    let clarity = pendingClarity
    photoCompletion = nil

    guard error == nil, let data = photo.fileDataRepresentation() else {
      completion?(
        .failure(
          CameraError(
            code: "capture_failed", message: error?.localizedDescription ?? "Foto vazia")))
      return
    }

    processQueue.async { [self] in
      do {
        let result = try process(data: data, clarity: clarity)
        completion?(.success(result))
      } catch let e as CameraError {
        completion?(.failure(e))
      } catch {
        completion?(.failure(CameraError(code: "capture_failed", message: "\(error)")))
      }
    }
  }

  /// Aplica a orientação nos pixels, a nitidez/clareza e salva JPEG 95%.
  private func process(data: Data, clarity: Double) throws -> [String: Any] {
    guard var image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
      throw CameraError(code: "capture_failed", message: "Não foi possível ler a foto")
    }
    if clarity > 0 {
      image = Self.applyClarity(image, amount: clarity)
    }

    let colorSpace =
      image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let quality = CIImageRepresentationOption(
      rawValue: kCGImageDestinationLossyCompressionQuality as String)
    guard
      let jpeg = ciContext.jpegRepresentation(
        of: image, colorSpace: colorSpace, options: [quality: 0.95])
    else {
      throw CameraError(code: "capture_failed", message: "Falha ao gerar JPEG")
    }

    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      "editai_camera_\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
    try jpeg.write(to: url)
    var result: [String: Any] = [
      "path": url.path,
      "width": Int(image.extent.width),
      "height": Int(image.extent.height),
    ]
    if let score = SceneAnalyzer.aestheticsScore(of: image) {
      result["aesthetics"] = score
    }
    return result
  }

  /// "Clareza" no estilo das câmeras profissionais: contraste local (máscara
  /// de nitidez com raio grande) + detalhe fino + sombras levantadas.
  static func applyClarity(_ image: CIImage, amount: Double) -> CIImage {
    let extent = image.extent
    let scale = max(extent.width, extent.height) / 4000
    let a = max(0, min(1, amount))
    var out = image.clampedToExtent()
    out = out.applyingFilter(
      "CIUnsharpMask",
      parameters: [kCIInputRadiusKey: 28 * scale, kCIInputIntensityKey: 0.35 * a])
    out = out.applyingFilter(
      "CIUnsharpMask",
      parameters: [kCIInputRadiusKey: 1.6 * scale, kCIInputIntensityKey: 0.55 * a])
    out = out.applyingFilter(
      "CIHighlightShadowAdjust",
      parameters: ["inputShadowAmount": 0.25 * a, "inputHighlightAmount": 1 - 0.15 * a])
    out = out.applyingFilter("CIVibrance", parameters: ["inputAmount": 0.12 * a])
    return out.cropped(to: extent)
  }

  // MARK: - Preview (textura) e brilho

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    bufferLock.lock()
    defer { bufferLock.unlock() }
    guard let buffer = latestBuffer else { return nil }
    return Unmanaged.passRetained(buffer)
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    if firstFrameSize == nil {
      firstFrameSize = CGSize(
        width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
      firstFrame.signal()
    }
    bufferLock.lock()
    latestBuffer = buffer
    bufferLock.unlock()
    registry.textureFrameAvailable(textureId)

    let now = CFAbsoluteTimeGetCurrent()
    if now - lastStatsTime > 0.33, let stats = Self.lumaStats(buffer) {
      lastStatsTime = now
      onStats?(stats)
    }
    sceneAnalyzer.submit(buffer, isFront: isFront)
  }

  /// Brilho médio (0–255) da imagem, do centro (40%×40%) e da borda.
  static func lumaStats(_ buffer: CVPixelBuffer) -> [String: Double]? {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let width = CVPixelBufferGetWidth(buffer)
    let height = CVPixelBufferGetHeight(buffer)
    let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    let ptr = base.assumingMemoryBound(to: UInt8.self)
    let step = max(4, width / 40)
    let cx0 = Int(Double(width) * 0.3), cx1 = Int(Double(width) * 0.7)
    let cy0 = Int(Double(height) * 0.3), cy1 = Int(Double(height) * 0.7)

    var total = 0.0, totalN = 0.0, center = 0.0, centerN = 0.0, edge = 0.0, edgeN = 0.0
    var y = 0
    while y < height {
      let row = ptr + y * rowBytes
      var x = 0
      while x < width {
        let p = row + x * 4  // BGRA
        let luma = 0.114 * Double(p[0]) + 0.587 * Double(p[1]) + 0.299 * Double(p[2])
        total += luma
        totalN += 1
        if x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1 {
          center += luma
          centerN += 1
        } else {
          edge += luma
          edgeN += 1
        }
        x += step
      }
      y += step
    }
    guard totalN > 0, centerN > 0, edgeN > 0 else { return nil }
    return ["mean": total / totalN, "center": center / centerN, "edge": edge / edgeN]
  }
}
