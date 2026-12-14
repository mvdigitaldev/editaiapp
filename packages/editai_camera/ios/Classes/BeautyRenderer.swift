import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Ajustes de beleza escolhidos na câmera (0 = desligado, 1 = máximo).
struct BeautySettings: Equatable {
  var smooth: Double = 0
  var makeup: Double = 0
  /// Cor do batom (0–1).
  var lip: (r: Double, g: Double, b: Double) = (0.78, 0.30, 0.36)

  var lipColor: CIColor { CIColor(red: lip.r, green: lip.g, blue: lip.b) }

  static func == (l: BeautySettings, r: BeautySettings) -> Bool {
    l.smooth == r.smooth && l.makeup == r.makeup && l.lip == r.lip
  }

  var isActive: Bool { smooth > 0.01 || makeup > 0.01 }
}

/// Rosto em coordenadas da imagem (pixels, origem embaixo à esquerda — igual
/// ao Core Image e ao Vision).
struct FaceGeometry {
  var box: CGRect
  var contour: [CGPoint]
  var outerLips: [CGPoint]
  var innerLips: [CGPoint]
  var leftEye: [CGPoint]
  var rightEye: [CGPoint]
  var leftBrow: [CGPoint]
  var rightBrow: [CGPoint]
  /// Lábios vieram do MediaPipe (contorno exato).
  var preciseLips = false
  /// Contorno do rosto do MediaPipe (segue o rosto virado). Vazio sem ele.
  var oval: [CGPoint] = []
  /// Centro das maçãs do rosto (MediaPipe). Vazio sem ele.
  var cheeks: [CGPoint] = []

  var width: CGFloat { box.width }

  /// Todos os pontos numa lista (para suavizar o tremido entre quadros).
  var allPoints: [CGPoint] {
    contour + outerLips + innerLips + leftEye + rightEye + leftBrow + rightBrow + oval + cheeks
  }

  func with(points p: [CGPoint], box newBox: CGRect) -> FaceGeometry {
    var i = 0
    func take(_ n: Int) -> [CGPoint] {
      defer { i += n }
      return Array(p[i..<(i + n)])
    }
    return FaceGeometry(
      box: newBox,
      contour: take(contour.count),
      outerLips: take(outerLips.count),
      innerLips: take(innerLips.count),
      leftEye: take(leftEye.count),
      rightEye: take(rightEye.count),
      leftBrow: take(leftBrow.count),
      rightBrow: take(rightBrow.count),
      preciseLips: preciseLips,
      oval: take(oval.count),
      cheeks: take(cheeks.count))
  }

  /// Troca os lábios pelos do MediaPipe do rosto mais perto (se houver).
  func withLips(from found: [LipFinder.Lips]) -> FaceGeometry {
    let mouth = FaceGeometry.center(outerLips.isEmpty ? [CGPoint(x: box.midX, y: box.minY)] : outerLips)
    guard
      let best = found.min(by: {
        hypot($0.center.x - mouth.x, $0.center.y - mouth.y)
          < hypot($1.center.x - mouth.x, $1.center.y - mouth.y)
      }),
      hypot(best.center.x - mouth.x, best.center.y - mouth.y) < width * 0.35
    else { return self }
    var copy = self
    copy.outerLips = best.outer
    copy.innerLips = best.inner
    copy.preciseLips = true
    // Olhos, sobrancelhas, contorno e bochechas do MediaPipe: acompanham o
    // rosto virado de lado (os do Vision supõem o rosto de frente).
    if best.oval.count >= 20 { copy.oval = best.oval }
    if best.eyes.count == 2 { copy.leftEye = best.eyes[0]; copy.rightEye = best.eyes[1] }
    if best.brows.count == 2 { copy.leftBrow = best.brows[0]; copy.rightBrow = best.brows[1] }
    if best.cheeks.count == 2 { copy.cheeks = best.cheeks }
    return copy
  }

  static func center(_ pts: [CGPoint]) -> CGPoint {
    guard !pts.isEmpty else { return .zero }
    let s = pts.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
    return CGPoint(x: s.x / CGFloat(pts.count), y: s.y / CGFloat(pts.count))
  }
}

