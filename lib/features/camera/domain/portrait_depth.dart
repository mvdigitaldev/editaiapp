import 'dart:math' as math;

/// Profundidade do modo retrato, mostrada como a abertura do iPhone (f/).
///
/// Mesma escala do iPhone: a barrinha vai de 0 (f/13, desfoque bem suave)
/// a 1 (f/1.4, fundo bem desfocado). Começa no mais suave (f/13).
class PortraitDepth {
  PortraitDepth._();

  static const double defaultStrength = 0;
  static const double maxF = 13;
  static const double minF = 1.4;

  /// Aberturas "de câmera", para o número não ficar quebrado.
  static const List<double> stops = [
    1.4, 1.8, 2, 2.2, 2.5, 2.8, 3.2, 3.5, 4, 4.5, 5, 5.6, //
    6.3, 7.1, 8, 9, 10, 11, 13,
  ];

  /// Abertura para a posição da barrinha (escala logarítmica, como a lente).
  static double fNumber(double strength) {
    final s = strength.clamp(0.0, 1.0);
    final raw =
        math.exp(math.log(maxF) + (math.log(minF) - math.log(maxF)) * s);
    var best = stops.first;
    for (final f in stops) {
      if ((math.log(f) - math.log(raw)).abs() <
          (math.log(best) - math.log(raw)).abs()) {
        best = f;
      }
    }
    return best;
  }

  static String label(double strength) {
    final f = fNumber(strength);
    final text = f == f.roundToDouble() ? f.toStringAsFixed(0) : '$f';
    return 'f/$text';
  }
}
