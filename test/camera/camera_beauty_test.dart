import 'package:editaiapp/features/camera/domain/camera_beauty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Beleza e Maquiagem ligam e desligam cada um sem mexer no outro', () {
    expect(CameraBeauty.off.toggledSkin, CameraBeauty.skin);
    expect(CameraBeauty.off.toggledMakeup, CameraBeauty.makeup);
    expect(CameraBeauty.skin.toggledMakeup, CameraBeauty.skinMakeup);
    expect(CameraBeauty.skinMakeup.toggledSkin, CameraBeauty.makeup);
    expect(CameraBeauty.makeup.toggledMakeup, CameraBeauty.off);
    expect(CameraBeauty.skinMakeup.toggledMakeup, CameraBeauty.skin);
  });

  test('só maquiagem: batom sem pele lisa', () {
    expect(CameraBeauty.makeup.smoothFor(1), 0);
    expect(CameraBeauty.makeup.makeupFor(0.5), 0.5);
    expect(CameraBeauty.fromIndex(3), CameraBeauty.makeup);
  });

  test('só a maquiagem liga o batom; desligado não mexe em nada', () {
    expect(CameraBeauty.off.smoothFor(1), 0);
    expect(CameraBeauty.off.makeupFor(1), 0);
    expect(CameraBeauty.skin.makeupFor(1), 0);
    expect(CameraBeauty.skin.smoothFor(0.5), 0.5);
    expect(CameraBeauty.skinMakeup.makeupFor(0.5), 0.5);
  });

  test('intensidade nunca abaixo do mínimo nem acima da força máxima', () {
    expect(CameraBeauty.skin.smoothFor(0), CameraBeauty.minIntensity);
    expect(CameraBeauty.skin.smoothFor(3), CameraBeauty.maxStrength);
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

  test('barrinha: igual até o meio, mais forte só no topo', () {
    expect(CameraBeauty.strengthFor(0.15), 0.15);
    expect(CameraBeauty.strengthFor(0.5), 0.5);
    expect(CameraBeauty.strengthFor(0.75), closeTo(0.9, 1e-9));
    expect(
        CameraBeauty.strengthFor(1), closeTo(CameraBeauty.maxStrength, 1e-9));
    expect(CameraBeauty.off.smoothFor(1), 0);
    expect(CameraBeauty.skinMakeup.makeupFor(1), CameraBeauty.maxStrength);
  });
}
