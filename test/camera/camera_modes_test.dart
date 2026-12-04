import 'package:editaiapp/features/camera/domain/camera_modes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reconhece o "xis" do jeito que o reconhecedor escreve', () {
    expect(isShutterWord('xis'), isTrue);
    expect(isShutterWord('XIS!'), isTrue);
    expect(isShutterWord('falei xiis'), isTrue);
    expect(isShutterWord('X'), isTrue);
    expect(isShutterWord('cheese'), isTrue);
  });

  test('não dispara com frases comuns nem dentro de outras palavras', () {
    expect(isShutterWord('Celular torto. Deixe o celular reto'), isFalse);
    expect(isShutterWord('ximenes'), isFalse);
    expect(isShutterWord('táxi'), isFalse);
    expect(isShutterWord(''), isFalse);
  });

  test('temporizador alterna sem tempo, 3 e 10 segundos', () {
    expect(CameraTimer.off.next, CameraTimer.three);
    expect(CameraTimer.three.next, CameraTimer.ten);
    expect(CameraTimer.ten.next, CameraTimer.off);
    expect(CameraTimer.ten.seconds, 10);
    expect(CameraTimer.fromIndex(42), CameraTimer.off);
  });
}