/// Pele lisa e maquiagem, iguais no preview e na foto final.
///
/// Pele: separação de frequências — tira só a faixa "média" (manchas, marcas,
/// poros grandes) e mantém a textura fina e o volume do rosto, para não ficar
/// com cara de boneco. Só dentro do rosto, sem olhos, sobrancelhas e boca.
///
/// Maquiagem natural: batom (mantém o brilho e a textura dos lábios) e blush.
enum BeautyRenderer {
  static let blushColor = CIColor(red: 0.93, green: 0.42, blue: 0.47)

  // MARK: - Detectar rostos

  /// Rostos com pontos do rosto. [maxSide] reduz a imagem para ser rápido.
  static func detectFaces(in image: CIImage, maxSide: CGFloat = 1280) -> [FaceGeometry] {
    let extent = image.extent
    let scale = min(1, maxSide / max(extent.width, extent.height))
    let small =
      scale < 1
      ? image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) : image
    let handler = VNImageRequestHandler(ciImage: small, options: [:])
    let faces = run(handler, size: extent.size, origin: extent.origin)
    guard !faces.isEmpty, LipFinder.shared.isReady else { return faces }
    let lips = LipFinder.shared.find(in: image, maxSide: maxSide)
    return faces.map { $0.withLips(from: lips) }
  }

  static func detectFaces(in buffer: CVPixelBuffer) -> [FaceGeometry] {
    let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
    let size = CGSize(
      width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
    let faces = run(handler, size: size, origin: .zero)
    guard !faces.isEmpty, LipFinder.shared.isReady else { return faces }
    let lips = LipFinder.shared.find(in: buffer)
    return faces.map { $0.withLips(from: lips) }
  }

  private static func run(_ handler: VNImageRequestHandler, size: CGSize, origin: CGPoint)
    -> [FaceGeometry]
  {
    let request = VNDetectFaceLandmarksRequest()
    do {
      try handler.perform([request])
    } catch {
      return []
    }
    return (request.results ?? []).compactMap { face in
      guard let lm = face.landmarks,
        let contour = lm.faceContour, let outer = lm.outerLips,
        let leftEye = lm.leftEye, let rightEye = lm.rightEye
      else { return nil }
      // Rostos muito pequenos (fundo da foto): deixa como está.
      guard face.boundingBox.width * size.width > 60 else { return nil }
      func pts(_ r: VNFaceLandmarkRegion2D?) -> [CGPoint] {
        guard let r = r else { return [] }
        return r.pointsInImage(imageSize: size).map {
          CGPoint(x: $0.x + origin.x, y: $0.y + origin.y)
        }
      }
      let b = face.boundingBox
      let box = CGRect(
        x: origin.x + b.minX * size.width, y: origin.y + b.minY * size.height,
        width: b.width * size.width, height: b.height * size.height)
      return FaceGeometry(
        box: box,
        contour: pts(contour),
        outerLips: pts(outer),
        innerLips: pts(lm.innerLips),
        leftEye: pts(leftEye),
        rightEye: pts(rightEye),
        leftBrow: pts(lm.leftEyebrow),
        rightBrow: pts(lm.rightEyebrow))
    }
  }

  // MARK: - Aplicar

  static func apply(_ image: CIImage, faces: [FaceGeometry], settings: BeautySettings) -> CIImage {
    guard settings.isActive, !faces.isEmpty else { return image }
    let extent = image.extent
    var out = image
    for face in faces {
      // Trabalha só na região do rosto (bem mais rápido no preview).
      let region = face.box.insetBy(dx: -face.width * 0.45, dy: -face.box.height * 0.6)
        .intersection(extent).integral
      guard !region.isEmpty else { continue }
      var local = out
      // Máscara de pele (como a do Photoshop): formato do rosto × cor da
      // pele. Tira olhos, cílios, sobrancelhas, boca, narinas, cabelo e fundo.
      let skin = skinMask(out, face: face, region: region)
      if settings.smooth > 0.01 {
        local = smoothSkin(local, face: face, region: region, amount: settings.smooth, mask: skin)
      }
      if settings.makeup > 0.01 {
        local = makeup(
          local, face: face, region: region, amount: settings.makeup, lipColor: settings.lipColor,
          skin: skin)
      }
      out = local.cropped(to: region).composited(over: out)
    }
    return out.cropped(to: extent)
  }

  private static func smoothSkin(
    _ image: CIImage, face: FaceGeometry, region: CGRect, amount: Double, mask: CIImage
  ) -> CIImage {
    // 0–1 é o normal; até 1.6 no topo da barrinha (mais forte).
    let a = CGFloat(max(0, min(1.6, amount)))
    let extra = max(0, a - 1)
    let w = face.width
    let base = image.cropped(to: region).clampedToExtent()

    // Faixa removida: entre o detalhe fino (poros) e o volume do rosto.
    let fine = base.applyingGaussianBlur(sigma: Double(max(0.8, w * 0.0035)))
    let coarse = base.applyingGaussianBlur(sigma: Double(max(3, w * 0.022)))
    // Pele "lisa": um desfoque médio, misturado onde não há contorno.
    let mid = base.applyingGaussianBlur(sigma: Double(max(2, w * 0.009)))

    var smooth: CIImage
    if let kernel = smoothKernel,
      let out = kernel.apply(
        extent: region,
        arguments: [
          base, fine, coarse, mid,
          min(a * 1.1, 1.3),  // quanto da faixa de manchas sai
          0.06,  // acima disso é contorno (pálpebra, narina, sorriso): fica
          0.22 * min(a, 1) + 0.4 * extra,  // pele mais lisa
        ])
    {
      smooth = out
    } else {
      smooth = mid
    }
    smooth = smooth.applyingFilter(
      "CIExposureAdjust", parameters: [kCIInputEVKey: 0.1 * min(a, 1.3)])

    return smooth.cropped(to: region).applyingFilter(
      "CIBlendWithMask",
      parameters: [kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: mask])
  }

  /// Pele lisa sem perder contornos: tira as manchas (diferenças pequenas)
  /// e deixa as bordas fortes (pálpebra, narina, boca) como estão.
  private static let smoothKernel: CIColorKernel? = CIColorKernel(
    source: """
      kernel vec4 editaiSmooth(__sample b, __sample f, __sample c, __sample m,
                               float k, float t, float s) {
        vec3 w = vec3(0.3, 0.59, 0.11);
        vec3 d = c.rgb - f.rgb;
        float keep = 1.0 - smoothstep(t, t * 2.5, abs(dot(d, w)));
        vec3 o = b.rgb + k * d * keep;
        float e = abs(dot(m.rgb - b.rgb, w));
        float plain = 1.0 - smoothstep(t * 0.7, t * 2.0, e);
        // Lisa, mas com a textura fina (poros) de volta: não vira plástico.
        vec3 lisa = m.rgb + (b.rgb - f.rgb) * 0.65;
        o = mix(o, lisa, clamp(s * plain, 0.0, 1.0));
        return vec4(clamp(o, 0.0, 1.0), 1.0);
      }
      """)

  private static func makeup(
    _ image: CIImage, face: FaceGeometry, region: CGRect, amount: Double, lipColor: CIColor,
    skin: CIImage
  ) -> CIImage {
    let a = CGFloat(max(0, min(1.6, amount)))
    let w = face.width
    var out = image

    // Batom: tom do batom com o brilho original dos lábios.
    if face.outerLips.count >= 6 {
      let colored = CIImage(color: lipColor).cropped(to: region).applyingFilter(
        "CIColorBlendMode", parameters: [kCIInputBackgroundImageKey: out])
      // Um pouco de "multiplicar" dá profundidade sem virar adesivo.
      let deep = CIImage(color: lipColor).cropped(to: region).applyingFilter(
        "CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: out])
      let lips = colored.applyingFilter(
        "CIDissolveTransition", parameters: [kCIInputTargetImageKey: deep, kCIInputTimeKey: 0.15])
      // Contorno exato (MediaPipe): borda fina, sem aumentar. Vision: um
      // pouco maior, porque ele fica por dentro do lábio.
      let outerScale: CGFloat = face.preciseLips ? 1.02 : 1.08
      var mask = drawMask(region: region, feather: max(1, w * 0.0035), opacity: 0.38 * a) { ctx in
        fill(ctx, face.outerLips, scale: outerScale)
        if face.innerLips.count >= 4 { fill(ctx, face.innerLips, scale: 1.0, gray: 0) }
      }
      // Dentes (claros e sem cor) e o fundo escuro da boca ficam sem batom.
      if let kernel = lipKernel,
        let guarded = kernel.apply(extent: region, arguments: [out.cropped(to: region), mask])
      {
        mask = guarded
      }
      out = lips.applyingFilter(
        "CIBlendWithMask",
        parameters: [kCIInputBackgroundImageKey: out, kCIInputMaskImageKey: mask])
    }

    // Blush nas maçãs do rosto, só onde é pele (nunca no cabelo/fundo).
    var blush: CIImage?
    for (cheek, radius) in cheeks(face) {
      let gradient = CIFilter(
        name: "CIRadialGradient",
        parameters: [
          "inputCenter": CIVector(cgPoint: cheek),
          "inputRadius0": radius * 0.1,
          "inputRadius1": radius,
          "inputColor0": CIColor(
            red: blushColor.red, green: blushColor.green, blue: blushColor.blue,
            alpha: 0.22 * a),
          "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
        ])?.outputImage?.cropped(to: region)
      if let g = gradient { blush = blush.map { g.composited(over: $0) } ?? g }
    }
    if let blush = blush {
      out = blush.composited(over: out).applyingFilter(
        "CIBlendWithMask",
        parameters: [kCIInputBackgroundImageKey: out, kCIInputMaskImageKey: skin])
    }
    return out
  }

  /// Máscara × "parece lábio": 0 em dentes (claros e quase sem cor) e no
  /// interior escuro da boca, com transição suave.
  private static let lipKernel: CIColorKernel? = CIColorKernel(
    source: """
      kernel vec4 editaiLipGuard(__sample p, __sample m) {
        float hi = max(p.r, max(p.g, p.b));
        float lo = min(p.r, min(p.g, p.b));
        float sat = hi > 0.0 ? (hi - lo) / hi : 0.0;
        float lum = dot(p.rgb, vec3(0.3, 0.59, 0.11));
        float teeth = smoothstep(0.42, 0.62, lum) * (1.0 - smoothstep(0.14, 0.30, sat));
        float dark = 1.0 - smoothstep(0.06, 0.14, lum);
        float k = m.r * (1.0 - teeth) * (1.0 - dark);
        return vec4(k, k, k, 1.0);
      }
      """)

  // MARK: - Máscaras

  /// Centro e raio do blush de cada lado. Com o MediaPipe, a bochecha de
  /// trás (rosto virado) fica menor: o raio não passa da borda do rosto.
  private static func cheeks(_ face: FaceGeometry) -> [(CGPoint, CGFloat)] {
    let w = face.width
    if face.cheeks.count == 2, face.oval.count >= 20 {
      return face.cheeks.map { c in
        let edge = face.oval.map { hypot($0.x - c.x, $0.y - c.y) }.min() ?? w
        return (c, max(w * 0.03, min(w * 0.16, edge * 0.9)))
      }
    }
    let mouth = FaceGeometry.center(face.outerLips)
    return [face.leftEye, face.rightEye].filter { !$0.isEmpty }.map { eye in
      let e = FaceGeometry.center(eye)
      let side: CGFloat = e.x < face.box.midX ? -1 : 1
      let cheek = CGPoint(
        x: e.x + (mouth.x - e.x) * 0.15 + side * w * 0.07,
        y: e.y + (mouth.y - e.y) * 0.5)
      return (cheek, w * 0.16)
    }
  }

  /// Pele do rosto: formato do rosto (sem olhos, sobrancelhas e boca) ×
  /// "parece a pele desta pessoa" (cor comparada com a das bochechas).
  private static func skinMask(_ image: CIImage, face: FaceGeometry, region: CGRect) -> CIImage {
    let shape = faceShapeMask(face: face, region: region)
    guard let kernel = skinKernel, let reference = skinReference(image, face: face, region: region)
    else { return shape }
    let w = face.width
    // Calcula numa cópia pequena (rápido) e amplia suavizando a borda.
    let s = min(1, 480 / max(region.width, region.height))
    let down = CGAffineTransform(translationX: -region.minX, y: -region.minY)
      .concatenating(CGAffineTransform(scaleX: s, y: s))
    let small = image.cropped(to: region).transformed(by: down)
    guard let tone = kernel.apply(extent: small.extent, arguments: [small, reference]) else {
      return shape
    }
    let toneFull = tone.clampedToExtent()
      .applyingGaussianBlur(sigma: Double(max(0.8, w * 0.004 * s)))
      .transformed(by: down.inverted())
      .cropped(to: region)
    return shape.applyingFilter(
      "CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: toneFull]
    ).cropped(to: region)
  }

  /// Cor média da pele (bochechas), como uma imagem de uma cor só.
  private static func skinReference(_ image: CIImage, face: FaceGeometry, region: CGRect)
    -> CIImage?
  {
    let w = face.width
    let spots = cheeks(face).map { c, _ in
      CGRect(x: c.x - w * 0.05, y: c.y - w * 0.05, width: w * 0.1, height: w * 0.1)
        .intersection(region)
    }.filter { !$0.isEmpty }
    let averages = spots.compactMap {
      // A média sai num pixel em (0, 0).
      image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: $0)])
        .cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        .clampedToExtent()
    }
    guard let first = averages.first else { return nil }
    guard averages.count > 1 else { return first }
    return first.applyingFilter(
      "CIDissolveTransition", parameters: [kCIInputTargetImageKey: averages[1], kCIInputTimeKey: 0.5])
  }

  /// 1 = mesma cor da pele (luz e sombra não importam), 0 = outra coisa
  /// (cabelo, cílios, narinas, olhos, dentes, roupa, fundo).
  private static let skinKernel: CIColorKernel? = CIColorKernel(
    source: """
      kernel vec4 editaiSkin(__sample p, __sample r) {
        float y = dot(p.rgb, vec3(0.299, 0.587, 0.114));
        vec2 c = vec2(dot(p.rgb, vec3(-0.169, -0.331, 0.5)), dot(p.rgb, vec3(0.5, -0.419, -0.081)));
        float yr = dot(r.rgb, vec3(0.299, 0.587, 0.114));
        vec2 cr = vec2(dot(r.rgb, vec3(-0.169, -0.331, 0.5)), dot(r.rgb, vec3(0.5, -0.419, -0.081)));
        float d = distance(c / max(y, 0.04), cr / max(yr, 0.04));
        float tone = 1.0 - smoothstep(0.12, 0.32, d);
        float lit = smoothstep(0.28, 0.5, y / max(yr, 0.04));
        float k = tone * lit;
        return vec4(k, k, k, 1.0);
      }
      """)

  /// Formato do rosto: contorno + testa, sem olhos, sobrancelhas e boca.
  private static func faceShapeMask(face: FaceGeometry, region: CGRect) -> CIImage {
    let w = face.width
    let precise = face.oval.count >= 20
    return drawMask(region: region, feather: max(1.5, w * (precise ? 0.012 : 0.03)), opacity: 1) {
      ctx in
      let path = CGMutablePath()
      if precise {
        // Contorno do MediaPipe, um pouco para dentro (a borda fica no rosto).
        let c = FaceGeometry.center(face.oval)
        path.addLines(
          between: face.oval.map {
            CGPoint(x: c.x + ($0.x - c.x) * 0.97, y: c.y + ($0.y - c.y) * 0.97)
          })
        path.closeSubpath()
      } else if face.contour.count >= 5 {
        // Contorno do queixo (orelha a orelha) + arco da testa por cima.
        let jaw = face.contour
        path.addLines(between: jaw)
        let first = jaw.first!, last = jaw.last!
        let top = face.box.maxY + face.box.height * 0.18
        let midX = (first.x + last.x) / 2
        path.addCurve(
          to: first,
          control1: CGPoint(x: last.x + (last.x - midX) * 0.05, y: top),
          control2: CGPoint(x: first.x + (first.x - midX) * 0.05, y: top))
        path.closeSubpath()
      } else {
        path.addEllipse(in: face.box.insetBy(dx: w * 0.05, dy: -face.box.height * 0.08))
      }
      ctx.addPath(path)
      ctx.setFillColor(gray: 1, alpha: 1)
      ctx.fillPath()

      // Mantém nítidos: olhos (com os cílios), sobrancelhas e boca.
      let eyeScale: CGFloat = precise ? 1.7 : 1.5
      fill(ctx, face.leftEye, scale: eyeScale, gray: 0, minThickness: w * 0.035)
      fill(ctx, face.rightEye, scale: eyeScale, gray: 0, minThickness: w * 0.035)
      fill(ctx, face.leftBrow, scale: 1.3, gray: 0, minThickness: w * 0.05)
      fill(ctx, face.rightBrow, scale: 1.3, gray: 0, minThickness: w * 0.05)
      fill(ctx, face.outerLips, scale: 1.12, gray: 0)
    }
  }

  /// Desenha uma máscara cinza em baixa resolução e devolve em tamanho real,
  /// com bordas suaves.
  private static func drawMask(
    region: CGRect, feather: CGFloat, opacity: CGFloat, draw: (CGContext) -> Void
  ) -> CIImage {
    let maxSide: CGFloat = 384
    let s = min(1, maxSide / max(region.width, region.height))
    let pw = max(1, Int((region.width * s).rounded(.up)))
    let ph = max(1, Int((region.height * s).rounded(.up)))
    guard
      let ctx = CGContext(
        data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return CIImage(color: .black).cropped(to: region) }
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
    // Coordenadas da imagem → máscara.
    ctx.scaleBy(x: s, y: s)
    ctx.translateBy(x: -region.minX, y: -region.minY)
    ctx.setShouldAntialias(true)
    draw(ctx)
    guard let cg = ctx.makeImage() else { return CIImage(color: .black).cropped(to: region) }

    var mask = CIImage(cgImage: cg)
      .transformed(by: CGAffineTransform(scaleX: 1 / s, y: 1 / s))
      .transformed(by: CGAffineTransform(translationX: region.minX, y: region.minY))
    mask = mask.clampedToExtent().applyingGaussianBlur(sigma: Double(feather))
    if opacity < 0.999 {
      mask = scaled(mask, opacity, keepAlpha: true)
    }
    return mask.cropped(to: region)
  }

  /// Preenche o polígono, ampliado em volta do centro.
  private static func fill(
    _ ctx: CGContext, _ pts: [CGPoint], scale: CGFloat, gray: CGFloat = 1,
    minThickness: CGFloat = 0
  ) {
    guard pts.count >= 3 else { return }
    let c = FaceGeometry.center(pts)
    let scaledPts = pts.map { CGPoint(x: c.x + ($0.x - c.x) * scale, y: c.y + ($0.y - c.y) * scale) }
    ctx.setFillColor(gray: gray, alpha: 1)
    ctx.beginPath()
    ctx.addLines(between: scaledPts)
    ctx.closePath()
    ctx.fillPath()
    if minThickness > 0 {
      // Sobrancelhas às vezes vêm como uma linha fina: engrossa.
      ctx.setStrokeColor(gray: gray, alpha: 1)
      ctx.setLineWidth(minThickness)
      ctx.setLineJoin(.round)
      ctx.setLineCap(.round)
      ctx.beginPath()
      ctx.addLines(between: scaledPts)
      ctx.strokePath()
    }
  }

  /// Multiplica as cores por [k]; alfa vira 0 (para somar) ou fica igual.
  private static func scaled(_ image: CIImage, _ k: CGFloat, keepAlpha: Bool = false) -> CIImage {
    image.applyingFilter(
      "CIColorMatrix",
      parameters: [
        "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
        "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
        "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: keepAlpha ? 1 : 0),
      ])
  }
}
