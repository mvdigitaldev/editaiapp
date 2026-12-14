/// Coisas pequenas que pedem foto macro (flor, borboleta, inseto…).
/// Rótulos do Vision (Apple) e do ML Kit (Google), em minúsculas.
const Set<String> macroSubjectLabels = {
  'flower',
  'flower_arrangement',
  'petal',
  'rose',
  'sunflower',
  'tulip',
  'orchid',
  'daisy',
  'insect',
  'butterfly',
  'moths and butterflies',
  'moth',
  'bee',
  'ladybug',
  'dragonfly',
  'caterpillar',
  'beetle',
  'spider',
  'snail',
  'mushroom',
};

/// A cena tem uma flor, um inseto ou outra coisa pequena para o macro?
bool hasMacroSubject(
  List<({String id, double confidence})> labels, {
  double minConfidence = 0.3,
}) {
  return labels.any(
    (l) =>
        l.confidence >= minConfidence &&
        macroSubjectLabels.contains(l.id.toLowerCase()),
  );
}

/// O que mostrar na tela sobre o macro.
enum MacroHint {
  /// O macro do celular está ligado ("Fotografia macro ativada").
  active,

  /// O celular tem macro, mas ainda não ligou: chegar mais perto.
  getCloser,

  /// O celular não tem lente macro: ficar a um palmo e usar o zoom.
  /// É só uma recomendação — nunca dizemos que o macro foi ativado.
  zoomIn,
}

/// Decide o aviso de macro.
/// [macroCapable]: o celular tem lente macro de verdade.
/// [macroNative]: essa lente está em uso agora.
/// [subject]: a IA viu uma flor/inseto.
/// [zoom]: zoom atual (1 = normal).
MacroHint? macroHintFor({
  required bool isFrontCamera,
  required bool macroCapable,
  required bool macroNative,
  required bool subject,
  required double zoom,
}) {
  if (isFrontCamera) return null;
  if (macroCapable && macroNative) return MacroHint.active;
  if (!subject) return null;
  if (macroCapable) return zoom <= 1.05 ? MacroHint.getCloser : null;
  // Sem lente macro: o zoom chega mais perto sem perder o foco.
  return zoom < 1.8 ? MacroHint.zoomIn : null;
}
