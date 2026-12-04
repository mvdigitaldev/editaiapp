import CoreVideo
import Foundation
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

  func submit(_ buffer: CVPixelBuffer, isFront: Bool) {
    let now = CFAbsoluteTimeGetCurrent()
    guard !busy, now - lastRun >= interval else { return }
    busy = true
    lastRun = now
    queue.async { [weak self] in
      guard let self = self else { return }
      defer { self.busy = false }
      if let result = Self.analyze(buffer, isFront: isFront) {
        self.onScene?(result)
      }
    }
  }

  private static func analyze(_ buffer: CVPixelBuffer, isFront: Bool) -> [String: Any]? {
    let classify = VNClassifyImageRequest()
    let faces = VNDetectFaceLandmarksRequest()
    var requests: [VNRequest] = [classify, faces]
    let horizon = VNDetectHorizonRequest()
    if !isFront { requests.append(horizon) }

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
      .prefix(8)
      .map { ["id": $0.identifier, "confidence": Double($0.confidence)] }
    payload["labels"] = Array(labels)

    let faceResults = faces.results ?? []
    payload["faces"] = faceResults.count
    if let largest = faceResults.max(by: { area($0.boundingBox) < area($1.boundingBox) }) {
      payload["faceArea"] = Double(area(largest.boundingBox))
    }
    // Olhos fechados: todos os rostos grandes com os dois olhos "achatados".
    let bigFaces = faceResults.filter { area($0.boundingBox) > 0.01 }
    if !bigFaces.isEmpty {
      payload["eyesClosed"] = bigFaces.contains { face in
        guard let l = face.landmarks?.leftEye, let r = face.landmarks?.rightEye else {
          return false
        }
        return eyeOpenness(l) < 0.12 && eyeOpenness(r) < 0.12
      }
    }

    if let h = horizon.results?.first {
      payload["horizon"] = Double(h.angle) * 180 / Double.pi
    }
    return payload
  }

  private static func area(_ r: CGRect) -> CGFloat { r.width * r.height }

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
