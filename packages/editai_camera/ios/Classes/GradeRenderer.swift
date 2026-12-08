import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Filtro de cor da câmera aplicado na foto: a mesma matriz 4x5 do preview
/// (Flutter `ColorFilter.matrix`, deslocamentos em 0–255) e a mesma vinheta.
struct PhotoGrade {
  var matrix: [Double]  // 20 valores, linha a linha (R, G, B, A)
  var vignette: Double  // 0–1
  /// Acabamento de filme (0–1): curva que segura os brancos, pretos
  /// lavados e grão. Só na foto (o preview não tem).
  var film: Double = 0

  var isActive: Bool { matrix.count == 20 || vignette > 0 || film > 0 }

  static let identity: [Double] = [
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ]
}

enum GradeRenderer {
  static func apply(_ input: CIImage, grade: PhotoGrade) -> CIImage {
    let extent = input.extent
    // O Flutter aplica a matriz nos valores sRGB (com gama); o Core Image
    // trabalha em linear. Converte, aplica e volta.
    var image = input.applyingFilter("CILinearToSRGBToneCurve")

    if grade.matrix.count == 20 {
      let m = grade.matrix
      func row(_ r: Int) -> CIVector {
        CIVector(x: m[r * 5], y: m[r * 5 + 1], z: m[r * 5 + 2], w: m[r * 5 + 3])
      }
      let bias = CIVector(x: m[4] / 255, y: m[9] / 255, z: m[14] / 255, w: m[19] / 255)
      image = image.applyingFilter(
        "CIColorMatrix",
        parameters: [
          "inputRVector": row(0), "inputGVector": row(1), "inputBVector": row(2),
          "inputAVector": row(3), "inputBiasVector": bias,
        ]
      ).applyingFilter("CIColorClamp")
    }

    if grade.film > 0 {
      image = filmLook(image, extent: extent, amount: min(grade.film, 1))
    }

    if grade.vignette > 0 {
      image = vignette(image, extent: extent, strength: grade.vignette)
    }

    return image.applyingFilter("CISRGBToneCurveToLinear").cropped(to: extent)
  }

  /// Curva de filme (em sRGB): o branco para em ~94% e as luzes altas
  /// descem suave — o rosto clareado pelo flash fica com cor em vez de
  /// estourar; o preto sobe para ~4% (filme). Depois um grão fino de
  /// luminância e uma leve suavização (lente de plástico).
  private static func filmLook(_ image: CIImage, extent: CGRect, amount a: Double) -> CIImage {
    // Tabela de 256 pontos (linear entre os pontos da curva). Espaço
    // "linear" = os valores entram como estão (já estão em sRGB aqui).
    let xs: [Double] = [0, 0.25, 0.5, 0.78, 1]
    let ys: [Double] = [0.04, 0.25, 0.5, 0.74, 0.93]
    var table = [Float]()
    table.reserveCapacity(256 * 3)
    for i in 0..<256 {
      let x = Double(i) / 255
      var j = 0
      while j < 3 && x > xs[j + 1] { j += 1 }
      let t = (x - xs[j]) / (xs[j + 1] - xs[j])
      let y = ys[j] + (ys[j + 1] - ys[j]) * t
      let v = Float(x + (y - x) * a)
      table.append(v); table.append(v); table.append(v)
    }
    var out = image.applyingFilter(
      "CIColorCurves",
      parameters: [
        "inputCurvesData": table.withUnsafeBufferPointer { Data(buffer: $0) },
        "inputCurvesDomain": CIVector(x: 0, y: 1),
        "inputColorSpace": CGColorSpace(name: CGColorSpace.linearSRGB)!,
      ])
    let scale = max(extent.width, extent.height) / 4000
    out = out.clampedToExtent()
      .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.7 * scale * a])
      .cropped(to: extent)
    // Grão: textura cinza em volta de 0,5 em "luz suave" (0,5 não muda nada).
    let grainScale = max(1, scale * 1.5)
    let tile = CIFilter.affineTile()
    tile.inputImage = grainTile
    tile.transform = CGAffineTransform(scaleX: grainScale, y: grainScale)
    let grain = tile.outputImage!
      .applyingFilter(
        "CIColorMatrix",
        parameters: [
          // Mistura com o cinza neutro conforme a intensidade.
          "inputRVector": CIVector(x: CGFloat(a), y: 0, z: 0, w: 0),
          "inputGVector": CIVector(x: 0, y: CGFloat(a), z: 0, w: 0),
          "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(a), w: 0),
          "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
          "inputBiasVector": CIVector(
            x: 0.5 * (1 - CGFloat(a)), y: 0.5 * (1 - CGFloat(a)), z: 0.5 * (1 - CGFloat(a)), w: 0),
        ]
      ).cropped(to: extent)
    return grain.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: out])
      .applyingFilter("CIColorClamp")
      .cropped(to: extent)
  }

  /// 256×256 de ruído cinza fixo (0,5 ± ~0,06), sem gestão de cor: os
  /// valores entram como estão.
  private static let grainTile: CIImage = {
    let n = 256
    var bytes = [UInt8](repeating: 255, count: n * n * 4)
    var seed: UInt32 = 0x2545_F491
    for i in 0..<(n * n) {
      // Soma de 3 sorteios ≈ curva normal (grão mais natural).
      var sum = 0
      for _ in 0..<3 {
        seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
        sum += Int(seed & 0xFF)
      }
      let v = UInt8(clamping: 128 + (sum / 3 - 128) * 2 / 5)
      bytes[i * 4] = v; bytes[i * 4 + 1] = v; bytes[i * 4 + 2] = v
    }
    return CIImage(
      bitmapData: Data(bytes), bytesPerRow: n * 4, size: CGSize(width: n, height: n),
      format: .RGBA8, colorSpace: nil)
  }()

  /// Igual ao `RadialGradient` do preview: transparente até
  /// (0,5 − 0,2·a)·R e preto com opacidade 0,75·a na borda R, com
  /// R = 0,95 × lado menor.
  private static func vignette(_ image: CIImage, extent: CGRect, strength: Double) -> CIImage {
    let a = min(max(strength, 0), 1)
    let radius = 0.95 * min(extent.width, extent.height)
    let center = CIVector(x: extent.midX, y: extent.midY)
    // Máscara 0 (centro) → 1 (borda), crescendo em linha reta como no Flutter.
    let mask = CIFilter(
      name: "CIRadialGradient",
      parameters: [
        "inputCenter": center,
        "inputRadius0": radius * (0.5 - a * 0.2),
        "inputRadius1": radius,
        "inputColor0": CIColor(red: 0, green: 0, blue: 0),
        "inputColor1": CIColor(red: 1, green: 1, blue: 1),
      ])!.outputImage!.cropped(to: extent)
    // Multiplicador = 1 − 0,75·a·máscara (cinza), em cada canal.
    let k = CGFloat(0.75 * a)
    let multiplier = mask.applyingFilter(
      "CIColorMatrix",
      parameters: [
        "inputRVector": CIVector(x: -k, y: 0, z: 0, w: 0),
        "inputGVector": CIVector(x: 0, y: -k, z: 0, w: 0),
        "inputBVector": CIVector(x: 0, y: 0, z: -k, w: 0),
        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        "inputBiasVector": CIVector(x: 1, y: 1, z: 1, w: 1),
      ])
    return image.applyingFilter(
      "CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: multiplier])
  }
}
