import 'package:editaiapp/features/camera/domain/portrait_depth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('barrinha do retrato vai de f/13 a f/1.4, como no iPhone', () {
    expect(PortraitDepth.label(0), 'f/13');
    expect(PortraitDepth.label(1), 'f/1.4');
    // Começa no mais suave.
    expect(PortraitDepth.label(PortraitDepth.defaultStrength), 'f/13');
    // Mais para a direita = abertura menor (fundo mais desfocado).
    var last = 100.0;
    for (var i = 0; i <= 20; i++) {
      final f = PortraitDepth.fNumber(i / 20);
      expect(f <= last, isTrue);
      last = f;
    }
  });
}
