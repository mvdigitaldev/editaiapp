/// Temporizador da câmera (botão que alterna).
enum CameraTimer {
  off(0, 'Sem tempo'),
  three(3, '3 segundos'),
  ten(10, '10 segundos');

  const CameraTimer(this.seconds, this.label);

  final int seconds;
  final String label;

  CameraTimer get next => values[(index + 1) % values.length];

  static CameraTimer fromIndex(int? i) =>
      (i != null && i >= 0 && i < values.length) ? values[i] : CameraTimer.off;
}

const _shutterWords = {'xis', 'xiis', 'xiiis', 'chis', 'chiz', 'xiz', 'cheese'};

/// A pessoa falou "xis" (ou parecido) para tirar a foto?
///
/// Só palavras inteiras, para não disparar com frases das dicas faladas.
bool isShutterWord(String text) {
  final words =
      _normalize(text).split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty);
  for (final w in words) {
    if (_shutterWords.contains(w)) return true;
    // O reconhecedor às vezes escreve só a letra "X".
    if (w == 'x') return true;
  }
  return false;
}

String _normalize(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const to = 'aaaaaeeeeiiiiooooouuuuc';
  final lower = s.toLowerCase();
  final buf = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    buf.write(i >= 0 ? to[i] : ch);
  }
  return buf.toString();
}
