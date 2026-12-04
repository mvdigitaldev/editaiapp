import 'package:editaiapp/features/camera/domain/camera_beauty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('botão Beleza alterna e volta ao começo', () {
    expect(CameraBeauty.off.next, CameraBeauty.skin);
    expect(CameraBeauty.skin.next, CameraBeauty.skinMakeup);
    expect(CameraBeauty.skinMakeup.next, CameraBeauty.off);
  });

  test('só a maquiagem liga o batom; desligado não mexe em nada', () {
    expect(CameraBeauty.off.smooth, 0);
    expect(CameraBeauty.off.makeup, 0);
    expect(CameraBeauty.skin.makeup, 0);
    expect(CameraBeauty.skinMakeup.makeup, greaterThan(0));
    expect(CameraBeauty.skinMakeup.smooth, CameraBeauty.skin.smooth);
  });

  test('fromIndex tolera valor salvo inválido', () {
    expect(CameraBeauty.fromIndex(null), CameraBeauty.off);
    expect(CameraBeauty.fromIndex(9), CameraBeauty.off);
    expect(CameraBeauty.fromIndex(2), CameraBeauty.skinMakeup);
  });
}
