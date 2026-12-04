import 'package:editaiapp/features/camera/domain/camera_beauty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('botão Beleza alterna e volta ao começo', () {
    expect(CameraBeauty.off.next, CameraBeauty.skin);
    expect(CameraBeauty.skin.next, CameraBeauty.skinMakeup);
    expect(CameraBeauty.skinMakeup.next, CameraBeauty.off);
  });

  test('só a maquiagem liga o batom; desligado não mexe em nada', () {
    expect(CameraBeauty.off.smoothFor(1), 0);
    expect(CameraBeauty.off.makeupFor(1), 0);
    expect(CameraBeauty.skin.makeupFor(1), 0);
    expect(CameraBeauty.skin.smoothFor(0.5), 0.5);
    expect(CameraBeauty.skinMakeup.makeupFor(0.5), 0.5);
  });

  test('intensidade nunca abaixo do mínimo nem acima de 1', () {
    expect(CameraBeauty.skin.smoothFor(0), CameraBeauty.minIntensity);
    expect(CameraBeauty.skin.smoothFor(3), 1);
  });

  test('cor de batom salva inválida volta para rosado', () {
    expect(LipShade.fromIndex(null), LipShade.rose);
    expect(LipShade.fromIndex(7), LipShade.rose);
    expect(LipShade.fromIndex(2), LipShade.red);
  });

  test('fromIndex tolera valor salvo inválido', () {
    expect(CameraBeauty.fromIndex(null), CameraBeauty.off);
    expect(CameraBeauty.fromIndex(9), CameraBeauty.off);
    expect(CameraBeauty.fromIndex(2), CameraBeauty.skinMakeup);
  });
}
