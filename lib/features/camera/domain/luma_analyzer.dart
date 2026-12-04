import 'dart:typed_data';

/// Brilho médio (0–255) da imagem inteira, do centro e da borda.
class LumaReading {
  const LumaReading({
    required this.mean,
    required this.center,
    required this.edge,
  });

  final double mean;
  final double center;
  final double edge;
}

/// Lê o plano Y (luminância) de um frame YUV, pulando pixels para ser barato
/// (~1.000 amostras por frame, roda em menos de 1 ms).
///
/// "Centro" = retângulo do meio (40% da largura × 40% da altura), onde costuma
/// estar o rosto na selfie ou o assunto principal.
LumaReading? analyzeLumaPlane({
  required Uint8List bytes,
  required int width,
  required int height,
  required int bytesPerRow,
}) {
  if (width <= 0 || height <= 0 || bytes.isEmpty) return null;

  final step = (width / 40).floor().clamp(4, 64);
  final cx0 = width * 0.3, cx1 = width * 0.7;
  final cy0 = height * 0.3, cy1 = height * 0.7;

  var total = 0, totalN = 0;
  var center = 0, centerN = 0;
  var edge = 0, edgeN = 0;

  for (var y = 0; y < height; y += step) {
    final row = y * bytesPerRow;
    for (var x = 0; x < width; x += step) {
      final i = row + x;
      if (i >= bytes.length) break;
      final v = bytes[i];
      total += v;
      totalN++;
      if (x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1) {
        center += v;
        centerN++;
      } else {
        edge += v;
        edgeN++;
      }
    }
  }

  if (totalN == 0 || centerN == 0 || edgeN == 0) return null;
  return LumaReading(
    mean: total / totalN,
    center: center / centerN,
    edge: edge / edgeN,
  );
}
