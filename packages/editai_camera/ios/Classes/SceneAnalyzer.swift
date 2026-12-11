import CoreVideo
import Foundation
import MediaPipeTasksVision
import Vision

/// Entende a cena com o Vision da Apple, direto no aparelho (sem internet):
/// o que está sendo fotografado, rostos, olhos fechados e horizonte.
final class SceneAnalyzer {
  private let queue = DispatchQueue(label: "editai.camera.vision", qos: .utility)
  private var busy = false
  private var lastRun: CFAbsoluteTime = 0
  private let interval: CFAbsoluteTime = 0.8

  /// Chamado no máximo ~1x por segundo com o resultado.
  var onScene: (([String: Any]) -> Void)?

  /// MediaPipe Face Landmarker: dá a "piscada" de cada olho (0–1).
  /// O Vision da Apple desenha o olho aberto mesmo com ele fechado.
  private var blinkDetector: FaceLandmarker?

  func configureBlink(modelPath: String?) {
    guard let path = modelPath, FileManager.default.fileExists(atPath: path) else { return }
    queue.async { [weak self] in
      var options = FaceLandmarkerOptions()
      options.baseOptions.modelAssetPath = path
      options.runningMode = .image
      options.numFaces = 4
      options.outputFaceBlendshapes = true
      options.minFaceDetectionConfidence = 0.5
      options.minFacePresenceConfidence = 0.5
      self?.blinkDetector = try? FaceLandmarker(options: options)
    }
  }

  func submit(_ buffer: CVPixelBuffer, isFront: Bool) {
    let now = CFAbsoluteTimeGetCurrent()
    guard !busy, now - lastRun >= interval else { return }
    busy = true
    lastRun = now
    queue.async { [weak self] in
      guard let self = self else { return }
      defer { self.busy = false }
      if var result = Self.analyze(buffer, isFront: isFront) {
        if let blink = self.blink(buffer) {
          // Fechado = os dois olhos com piscada alta, em algum rosto.
          result["eyeClosure"] = blink
          result["eyesClosed"] = blink >= 0.55
        }
        self.onScene?(result)
      }
    }
  }

  private static func analyze(_ buffer: CVPixelBuffer, isFront: Bool) -> [String: Any]? {
    let classify = VNClassifyImageRequest()
    let faces = VNDetectFaceLandmarksRequest()
    var requests: [VNRequest] = [classify, faces]
    let horizon = VNDetectHorizonRequest()
    let body = VNDetectHumanBodyPoseRequest()
    if !isFront { requests.append(contentsOf: [horizon, body]) }

    // O buffer já chega em pé (retrato).
    let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
    do {
      try handler.perform(requests)
    } catch {
      return nil
    }

    var payload: [String: Any] = ["type": "scene"]

    let labels = (classify.results ?? [])
      .filter { $0.confidence >= 0.25 }
      .prefix(12)
      .map { ["id": $0.identifier, "confidence": Double($0.confidence)] }
    payload["labels"] = Array(labels)

    let faceResults = faces.results ?? []
    payload["faces"] = faceResults.count
    if let largest = faceResults.max(by: { area($0.boundingBox) < area($1.boundingBox) }) {
      payload["faceArea"] = Double(area(largest.boundingBox))
      // Brilho do rosto: com a luz atrás ele fica bem mais escuro que a cena.
      if let luma = Self.meanLuma(buffer, in: largest.boundingBox) {
        payload["faceLuma"] = luma
      }
    }
    // Olhos fechados: todos os rostos grandes com os dois olhos "achatados".
    let bigFaces = faceResults.filter { area($0.boundingBox) > 0.01 }
    if !bigFaces.isEmpty {
      payload["eyesClosed"] = bigFaces.contains { face in
        guard let l = face.landmarks?.leftEye, let r = face.landmarks?.rightEye else {
          return false
        }
        return eyeOpenness(l) < 0.16 && eyeOpenness(r) < 0.16
      }
    }

    if !isFront, let bodies = body.results, !bodies.isEmpty {
      payload["bodies"] = bodies.count
      payload["feetCut"] = bodies.contains { feetCut($0) }
    }

    if let h = horizon.results?.first {
      payload["horizon"] = Double(h.angle) * 180 / Double.pi
    }
    return payload
  }

