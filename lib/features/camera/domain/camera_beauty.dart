/// Retoque ao vivo da câmera. Dois botões independentes: "Beleza" liga a
/// pele lisa e "Maquiagem" liga o batom/blush. (A ordem dos valores é a que
/// fica salva no aparelho: só acrescentar no fim.)
enum CameraBeauty {
  off(label: 'Sem retoque', hasSkin: false, hasMakeup: false),
  skin(label: 'Pele lisa', hasSkin: true, hasMakeup: false),
  skinMakeup(label: 'Pele lisa + maquiagem', hasSkin: true, hasMakeup: true),
  makeup(label: 'Maquiagem', hasSkin: false, hasMakeup: true);

  const CameraBeauty({
    required this.label,
    required this.hasSkin,
    required this.hasMakeup,
  });

  final String label;
  final bool hasSkin;
  final bool hasMakeup;

  bool get isOn => this != CameraBeauty.off;

  /// O nível com a pele lisa e a maquiagem pedidas.
  static CameraBeauty of({required bool skin, required bool makeup}) => skin
      ? (makeup ? CameraBeauty.skinMakeup : CameraBeauty.skin)
      : (makeup ? CameraBeauty.makeup : CameraBeauty.off);

  /// Liga/desliga a pele lisa, mantendo a maquiagem como está.
  CameraBeauty get toggledSkin => of(skin: !hasSkin, makeup: hasMakeup);

  /// Liga/desliga a maquiagem, mantendo a pele lisa como está.
  CameraBeauty get toggledMakeup => of(skin: hasSkin, makeup: !hasMakeup);

  /// Quanto de pele lisa (0–1) para a intensidade da barrinha.
  double smoothFor(double intensity) => hasSkin ? strengthFor(intensity) : 0;

  /// Quanto de maquiagem (0–1) para a intensidade da barrinha.
  double makeupFor(double intensity) =>
      hasMakeup ? strengthFor(intensity) : 0;

  static const double minIntensity = 0.15;
  static const double defaultIntensity = 0.5;

  static double clampIntensity(double v) => v.clamp(minIntensity, 1.0);

  /// Força enviada ao nativo. Até o meio da barrinha é igual à posição;
  /// da metade para cima cresce mais rápido, chegando a [maxStrength] no fim.
  static const double maxStrength = 1.6;
  static double strengthFor(double intensity) {
    final v = clampIntensity(intensity);
    if (v <= 0.5) return v;
    final t = (v - 0.5) / 0.5;
    return v + (maxStrength - 1) * t * t;
  }

  static CameraBeauty fromIndex(int? i) =>
      (i != null && i >= 0 && i < values.length) ? values[i] : CameraBeauty.off;
}

/// Cores de batom (bolinhas na tela).
enum LipShade {
  nude(label: 'Nude', r: 0.80, g: 0.52, b: 0.47, argb: 0xFFC98676),
  rose(label: 'Rosado', r: 0.85, g: 0.40, b: 0.47, argb: 0xFFDA6E80),
  red(label: 'Vermelho', r: 0.75, g: 0.12, b: 0.18, argb: 0xFFBF1F2E);

  const LipShade({
    required this.label,
    required this.r,
    required this.g,
    required this.b,
    required this.argb,
  });

  final String label;
  final double r;
  final double g;
  final double b;

  /// Cor da bolinha na tela.
  final int argb;

  static LipShade fromIndex(int? i) =>
      (i != null && i >= 0 && i < values.length) ? values[i] : LipShade.rose;
}
