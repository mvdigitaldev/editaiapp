import AVFoundation
import CoreImage
import Flutter
import Metal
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

  /// Fotos em andamento (várias ao mesmo tempo: a pessoa pode tirar a
  /// próxima enquanto a anterior ainda está sendo processada).
  private struct PendingPhoto {
    let completion: Completion
    let onCaptured: (() -> Void)?
    let clarity: Double
    let grade: PhotoGrade?
    let crop: Double
    let beauty: BeautySettings
    let portrait: Bool
    let portraitStrength: Double
    let depth: Bool
  }
  private var pendingPhotos: [Int64: PendingPhoto] = [:]
  private let pendingLock = NSLock()
  private static let maxInFlight = 4
  /// Profundidade real (2 câmeras / TrueDepth) ligada para o retrato.
  private var depthEnabled = false

  private lazy var ciContext = CIContext(options: [.cacheIntermediates: false])

  // Beleza ao vivo (pele lisa / maquiagem).
  private let beautyLock = NSLock()
  private var beauty = BeautySettings()
  private let faceQueue = DispatchQueue(label: "editai.camera.faces", qos: .userInitiated)
  private var faceBusy = false
  private var trackedFaces: [FaceGeometry] = []
  private var facesTime: CFAbsoluteTime = 0
  private var portrait = false
  /// Força do desfoque do retrato (0 = f/13, 1 = f/1.4).
  private var portraitStrength: Double = 0
  private let maskQueue = DispatchQueue(label: "editai.camera.portrait", qos: .userInitiated)
  private var maskBusy = false
  private var latestMask: CIImage?
  private lazy var maskContext = CIContext(options: [.cacheIntermediates: false])
  private var maskTime: CFAbsoluteTime = 0
  private var beautyPool: CVPixelBufferPool?
  private var beautyPoolSize: CGSize = .zero
  private lazy var previewContext: CIContext = {
    let options: [CIContextOption: Any] = [.cacheIntermediates: false]
    if let device = MTLCreateSystemDefaultDevice() {
      return CIContext(mtlDevice: device, options: options)
    }
    return CIContext(options: options)
  }()
  private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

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
    // Fotos seguidas sem esperar (como o app Câmera): obturador sem atraso,
    // próxima foto enquanto a anterior processa e, quando a pessoa toca
    // rápido várias vezes, o iPhone prioriza a velocidade.
    if #available(iOS 17.0, *) {
      if photoOutput.isZeroShutterLagSupported { photoOutput.isZeroShutterLagEnabled = true }
      if photoOutput.isResponsiveCaptureSupported {
        photoOutput.isResponsiveCaptureEnabled = true
        if photoOutput.isFastCapturePrioritizationSupported {
          photoOutput.isFastCapturePrioritizationEnabled = true
        }
      }
    }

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
      "liveBeauty": true,
      // Retrato com a profundidade real das câmeras (desfoque da Apple).
      "nativePortrait": photoOutput.isDepthDataDeliverySupported,
      // Macro de verdade (lente que foca bem de perto).
      "macroCapable": macroCapable,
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

  func setBeauty(_ settings: BeautySettings) {
    beautyLock.lock()
    beauty = settings
    if !settings.isActive { trackedFaces = [] }
    beautyLock.unlock()
  }

  func setPortrait(_ on: Bool, strength: Double) {
    beautyLock.lock()
    let changed = portrait != on
    portrait = on
    portraitStrength = max(0, min(1, strength))
    if !on { latestMask = nil }
    beautyLock.unlock()
    if changed { setDepthDelivery(on) }
  }

  /// Liga a profundidade das câmeras só no retrato (fora dele a foto sai
  /// mais rápido e com a resolução toda).
  private func setDepthDelivery(_ on: Bool) {
    sessionQueue.async { [self] in
      guard photoOutput.isDepthDataDeliverySupported else { return }
      pendingLock.lock()
      let busy = !pendingPhotos.isEmpty
      pendingLock.unlock()
      // Não muda no meio de uma foto (a configuração reinicia a captura):
      // tenta de novo logo depois.
      if busy {
        sessionQueue.asyncAfter(deadline: .now() + 0.4) { [weak self] in
          guard let self = self, self.currentPortrait == on else { return }
          self.setDepthDelivery(on)
        }
        return
      }
      session.beginConfiguration()
      photoOutput.isDepthDataDeliveryEnabled = on
      if photoOutput.isPortraitEffectsMatteDeliverySupported {
        photoOutput.isPortraitEffectsMatteDeliveryEnabled = on
      }
      // Recorte do cabelo (fio a fio) da Apple: sem ele a borda do cabelo
      // fica "picotada" no desfoque.
      let hair = photoOutput.availableSemanticSegmentationMatteTypes.filter { $0 == .hair }
      photoOutput.enabledSemanticSegmentationMatteTypes = on ? hair : []
      session.commitConfiguration()
      depthEnabled = on && photoOutput.isDepthDataDeliveryEnabled
    }
  }

  private var currentPortrait: Bool {
    beautyLock.lock()
    defer { beautyLock.unlock() }
    return portrait
  }

  private var currentPortraitStrength: Double {
    beautyLock.lock()
    defer { beautyLock.unlock() }
    return portraitStrength
  }

  private var currentBeauty: BeautySettings {
    beautyLock.lock()
    defer { beautyLock.unlock() }
    return beauty
  }

  // MARK: - Foto

  func takePicture(
    deviceRotation: Int, clarity: Double, grade: PhotoGrade?, cropAspect: Double = 0,
    onCaptured: (() -> Void)? = nil,
    completion: @escaping Completion
  ) {
    sessionQueue.async { [self] in
      pendingLock.lock()
      let inFlight = pendingPhotos.count
      pendingLock.unlock()
      guard inFlight < Self.maxInFlight else {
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
      let portraitNow = currentPortrait
      let depth = portraitNow && depthEnabled && photoOutput.isDepthDataDeliveryEnabled
      if depth {
        // Profundidade real: o iPhone guarda o mapa de distância na foto.
        settings.isDepthDataDeliveryEnabled = true
        settings.embedsDepthDataInPhoto = true
        if photoOutput.isPortraitEffectsMatteDeliveryEnabled {
          settings.isPortraitEffectsMatteDeliveryEnabled = true
          settings.embedsPortraitEffectsMatteInPhoto = true
        }
        if !photoOutput.enabledSemanticSegmentationMatteTypes.isEmpty {
          settings.enabledSemanticSegmentationMatteTypes =
            photoOutput.enabledSemanticSegmentationMatteTypes
          settings.embedsSemanticSegmentationMattesInPhoto = true
        }
      }
      if #available(iOS 16.0, *) {
        if let dims = depth ? depthPhotoDimensions : photoDimensions {
          settings.maxPhotoDimensions = dims
        }
      } else {
        settings.isHighResolutionPhotoEnabled = true
      }

      let pending = PendingPhoto(
        completion: completion, onCaptured: onCaptured, clarity: clarity, grade: grade,
        crop: cropAspect, beauty: currentBeauty, portrait: portraitNow,
        portraitStrength: currentPortraitStrength, depth: depth)
      pendingLock.lock()
      pendingPhotos[settings.uniqueID] = pending
      pendingLock.unlock()
      photoOutput.capturePhoto(with: settings, delegate: self)
    }
  }

  /// Tamanho da foto no retrato com profundidade: ~12 MP (o mapa de
  /// profundidade não acompanha os tamanhos maiores em todos os iPhones).
  @available(iOS 16.0, *)
  private var depthPhotoDimensions: CMVideoDimensions? {
    guard let device = device else { return photoDimensions }
    let all = device.activeFormat.supportedMaxPhotoDimensions
    return all.filter { Int64($0.width) * Int64($0.height) <= 12_600_000 }
      .max { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }
      ?? photoDimensions
  }

  private func takePending(_ id: Int64) -> PendingPhoto? {
    pendingLock.lock()
    defer { pendingLock.unlock() }
    return pendingPhotos.removeValue(forKey: id)
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    guard let pending = takePending(photo.resolvedSettings.uniqueID) else { return }
    if pending.portrait {
    }
    // A foto já foi capturada: a pessoa pode tirar a próxima.
    pending.onCaptured?()

    guard error == nil, let data = photo.fileDataRepresentation() else {
      pending.completion(
        .failure(
          CameraError(
            code: "capture_failed", message: error?.localizedDescription ?? "Foto vazia")))
      return
    }

    processQueue.async { [self] in
      do {
        let result = try process(
          data: data, clarity: pending.clarity, beauty: pending.beauty,
          portrait: pending.portrait, portraitStrength: pending.portraitStrength,
          depth: pending.depth, grade: pending.grade, cropAspect: pending.crop)
        pending.completion(.success(result))
      } catch let e as CameraError {
        pending.completion(.failure(e))
      } catch {
        pending.completion(.failure(CameraError(code: "capture_failed", message: "\(error)")))
      }
    }
  }

  /// Foto que falhou antes de chegar ao processamento.
  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?
  ) {
    guard let pending = takePending(resolvedSettings.uniqueID) else { return }
    pending.onCaptured?()
    pending.completion(
      .failure(
        CameraError(
          code: "capture_failed", message: error?.localizedDescription ?? "Foto vazia")))
  }

  /// Aplica a orientação nos pixels, a nitidez/clareza e salva JPEG 95%.
  private func process(
    data: Data, clarity: Double, beauty: BeautySettings, portrait: Bool,
    portraitStrength: Double = 0.5, depth: Bool = false, grade: PhotoGrade?,
    cropAspect: Double = 0
  )
    throws
    -> [String: Any]
  {
    guard var image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
      throw CameraError(code: "capture_failed", message: "Não foi possível ler a foto")
    }
    let iso = Self.iso(of: image)
    // Retrato com profundidade real: o mesmo desfoque do app Fotos da Apple
    // (CIDepthBlurEffect), com a abertura escolhida na barrinha.
    var portraitDone = false
    if portrait && depth,
      let blurred = PortraitRenderer.depthBlur(
        data: data, strength: portraitStrength, context: ciContext, expected: image.extent)
    {
      // O filtro carrega a orientação do sensor nos metadados; os pixels já
      // estão em pé, então usa os metadados da foto normal (sem orientação).
      // Sem isso o JPEG sai com "girar 90°" e aparece deitado.
      image = blurred.settingProperties(Self.upright(image.properties))
      portraitDone = true
    }
    // HDR do iPhone (o brilho extra das luzes na tela XDR): guarda a razão
    // HDR ÷ normal para reaplicar depois dos ajustes. Sem isso a foto fica
    // "apagada" perto da do app Câmera. Retrato e Flash retrô ficam sem HDR.
    var hdrGain = (portrait || (grade?.film ?? 0) > 0) ? nil : Self.hdrGain(from: data, sdr: image)
    // Recorte no formato pedido (ex.: 9:16) antes do resto: menos pixels.
    if cropAspect > 0 && cropAspect < 1 {
      image = Self.centerCrop(image, shortOverLong: cropAspect)
      hdrGain = hdrGain.map { Self.centerCrop($0, shortOverLong: cropAspect) }
    }
    if clarity > 0 {
      image = Self.applyClarity(image, amount: clarity, iso: iso)
    }
    // Pele/maquiagem depois da nitidez (senão ela devolve as marcas).
    if beauty.isActive {
      let faces = BeautyRenderer.detectFaces(in: image)
      image = BeautyRenderer.apply(image, faces: faces, settings: beauty)
    }
    // Modo retrato: fundo desfocado (só se achar uma pessoa).
    if portrait, !portraitDone, let mask = PortraitRenderer.personMask(in: image) {
      image = PortraitRenderer.apply(image, mask: mask, strength: portraitStrength)
    }
    // Filtro de cor (igual ao preview) por último.
    if let grade = grade, grade.isActive {
      image = GradeRenderer.apply(image, grade: grade)
    }

    // Pixels já em pé: o JPEG nunca leva marca de "girar".
    image = image.settingProperties(Self.upright(image.properties))
    let colorSpace =
      image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let quality = CIImageRepresentationOption(
      rawValue: kCGImageDestinationLossyCompressionQuality as String)
    var options: [CIImageRepresentationOption: Any] = [quality: 0.95]
    if #available(iOS 18.0, *), let gain = hdrGain, gain.extent == image.extent {
      // Foto normal + mapa de ganho (HDR) no mesmo JPEG, como o app Câmera.
      options[.hdrImage] = image.applyingFilter(
        "CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: gain]
      ).cropped(to: image.extent)
    }
    guard
      let jpeg = ciContext.jpegRepresentation(
        of: image, colorSpace: colorSpace, options: options)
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

  /// Metadados da foto com a orientação "em pé" (1), na raiz e no TIFF:
  /// os pixels já foram girados, então o JPEG não pode pedir para girar.
  static func upright(_ properties: [String: Any]) -> [String: Any] {
    var props = properties
    props[kCGImagePropertyOrientation as String] = 1
    let tiffKey = kCGImagePropertyTIFFDictionary as String
    if var tiff = props[tiffKey] as? [String: Any] {
      tiff[kCGImagePropertyTIFFOrientation as String] = 1
      props[tiffKey] = tiff
    }
    return props
  }

  /// Recorta no centro para lado menor ÷ lado maior = [shortOverLong],
  /// mantendo a orientação (em pé continua em pé).
  static func centerCrop(_ image: CIImage, shortOverLong r: Double) -> CIImage {
    let e = image.extent
    let w = e.width, h = e.height
    var rect = e
    if w <= h {
      // Em pé: largura / altura = r.
      if w / h > r { rect.size.width = (h * r).rounded() } else { rect.size.height = (w / r).rounded() }
    } else {
      // Deitada: altura / largura = r.
      if h / w > r { rect.size.height = (w * r).rounded() } else { rect.size.width = (h / r).rounded() }
    }
    rect.origin.x = (e.minX + (w - rect.width) / 2).rounded()
    rect.origin.y = (e.minY + (h - rect.height) / 2).rounded()
    // Volta a origem para (0, 0) para o JPEG e os filtros seguintes.
    return image.cropped(to: rect)
      .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
  }

  /// "Clareza" no estilo das câmeras profissionais: contraste local (máscara
  /// de nitidez com raio grande) + detalhe fino + sombras levantadas.
  /// "Nítido": a foto do iPhone já sai nitidamente processada (Photonic
  /// Engine), então aqui é só um toque — contraste local suave e, com boa
  /// luz, um pouco de definição fina. Com ISO alto (pouca luz) não afia os
  /// detalhes finos nem abre sombras: isso só realçaria o ruído.
  static func applyClarity(_ image: CIImage, amount: Double, iso: Double? = nil) -> CIImage {
    let extent = image.extent
    let scale = max(extent.width, extent.height) / 4000
    let a = max(0, min(1, amount))
    let lowLight = (iso ?? 100) > 400
    var out = image.clampedToExtent()
    out = out.applyingFilter(
      "CIUnsharpMask",
      parameters: [kCIInputRadiusKey: 28 * scale, kCIInputIntensityKey: 0.22 * a])
    if !lowLight {
      out = out.applyingFilter(
        "CIUnsharpMask",
        parameters: [kCIInputRadiusKey: 1.2 * scale, kCIInputIntensityKey: 0.25 * a])
    }
    out = out.applyingFilter(
      "CIHighlightShadowAdjust",
      parameters: [
        "inputShadowAmount": (lowLight ? 0.05 : 0.15) * a, "inputHighlightAmount": 1 - 0.1 * a,
      ])
    out = out.applyingFilter("CIVibrance", parameters: ["inputAmount": 0.1 * a])
    return out.cropped(to: extent)
  }

  /// ISO da foto (EXIF), para saber se foi tirada com pouca luz.
  static func iso(of image: CIImage) -> Double? {
    let exif = image.properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
    if let list = exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber],
      let first = list.first
    {
      return first.doubleValue
    }
    return nil
  }

  /// Quanto o HDR do iPhone clareia cada ponto (≥ 1), como uma imagem cinza
  /// do mesmo tamanho da foto. Nil se a foto não tem HDR.
  static func hdrGain(from data: Data, sdr: CIImage) -> CIImage? {
    guard #available(iOS 18.0, *),
      let hdr = CIImage(data: data, options: [.applyOrientationProperty: true, .expandToHDR: true]),
      hdr.contentHeadroom > 1.05, hdr.extent == sdr.extent,
      let kernel = gainKernel
    else { return nil }
    return kernel.apply(extent: sdr.extent, arguments: [hdr, sdr])
  }

  private static let gainKernel: CIColorKernel? = CIColorKernel(
    source: """
      kernel vec4 editaiHdrGain(__sample h, __sample s) {
        vec3 w = vec3(0.2126, 0.7152, 0.0722);
        float g = clamp((dot(h.rgb, w) + 0.002) / (dot(s.rgb, w) + 0.002), 1.0, 16.0);
        return vec4(g, g, g, 1.0);
      }
      """)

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
    let shown = beautify(buffer) ?? buffer
    bufferLock.lock()
    latestBuffer = shown
    bufferLock.unlock()
    registry.textureFrameAvailable(textureId)

    let now = CFAbsoluteTimeGetCurrent()
    if now - lastStatsTime > 0.33, var stats = Self.lumaStats(buffer) {
      lastStatsTime = now
      stats["macro"] = isMacro() ? 1 : 0
      stats["macroNative"] = isNativeMacro() ? 1 : 0
      onStats?(stats)
    }
    sceneAnalyzer.submit(buffer, isFront: isFront)
  }

  /// Aplica pele/maquiagem e o modo retrato no quadro do preview.
  /// nil = mostra o original.
  private func beautify(_ buffer: CVPixelBuffer) -> CVPixelBuffer? {
    let settings = currentBeauty
    let portraitOn = currentPortrait
    guard settings.isActive || portraitOn else { return nil }

    let input = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: srgb])
    var result = input
    var changed = false
    let now = CFAbsoluteTimeGetCurrent()

    if settings.isActive {
      trackFaces(buffer)
      beautyLock.lock()
      let faces = trackedFaces
      let age = now - facesTime
      beautyLock.unlock()
      if !faces.isEmpty, age < 0.6 {
        result = BeautyRenderer.apply(result, faces: faces, settings: settings)
        changed = true
      }
    }
    if portraitOn {
      trackPerson(buffer)
      beautyLock.lock()
      let mask = latestMask
      let age = now - maskTime
      beautyLock.unlock()
      if let mask = mask, age < 0.6 {
        result = PortraitRenderer.apply(
          result, mask: PortraitRenderer.refine(mask: mask, guide: input),
          strength: currentPortraitStrength)
        changed = true
      }
    }
    guard changed else { return nil }

    let width = CVPixelBufferGetWidth(buffer)
    let height = CVPixelBufferGetHeight(buffer)
    guard let out = makePoolBuffer(width: width, height: height) else { return nil }
    previewContext.render(result, to: out, bounds: input.extent, colorSpace: srgb)
    return out
  }

  /// Recorta a pessoa em paralelo, sem travar o preview.
  private func trackPerson(_ buffer: CVPixelBuffer) {
    beautyLock.lock()
    let busy = maskBusy
    if !busy { maskBusy = true }
    beautyLock.unlock()
    guard !busy else { return }

    maskQueue.async { [weak self] in
      guard let self = self else { return }
      var mask = PortraitRenderer.personMask(in: buffer)
      // Suaviza entre quadros (a borda não fica "tremendo"/formigando).
      self.beautyLock.lock()
      let previous = self.latestMask
      self.beautyLock.unlock()
      if let m = mask, let p = previous, p.extent == m.extent {
        let blended = m.applyingFilter(
          "CIDissolveTransition", parameters: [kCIInputTargetImageKey: p, kCIInputTimeKey: 0.45])
        // Grava num bitmap pequeno para não acumular a cadeia de filtros.
        let s = min(1, 360 / max(m.extent.width, m.extent.height))
        let small = blended.transformed(by: CGAffineTransform(scaleX: s, y: s))
        if let cg = self.maskContext.createCGImage(small, from: small.extent.integral) {
          mask = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: 1 / s, y: 1 / s))
            .cropped(to: m.extent)
        }
      }
      self.beautyLock.lock()
      self.latestMask = mask
      self.maskTime = CFAbsoluteTimeGetCurrent()
      self.maskBusy = false
      self.beautyLock.unlock()
    }
  }

  /// Procura os pontos do rosto em paralelo, sem travar o preview.
  private func trackFaces(_ buffer: CVPixelBuffer) {
    beautyLock.lock()
    let busy = faceBusy
    if !busy { faceBusy = true }
    beautyLock.unlock()
    guard !busy else { return }

    faceQueue.async { [weak self] in
      guard let self = self else { return }
      let found = BeautyRenderer.detectFaces(in: buffer)
        .sorted { $0.box.midX < $1.box.midX }
      self.beautyLock.lock()
      self.trackedFaces = Self.steady(old: self.trackedFaces, new: found)
      self.facesTime = CFAbsoluteTimeGetCurrent()
      self.faceBusy = false
      self.beautyLock.unlock()
    }
  }

  /// Tira o "tremido" dos pontos quando o rosto está quase parado.
  private static func steady(old: [FaceGeometry], new: [FaceGeometry]) -> [FaceGeometry] {
    guard old.count == new.count else { return new }
    return zip(old, new).map { o, n in
      let op = o.allPoints, np = n.allPoints
      guard op.count == np.count else { return n }
      let moved = hypot(o.box.midX - n.box.midX, o.box.midY - n.box.midY)
      guard moved < n.width * 0.04 else { return n }
      let k: CGFloat = 0.55
      let pts = zip(op, np).map {
        CGPoint(x: $0.x + ($1.x - $0.x) * k, y: $0.y + ($1.y - $0.y) * k)
      }
      let box = CGRect(
        x: o.box.minX + (n.box.minX - o.box.minX) * k,
        y: o.box.minY + (n.box.minY - o.box.minY) * k,
        width: o.box.width + (n.box.width - o.box.width) * k,
        height: o.box.height + (n.box.height - o.box.height) * k)
      return n.with(points: pts, box: box)
    }
  }

  private func makePoolBuffer(width: Int, height: Int) -> CVPixelBuffer? {
    let size = CGSize(width: width, height: height)
    if beautyPool == nil || beautyPoolSize != size {
      let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        kCVPixelBufferMetalCompatibilityKey as String: true,
      ]
      var pool: CVPixelBufferPool?
      CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 4] as CFDictionary,
        attrs as CFDictionary, &pool)
      beautyPool = pool
      beautyPoolSize = size
    }
    guard let pool = beautyPool else { return nil }
    var out: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
    return out
  }

  /// Foto macro: o iPhone trocou sozinho para a ultra-angular (macro
  /// automático) mesmo no 1×, ou a lente está no foco mais perto que tem.
  private func isMacro() -> Bool {
    guard !isFront, let device = device else { return false }
    if isNativeMacro() { return true }
    if device.isVirtualDevice, let active = device.activePrimaryConstituent {
      if active.deviceType == .builtInWideAngleCamera { return active.lensPosition <= 0.12 }
      return false
    }
    return device.lensPosition <= 0.12
  }

  /// O celular tem macro de verdade: a ultra-angular foca a ~2 cm e o iPhone
  /// troca para ela sozinho quando chega perto (a "florzinha" do app Câmera).
  private var macroCapable: Bool {
    guard !isFront, let device = device, device.isVirtualDevice else { return false }
    return device.constituentDevices.contains {
      $0.deviceType == .builtInUltraWideCamera && $0.minimumFocusDistance > 0
        && $0.minimumFocusDistance <= 30
    }
  }

  /// Macro do iPhone ligado agora: no zoom 1× quem está filmando é a
  /// ultra-angular (o iPhone trocou de lente porque chegou bem perto).
  private func isNativeMacro() -> Bool {
    guard macroCapable, let device = device, let active = device.activePrimaryConstituent
    else { return false }
    return active.deviceType == .builtInUltraWideCamera && device.videoZoomFactor >= zoomBase * 0.95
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
    var bright = 0.0, top = 0.0, topN = 0.0
    let topLimit = height / 3
    var y = 0
    while y < height {
      let row = ptr + y * rowBytes
      var x = 0
      while x < width {
        let p = row + x * 4  // BGRA
        let luma = 0.114 * Double(p[0]) + 0.587 * Double(p[1]) + 0.299 * Double(p[2])
        total += luma
        totalN += 1
        if luma > 235 { bright += 1 }
        if y < topLimit {
          top += luma
          topN += 1
        }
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
    var out = [
      "mean": total / totalN, "center": center / centerN, "edge": edge / edgeN,
      "highlights": bright / totalN,
    ]
    if topN > 0 { out["top"] = top / topN }
    return out
  }
}
