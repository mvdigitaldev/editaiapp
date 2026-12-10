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
  /// "Filtro Editaí" (44 valores na ordem de `gradeUniformOrder` do Dart).
  var editai: [Double] = []

  var isActive: Bool { matrix.count == 20 || vignette > 0 || film > 0 || editai.count == 44 }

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

    if grade.editai.count == 44 {
      image = editaiGrade(image, extent: extent, values: grade.editai)
    }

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

  // MARK: - Filtro Editaí

  /// Mesma conta de `editai_grade.frag` (prévia) e `Grade.kt` (Android).
  static func editaiGrade(_ image: CIImage, extent: CGRect, values v: [Double]) -> CIImage {
    let shortSide = min(extent.width, extent.height)
    var out = image
    let sharpness = v[17], clarity = v[18]
    // Nitidez e clareza antes da cor (a prévia faz igual, com amostras).
    if sharpness > 0 {
      out = out.clampedToExtent().applyingFilter(
        "CIUnsharpMask",
        parameters: [
          kCIInputRadiusKey: max(1.0, Double(shortSide) / 1100),
          kCIInputIntensityKey: sharpness * 1.0,
        ]
      ).cropped(to: extent)
    }
    if clarity > 0 {
      out = out.clampedToExtent().applyingFilter(
        "CIUnsharpMask",
        parameters: [
          kCIInputRadiusKey: Double(shortSide) * 0.006, kCIInputIntensityKey: clarity * 0.6,
        ]
      ).cropped(to: extent)
    }
    guard let kernel = editaiKernel else { return out }
    func vec(_ i: Int) -> CIVector {
      CIVector(x: CGFloat(v[i]), y: CGFloat(v[i + 1]), z: CGFloat(v[i + 2]), w: CGFloat(v[i + 3]))
    }
    let args: [Any] = [
      out, vec(0), vec(4), vec(8), vec(12), vec(16),
      vec(20), vec(24), vec(28), vec(32), vec(36), vec(40),
      CIVector(x: extent.minX, y: extent.minY, z: extent.width, w: extent.height),
    ]
    return kernel.apply(extent: extent, arguments: args) ?? out
  }

  private static let editaiKernel: CIColorKernel? = CIColorKernel(source: editaiKernelSource)

  private static let editaiKernelSource = """
    float eg_sstep(float x) { return x * x * (3.0 - 2.0 * x); }

    vec3 eg_hueRgb(float h) {
      vec3 k = vec3(0.0, 2.0 / 3.0, 1.0 / 3.0);
      return clamp(abs(fract(vec3(h) + k) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
    }

    vec3 eg_tone(vec3 x, vec4 a, vec4 b, vec4 c) {
      x = clamp(x, 0.0, 1.0);
      vec3 sw = 6.75 * x * (1.0 - x) * (1.0 - x);
      vec3 hw = 6.75 * x * x * (1.0 - x);
      vec3 y = x + 0.25 * a.w * sw + 0.25 * a.z * hw
             + 0.2 * b.x * x * x * x + 0.2 * b.y * (1.0 - x) * (1.0 - x) * (1.0 - x);
      y = clamp(y, 0.0, 1.0);
      if (a.y >= 0.0) {
        y = y + (y * y * (3.0 - 2.0 * y) - y) * a.y;
      } else {
        y = y + (0.5 + (y - 0.5) * 0.5 - y) * (-a.y);
      }
      return 0.12 * c.z + y * (1.0 - 0.17 * c.z);
    }

    vec3 eg_rgb2hsv(vec3 c) {
      float mx = max(c.r, max(c.g, c.b));
      float mn = min(c.r, min(c.g, c.b));
      float d = mx - mn;
      float h = 0.0;
      if (d > 0.000001) {
        if (mx == c.r) {
          h = mod((c.g - c.b) / d, 6.0);
        } else if (mx == c.g) {
          h = (c.b - c.r) / d + 2.0;
        } else {
          h = (c.r - c.g) / d + 4.0;
        }
        h = h / 6.0;
      }
      float s = mx > 0.000001 ? d / mx : 0.0;
      return vec3(h, s, mx);
    }

    vec4 eg_wA(float h) {
      vec4 w = vec4(0.0);
      float t = h / (30.0 / 360.0);
      if (t <= 1.0) { w.x += 1.0 - t; w.y += t; }
      t = (h - 30.0 / 360.0) / (30.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.y += 1.0 - t; w.z += t; }
      t = (h - 60.0 / 360.0) / (60.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.z += 1.0 - t; w.w += t; }
      t = (h - 120.0 / 360.0) / (60.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.w += 1.0 - t; }
      t = (h - 315.0 / 360.0) / (45.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.x += t; }
      return w;
    }

    vec4 eg_wB(float h) {
      vec4 w = vec4(0.0);
      float t = (h - 120.0 / 360.0) / (60.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.x += t; }
      t = (h - 180.0 / 360.0) / (45.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.x += 1.0 - t; w.y += t; }
      t = (h - 225.0 / 360.0) / (45.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.y += 1.0 - t; w.z += t; }
      t = (h - 270.0 / 360.0) / (45.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.z += 1.0 - t; w.w += t; }
      t = (h - 315.0 / 360.0) / (45.0 / 360.0);
      if (t >= 0.0 && t <= 1.0) { w.w += 1.0 - t; }
      return w;
    }

    kernel vec4 editaiGrade(__sample src, vec4 a, vec4 b, vec4 c, vec4 d, vec4 e,
                            vec4 hueA, vec4 hueB, vec4 satA, vec4 satB,
                            vec4 lumA, vec4 lumB, vec4 ext) {
      vec3 W = vec3(0.2126, 0.7152, 0.0722);
      vec3 col = src.rgb;
      col = col * exp2(a.x);
      col = col * vec3(1.0 + 0.18 * b.z + 0.06 * b.w, 1.0 - 0.12 * b.w,
                       1.0 - 0.18 * b.z + 0.06 * b.w);
      col = eg_tone(col, a, b, c);

      float gray = dot(col, W);
      float s = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
      float k = (1.0 + c.x) * (1.0 + c.y * (1.0 - s));
      col = gray + (col - gray) * k;

      vec3 hsv = eg_rgb2hsv(clamp(col, 0.0, 1.0));
      vec4 wa = eg_wA(hsv.x);
      vec4 wb = eg_wB(hsv.x);
      float dh = dot(wa, hueA) + dot(wb, hueB);
      float ds = dot(wa, satA) + dot(wb, satB);
      float dl = dot(wa, lumA) + dot(wb, lumB);
      float hh = fract(hsv.x + dh * (30.0 / 360.0));
      float ss = clamp(hsv.y * (1.0 + ds), 0.0, 1.0);
      float vv = clamp(hsv.z * (1.0 + 0.5 * dl * hsv.y), 0.0, 1.0);
      col = vv * (1.0 - ss + ss * eg_hueRgb(hh));

      float L = clamp(dot(col, W), 0.0, 1.0);
      vec3 sh = eg_hueRgb(d.x);
      sh = sh - dot(sh, W);
      vec3 hl = eg_hueRgb(d.z);
      hl = hl - dot(hl, W);
      col = col + sh * (0.25 * d.y * (1.0 - L) * (1.0 - L)) + hl * (0.25 * d.w * L * L);

      vec2 p = destCoord();
      vec2 uv = vec2((p.x - ext.x) / ext.z, 1.0 - (p.y - ext.y) / ext.w);
      float dist = length(uv - 0.5) * 1.41421356;
      float vg = clamp((dist - 0.3) / 0.7, 0.0, 1.0);
      col = col * (1.0 - c.w * 0.55 * eg_sstep(vg));

      if (e.x > 0.0) {
        float cell = max(1.0, min(ext.z, ext.w) / 1100.0);
        vec2 q = floor(p / cell);
        float n = fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
        col = col + e.x * 0.10 * n;
      }
      return vec4(clamp(col, 0.0, 1.0) * src.a, src.a);
    }
    """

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
