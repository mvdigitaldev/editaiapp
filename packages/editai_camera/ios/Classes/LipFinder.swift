import CoreImage
import CoreVideo
import Foundation
import MediaPipeTasksVision
import UIKit

/// Contorno exato dos lábios com o MediaPipe Face Landmarker (478 pontos).
/// O contorno da boca do Vision fica por dentro do lábio (o batom "afina" a
/// boca) e não acompanha o sorriso (o batom pega nos dentes). O contorno de
/// dentro do MediaPipe segue a borda interna do lábio: os dentes ficam de fora.
final class LipFinder {
  static let shared = LipFinder()

  /// Contorno de fora (começa no canto da boca e dá a volta).
  static let outer = [
    61, 185, 40, 39, 37, 0, 267, 269, 270, 409, 291,
    375, 321, 405, 314, 17, 84, 181, 91, 146,
  ]
  /// Contorno de dentro (abertura da boca).
  static let inner = [
    78, 191, 80, 81, 82, 13, 312, 311, 310, 415, 308,
    324, 318, 402, 317, 14, 87, 178, 88, 95,
  ]

  struct Lips {
    var outer: [CGPoint]
    var inner: [CGPoint]
    var center: CGPoint
  }

  private let lock = NSLock()
  private var landmarker: FaceLandmarker?
  private var loadedPath: String?
  private lazy var context = CIContext(options: [.cacheIntermediates: false])

  func configure(modelPath: String?) {
    guard let path = modelPath, path != loadedPath,
      FileManager.default.fileExists(atPath: path)
    else { return }
    var options = FaceLandmarkerOptions()
    options.baseOptions.modelAssetPath = path
    options.runningMode = .image
    options.numFaces = 4
    options.minFaceDetectionConfidence = 0.5
    options.minFacePresenceConfidence = 0.5
    let created = try? FaceLandmarker(options: options)
    lock.lock()
    landmarker = created
    loadedPath = created == nil ? nil : path
    lock.unlock()
  }

  var isReady: Bool {
    lock.lock()
    defer { lock.unlock() }
    return landmarker != nil
  }

  /// Lábios num quadro do preview (BGRA, em pé). Pontos em pixels do Core
  /// Image (origem embaixo à esquerda).
  func find(in buffer: CVPixelBuffer) -> [Lips] {
    guard let image = try? MPImage(pixelBuffer: buffer) else { return [] }
    let size = CGSize(
      width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
    return detect(image, size: size, origin: .zero)
  }

  /// Lábios na foto (reduzida para ser rápido).
  func find(in image: CIImage, maxSide: CGFloat = 1280) -> [Lips] {
    guard isReady else { return [] }
    let extent = image.extent
    let scale = min(1, maxSide / max(extent.width, extent.height))
    let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    guard let cg = context.createCGImage(small, from: small.extent),
      let mp = try? MPImage(uiImage: UIImage(cgImage: cg))
    else { return [] }
    return detect(mp, size: extent.size, origin: extent.origin)
  }

  private func detect(_ image: MPImage, size: CGSize, origin: CGPoint) -> [Lips] {
    lock.lock()
    defer { lock.unlock() }
    guard let detector = landmarker, let result = try? detector.detect(image: image) else {
      return []
    }
    return result.faceLandmarks.compactMap { lm in
      guard lm.count >= 400 else { return nil }
      func pts(_ idx: [Int]) -> [CGPoint] {
        idx.map {
          CGPoint(
            x: origin.x + CGFloat(lm[$0].x) * size.width,
            y: origin.y + (1 - CGFloat(lm[$0].y)) * size.height)
        }
      }
      let o = pts(Self.outer)
      return Lips(outer: o, inner: pts(Self.inner), center: FaceGeometry.center(o))
    }
  }
}
