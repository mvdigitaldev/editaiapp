import CoreImage
import CoreVideo
import Foundation
import Vision

/// Modo retrato: acha a pessoa (Vision, no aparelho) e desfoca o fundo.
/// Funciona em qualquer câmera (frontal e traseira), sem precisar de sensor
/// de profundidade.
enum PortraitRenderer {
  /// Máscara da pessoa (branco = pessoa) no tamanho de [extent].
  /// nil quando não há pessoa suficiente na imagem.
  static func personMask(
    handler: VNImageRequestHandler, extent: CGRect,
    quality: VNGeneratePersonSegmentationRequest.QualityLevel
  ) -> CIImage? {
    let request = VNGeneratePersonSegmentationRequest()
    request.qualityLevel = quality
    request.outputPixelFormat = kCVPixelFormatType_OneComponent8
    do {
      try handler.perform([request])
    } catch {
      return nil
    }
    guard let buffer = request.results?.first?.pixelBuffer,
      coverage(buffer) > 0.03
    else { return nil }
    let mask = CIImage(cvPixelBuffer: buffer)
    let sx = extent.width / mask.extent.width
    let sy = extent.height / mask.extent.height
    return mask
      .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
      .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
  }

  static func personMask(in buffer: CVPixelBuffer) -> CIImage? {
    let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
    let extent = CGRect(
      x: 0, y: 0, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
    return personMask(handler: handler, extent: extent, quality: .balanced)
  }

  /// Foto final: máscara precisa (reduz a imagem para não estourar memória).
  static func personMask(in image: CIImage) -> CIImage? {
    let extent = image.extent
    let scale = min(1, 2048 / max(extent.width, extent.height))
    let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    let handler = VNImageRequestHandler(ciImage: small, options: [:])
    return personMask(handler: handler, extent: extent, quality: .accurate)
  }

  /// Fundo desfocado com transição suave na borda da pessoa.
  /// [strength] 0–1, como a abertura do iPhone: 0 = f/16 (quase nada),
  /// 0,5 = f/4.5 (padrão), 1 = f/1.4 (fundo bem desfocado).
  static func apply(_ image: CIImage, mask: CIImage, strength: Double = 0.5) -> CIImage {
    let extent = image.extent
    let longSide = max(extent.width, extent.height)
    let amount = blurFactor(strength)
    // Desfoca numa cópia pequena (rápido) e amplia de volta.
    let s: CGFloat = 0.25
    let blurred = image.clampedToExtent()
      .transformed(by: CGAffineTransform(scaleX: s, y: s))
      .applyingGaussianBlur(sigma: Double(longSide * amount * s))
      .transformed(by: CGAffineTransform(scaleX: 1 / s, y: 1 / s))
      .cropped(to: extent)
    let soft = mask.clampedToExtent()
      .applyingGaussianBlur(sigma: Double(longSide * 0.003))
      .cropped(to: extent)
    return image.applyingFilter(
      "CIBlendWithMask",
      parameters: [kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: soft]
    ).cropped(to: extent)
  }

  /// Desfoque (fração do lado maior). Em 0,5 é o mesmo de antes (0,014).
  static func blurFactor(_ strength: Double) -> CGFloat {
    CGFloat(0.0035 + 0.021 * max(0, min(1, strength)))
  }

  /// Fração da imagem ocupada pela pessoa (0–1), por amostragem.
  private static func coverage(_ buffer: CVPixelBuffer) -> Double {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return 0 }
    let w = CVPixelBufferGetWidth(buffer)
    let h = CVPixelBufferGetHeight(buffer)
    let row = CVPixelBufferGetBytesPerRow(buffer)
    let ptr = base.assumingMemoryBound(to: UInt8.self)
    let step = max(1, min(w, h) / 48)
    var on = 0, total = 0
    var y = 0
    while y < h {
      var x = 0
      while x < w {
        if ptr[y * row + x] > 127 { on += 1 }
        total += 1
        x += step
      }
      y += step
    }
    return total == 0 ? 0 : Double(on) / Double(total)
  }
}
