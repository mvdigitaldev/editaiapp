import 'package:editaiapp/features/camera/domain/macro_hint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  MacroHint? hint({
    bool front = false,
    bool capable = false,
    bool native = false,
    bool subject = false,
    double zoom = 1,
  }) =>
      macroHintFor(
        isFrontCamera: front,
        macroCapable: capable,
        macroNative: native,
        subject: subject,
        zoom: zoom,
      );

  test('macro do celular ligado: "ativada", mesmo sem flor', () {
    expect(hint(capable: true, native: true), MacroHint.active);
  });

  test('nunca diz "ativada" num celular sem lente macro', () {
    expect(hint(native: true, subject: true), MacroHint.zoomIn);
  });

  test('com macro, flor ainda longe: pede para chegar perto', () {
    expect(hint(capable: true, subject: true), MacroHint.getCloser);
    expect(hint(capable: true, subject: true, zoom: 2), isNull);
  });

  test('sem macro: recomenda o zoom até a pessoa aproximar', () {
    expect(hint(subject: true), MacroHint.zoomIn);
    expect(hint(subject: true, zoom: 2), isNull);
  });

  test('sem flor/inseto ou na frontal: nada', () {
    expect(hint(capable: true), isNull);
    expect(hint(front: true, capable: true, native: true), isNull);
  });

  test('reconhece flor e inseto pelos rótulos da IA', () {
    expect(hasMacroSubject([(id: 'Butterfly', confidence: 0.6)]), isTrue);
    expect(hasMacroSubject([(id: 'flower', confidence: 0.2)]), isFalse);
    expect(hasMacroSubject([(id: 'dog', confidence: 0.9)]), isFalse);
  });
}
