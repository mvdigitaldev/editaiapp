/// Retoque ao vivo da câmera: um botão só, que alterna entre os níveis.
enum CameraBeauty {
  off(label: 'Sem retoque', smooth: 0, makeup: 0),
  skin(label: 'Pele lisa', smooth: 0.7, makeup: 0),
  skinMakeup(label: 'Pele lisa + maquiagem', smooth: 0.7, makeup: 0.8);

  const CameraBeauty({
    required this.label,
    required this.smooth,
    required this.makeup,
  });

  final String label;

  /// 0–1, enviado para a câmera nativa.
  final double smooth;
  final double makeup;

  bool get isOn => this != CameraBeauty.off;

  CameraBeauty get next => values[(index + 1) % values.length];

  static CameraBeauty fromIndex(int? i) =>
      (i != null && i >= 0 && i < values.length) ? values[i] : CameraBeauty.off;
}
