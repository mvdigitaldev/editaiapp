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

  /// Máscara ampliada seguindo as bordas da imagem (fios de cabelo), em vez
  /// de uma ampliação "borrada" que deixa a borda picotada.
  static func refine(mask: CIImage, guide image: CIImage) -> CIImage {
    guard let f = CIFilter(name: "CIEdgePreserveUpsampleFilter") else { return mask }
    let extent = image.extent
    // Reduz a máscara (ela já veio pequena do Vision) e deixa o filtro
    // ampliar de volta guiado pela foto.
    let s = min(1, 320 / max(extent.width, extent.height))
    let small = mask.transformed(by: CGAffineTransform(scaleX: s, y: s))
      .cropped(to: CGRect(x: 0, y: 0, width: (extent.width * s).rounded(), height: (extent.height * s).rounded()))
    f.setValue(image, forKey: kCIInputImageKey)
    f.setValue(small, forKey: "inputSmallImage")
    f.setValue(3.0, forKey: "inputSpatialSigma")
    f.setValue(0.12, forKey: "inputLumaSigma")
    return f.outputImage?.cropped(to: extent) ?? mask
  }

  /// Foto final: máscara precisa (reduz a imagem para não estourar memória).
  static func personMask(in image: CIImage) -> CIImage? {
    let extent = image.extent
    let scale = min(1, 2048 / max(extent.width, extent.height))
    let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    let handler = VNImageRequestHandler(ciImage: small, options: [:])
    return personMask(handler: handler, extent: extent, quality: .accurate)
  }

  /// Retrato com a profundidade real das câmeras: o desfoque da Apple
  /// (o mesmo do app Fotos), com a abertura da barrinha. nil quando a foto
  /// não trouxe o mapa de profundidade (aí vale o desfoque simulado).
  static func depthBlur(data: Data, strength: Double, context: CIContext, expected: CGRect)
    -> CIImage?
  {
    guard let filter = context.depthBlurEffectFilter(forImageData: data, options: nil),
      let raw = CIImage(data: data)
    else { return nil }
    filter.setValue(aperture(strength), forKey: "inputAperture")
    guard let out = filter.outputImage else { return nil }
    // O filtro devolve a foto como saiu do sensor (deitada/espelhada):
    // aplica a orientação, igual à foto normal.
    let orientation = (raw.properties[kCGImagePropertyOrientation as String] as? NSNumber)?
      .int32Value ?? 1
    let upright = out.oriented(forExifOrientation: orientation)
    let moved = upright.transformed(
      by: CGAffineTransform(
        translationX: expected.minX - upright.extent.minX,
        y: expected.minY - upright.extent.minY))
    let cropped = moved.cropped(to: expected)
    // Só usa se saiu do mesmo tamanho da foto.
    guard cropped.extent.integral == expected.integral else { return nil }
    return cropped
  }

  /// Abertura (f/) da barrinha: 0 = f/13 (padrão, bem suave), 1 = f/1.4.
  static func aperture(_ strength: Double) -> Double {
    let s = max(0, min(1, strength))
    return exp(log(13.0) + (log(1.4) - log(13.0)) * s)
  }

  /// Fundo desfocado com transição suave na borda da pessoa (desfoque
  /// simulado, para quando não há profundidade real).
  /// [strength] 0–1, como a abertura do iPhone: 0 = f/13 (padrão, bem
  /// suave), 1 = f/1.4 (fundo bem desfocado).
  ///
  /// O fundo é desfocado sem a pessoa ("convolução normalizada"): assim a
  /// cor da pessoa não vaza para o fundo e não aparece o halo em volta.
  static func apply(_ image: CIImage, mask: CIImage, strength: Double = 0.5) -> CIImage {
    let extent = image.extent
    let longSide = max(extent.width, extent.height)
    let amount = blurFactor(strength)
    guard amount > 0.0005 else { return image }
    // Desfoca numa cópia pequena (rápido) e amplia de volta.
    let s: CGFloat = 0.25
    let sigma = Double(longSide * amount * s)
    let down = CGAffineTransform(scaleX: s, y: s)
    let up = CGAffineTransform(scaleX: 1 / s, y: 1 / s)
    // Fundo (1 − pessoa), com a borda da pessoa um pouco para dentro do fundo.
    let background = mask.clampedToExtent()
      .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: Double(longSide * 0.004)])
      .applyingFilter("CIColorInvert")
    let weighted = image.clampedToExtent().applyingFilter(
      "CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: background])
    let blurredColor = weighted.transformed(by: down).applyingGaussianBlur(sigma: sigma)
      .transformed(by: up)
    let blurredWeight = background.transformed(by: down).applyingGaussianBlur(sigma: sigma)
      .transformed(by: up)
    var blurred: CIImage
    if let kernel = normalizeKernel {
      blurred = kernel.apply(
        extent: extent, arguments: [blurredColor.cropped(to: extent), blurredWeight.cropped(to: extent)])
        ?? image
    } else {
      blurred = image.clampedToExtent().transformed(by: down).applyingGaussianBlur(sigma: sigma)
        .transformed(by: up).cropped(to: extent)
    }
    blurred = blurred.cropped(to: extent)
    let soft = mask.clampedToExtent()
      .applyingGaussianBlur(sigma: Double(longSide * 0.0022))
      .cropped(to: extent)
    return image.applyingFilter(
      "CIBlendWithMask",
      parameters: [kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: soft]
    ).cropped(to: extent)
  }

  /// cor ÷ peso = média só do fundo (o peso nunca é menor que a cor).
  private static let normalizeKernel: CIColorKernel? = CIColorKernel(
    source: """
      kernel vec4 editaiNormalize(__sample c, __sample w) {
        return vec4(clamp(c.rgb / max(w.r, 0.001), 0.0, 1.0), 1.0);
      }
      """)

  /// Desfoque (fração do lado maior). Em f/13 é bem suave, como o iPhone.
  static func blurFactor(_ strength: Double) -> CGFloat {
    let s = max(0, min(1, strength))
    return CGFloat(0.0015 + 0.0098 * pow(s, 1.3))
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
