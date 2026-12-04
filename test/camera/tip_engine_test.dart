import 'dart:typed_data';

import 'package:editaiapp/features/camera/domain/camera_tip.dart';
import 'package:editaiapp/features/camera/domain/luma_analyzer.dart';
import 'package:editaiapp/features/camera/domain/scene_signals.dart';
import 'package:editaiapp/features/camera/domain/tip_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 3, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  group('tiltFromGravity', () {
    test('celular em pé e reto = 0°', () {
      expect(tiltFromGravity(0, 9.8, 0), closeTo(0, 0.01));
    });

    test('celular inclinado ~10°', () {
      // sin(10°)*9.8 ≈ 1.70, cos(10°)*9.8 ≈ 9.65
      expect(tiltFromGravity(1.70, 9.65, 0)!.abs(), closeTo(10, 0.2));
    });

    test('paisagem reta também conta como nível', () {
      expect(tiltFromGravity(9.8, 0, 0), closeTo(0, 0.01));
      expect(tiltFromGravity(-9.8, 0, 0), closeTo(0, 0.01));
    });

    test('celular deitado (apontado para a mesa) desliga o nível', () {
      expect(tiltFromGravity(0.3, 0.5, 9.7), isNull);
    });
  });

  group('TipEngine', () {
    test('só mostra a dica depois de a situação durar um pouco', () {
      final e = TipEngine();
      const tilted = SceneSignals(tiltDegrees: 8);
      expect(e.update(tilted, at(0)), isNull);
      expect(e.update(tilted, at(800)), isNull);
      expect(e.update(tilted, at(1300)), CameraTipTrigger.tilted);
    });

    test('some quando a pessoa endireita (com histerese)', () {
      final e = TipEngine();
      e.update(const SceneSignals(tiltDegrees: 8), at(0));
      e.update(const SceneSignals(tiltDegrees: 8), at(1300));
      // 2.5° ainda é "torto" enquanto a dica está na tela (limite 1.5°).
      expect(
        e.update(const SceneSignals(tiltDegrees: 2.5), at(1500)),
        CameraTipTrigger.tilted,
      );
      e.update(const SceneSignals(tiltDegrees: 0.5), at(1600));
      expect(e.update(const SceneSignals(tiltDegrees: 0.5), at(2600)), isNull);
    });

    test('X silencia a mesma dica por 30s', () {
      final e = TipEngine();
      const dark = SceneSignals(meanLuma: 20);
      e.update(dark, at(0));
      expect(e.update(dark, at(1300)), CameraTipTrigger.tooDark);
      e.dismiss(at(1400));
      expect(e.update(dark, at(5000)), isNull);
      // Continuou escuro o tempo todo: volta assim que o silêncio acaba.
      expect(e.update(dark, at(31000)), isNull);
      expect(e.update(dark, at(31500)), CameraTipTrigger.tooDark);
    });

    test('uma dica por vez, com prioridade para o nível', () {
      final e = TipEngine();
      const both = SceneSignals(tiltDegrees: 8, meanLuma: 20, shakiness: 1);
      e.update(both, at(0));
      expect(e.update(both, at(1300)), CameraTipTrigger.tilted);
    });

    test('selfie com rosto escuro', () {
      final e = TipEngine();
      const s = SceneSignals(
        meanLuma: 120,
        centerLuma: 60,
        edgeLuma: 160,
        isFrontCamera: true,
      );
      e.update(s, at(0));
      expect(e.update(s, at(1300)), CameraTipTrigger.faceDark);
    });

    test('contraluz na câmera de trás', () {
      final e = TipEngine();
      const s = SceneSignals(meanLuma: 170, centerLuma: 70, edgeLuma: 210);
      e.update(s, at(0));
      expect(e.update(s, at(1300)), CameraTipTrigger.backlit);
    });

    test('inclinação muito grande é intencional, sem dica', () {
      final e = TipEngine();
      expect(e.activeTriggers(const SceneSignals(tiltDegrees: 35)), isEmpty);
    });
  });

  group('analyzeLumaPlane', () {
    test('centro escuro e borda clara', () {
      const w = 200, h = 200;
      final bytes = Uint8List(w * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final inCenter = x >= 60 && x <= 140 && y >= 60 && y <= 140;
          bytes[y * w + x] = inCenter ? 40 : 200;
        }
      }
      final r = analyzeLumaPlane(
        bytes: bytes,
        width: w,
        height: h,
        bytesPerRow: w,
      )!;
      expect(r.center, lessThan(60));
      expect(r.edge, greaterThan(180));
    });
  });

  test('CameraTip.fromJson lê a linha do Supabase', () {
    final tip = CameraTip.fromJson({
      'trigger_key': 'shaky',
      'title': 'Segure firme',
      'message': 'Use as duas mãos.',
    });
    expect(tip.trigger, CameraTipTrigger.shaky);
    expect(
      () => CameraTip.fromJson({'trigger_key': 'novo', 'title': 'x'}),
      throwsFormatException,
    );
  });
}