  /// Maior "fechamento" (o menor dos dois olhos) entre os rostos, 0–1.
  private func blink(_ buffer: CVPixelBuffer) -> Double? {
    guard let detector = blinkDetector,
      let image = try? MPImage(pixelBuffer: buffer),
      let result = try? detector.detect(image: image)
    else { return nil }
    var worst: Double?
    for face in result.faceBlendshapes {
      var left = 0.0, right = 0.0
      for c in face.categories {
        if c.categoryName == "eyeBlinkLeft" { left = Double(c.score) }
        if c.categoryName == "eyeBlinkRight" { right = Double(c.score) }
      }
      let closure = min(left, right)
      worst = max(worst ?? 0, closure)
    }
    return worst
  }

  private static func area(_ r: CGRect) -> CGFloat { r.width * r.height }

  /// Brilho médio (0–255) numa região normalizada do Vision (origem
  /// embaixo à esquerda) de um buffer BGRA em pé.
  private static func meanLuma(_ buffer: CVPixelBuffer, in box: CGRect) -> Double? {
    guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return nil }
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
    let row = CVPixelBufferGetBytesPerRow(buffer)
    // Só o miolo do rosto (sem cabelo e fundo nas bordas da caixa).
    let inner = box.insetBy(dx: box.width * 0.2, dy: box.height * 0.2)
    let x0 = max(0, Int(inner.minX * CGFloat(w))), x1 = min(w - 1, Int(inner.maxX * CGFloat(w)))
    let y0 = max(0, Int((1 - inner.maxY) * CGFloat(h))), y1 = min(h - 1, Int((1 - inner.minY) * CGFloat(h)))
    guard x1 > x0, y1 > y0 else { return nil }
    let ptr = base.assumingMemoryBound(to: UInt8.self)
    let step = max(1, (x1 - x0) / 16)
    var sum = 0.0, n = 0.0
    var y = y0
    while y <= y1 {
      var x = x0
      while x <= x1 {
        let p = ptr + y * row + x * 4
        sum += 0.114 * Double(p[0]) + 0.587 * Double(p[1]) + 0.299 * Double(p[2])
        n += 1
        x += step
      }
      y += step
    }
    return n > 0 ? sum / n : nil
  }

  /// Pessoa de corpo inteiro com os pés fora da foto: os joelhos aparecem,
  /// mas os tornozelos não (ou estão colados na borda de baixo).
  /// Coordenadas do Vision: (0,0) embaixo à esquerda.
  private static func feetCut(_ obs: VNHumanBodyPoseObservation) -> Bool {
    guard let pts = try? obs.recognizedPoints(.all) else { return false }
    func seen(_ name: VNHumanBodyPoseObservation.JointName) -> VNRecognizedPoint? {
      guard let p = pts[name], p.confidence >= 0.3 else { return nil }
      return p
    }
    let knees = [seen(.leftKnee), seen(.rightKnee)].compactMap { $0 }
    let hips = [seen(.leftHip), seen(.rightHip)].compactMap { $0 }
    // Só conta quem está grande o bastante e mostrando as pernas.
    guard !knees.isEmpty, !hips.isEmpty else { return false }
    let hipY = hips.map { $0.location.y }.max() ?? 0
    let kneeY = knees.map { $0.location.y }.min() ?? 0
    guard hipY - kneeY > 0.08 else { return false }
    let ankles = [seen(.leftAnkle), seen(.rightAnkle)].compactMap { $0 }
    if ankles.isEmpty {
      // Joelho perto da borda de baixo: a canela (e o pé) ficou de fora.
      return kneeY < 0.25
    }
    return (ankles.map { $0.location.y }.min() ?? 1) < 0.02
  }

  /// Altura/largura do contorno do olho (aberto ~0.3, fechado < 0.1).
  private static func eyeOpenness(_ eye: VNFaceLandmarkRegion2D) -> CGFloat {
    let pts = eye.normalizedPoints
    guard pts.count >= 4 else { return 1 }
    let xs = pts.map { $0.x }, ys = pts.map { $0.y }
    let w = (xs.max() ?? 0) - (xs.min() ?? 0)
    let h = (ys.max() ?? 0) - (ys.min() ?? 0)
    return w > 0 ? h / w : 1
  }

  /// Nota estética da foto (iOS 18+): -1 (ruim) a 1 (ótima).
  static func aestheticsScore(of image: CIImage) -> [String: Any]? {
    guard #available(iOS 18.0, *) else { return nil }
    let request = VNCalculateImageAestheticsScoresRequest()
    // Reduz para analisar rápido.
    let scale = 1024 / max(image.extent.width, image.extent.height)
    let small = scale < 1 ? image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) : image
    let handler = VNImageRequestHandler(ciImage: small, options: [:])
    do {
      try handler.perform([request])
    } catch {
      return nil
    }
    guard let obs = request.results?.first else { return nil }
    return ["score": Double(obs.overallScore), "isUtility": obs.isUtility]
  }
}
