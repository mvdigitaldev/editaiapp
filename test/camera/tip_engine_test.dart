import 'dart:typed_data';

import 'package:editaiapp/features/camera/domain/camera_tip.dart';
import 'package:editaiapp/features/camera/domain/luma_analyzer.dart';
import 'package:editaiapp/features/camera/domain/scene_kind.dart';
import 'package:editaiapp/features/camera/domain/scene_signals.dart';
import 'package:editaiapp/features/camera/domain/tip_engine.dart';
import 'package:editaiapp/features/camera/domain/tip_log.dart';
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

  group('gatilhos do Fabiano', () {
    test('selfie com o celular colado no rosto', () {
      final e = TipEngine();
      const close = SceneSignals(isFrontCamera: true, faces: 1, faceArea: 0.3);
      const ok = SceneSignals(isFrontCamera: true, faces: 1, faceArea: 0.12);
      expect(
          e.activeTriggers(close), contains(CameraTipTrigger.selfieTooClose));
      expect(e.activeTriggers(ok),
          isNot(contains(CameraTipTrigger.selfieTooClose)));
      // Câmera de trás com rosto grande é retrato de perto, não selfie.
      expect(
        e.activeTriggers(const SceneSignals(faces: 1, faceArea: 0.3)),
        isNot(contains(CameraTipTrigger.selfieTooClose)),
      );
    });

    test('afastou o celular: some e conta como acerto', () {
      final e = TipEngine();
      const close = SceneSignals(isFrontCamera: true, faces: 1, faceArea: 0.3);
      const ok = SceneSignals(isFrontCamera: true, faces: 1, faceArea: 0.12);
      e.update(close, at(0));
      expect(e.update(close, at(1300)), CameraTipTrigger.selfieTooClose);
      e.update(ok, at(1400));
      e.update(ok, at(2400));
      expect(e.takeResolved(), CameraTipTrigger.selfieTooClose);
    });

    test('zoom alto, grupo, prédio e muitas fotos', () {
      final e = TipEngine();
      expect(e.activeTriggers(const SceneSignals(zoom: 8)),
          contains(CameraTipTrigger.zoomHigh));
      expect(e.activeTriggers(const SceneSignals(zoom: 2)),
          isNot(contains(CameraTipTrigger.zoomHigh)));
      expect(e.activeTriggers(const SceneSignals(scene: SceneKind.group)),
          contains(CameraTipTrigger.sceneGroup));
      expect(e.activeTriggers(const SceneSignals(scene: SceneKind.building)),
          contains(CameraTipTrigger.sceneBuilding));
      expect(e.activeTriggers(const SceneSignals(recentShots: 4)),
          contains(CameraTipTrigger.manyAttempts));
      expect(e.activeTriggers(const SceneSignals(recentShots: 2)),
          isNot(contains(CameraTipTrigger.manyAttempts)));
    });

    test('pés cortados só na câmera traseira', () {
      final e = TipEngine();
      expect(e.activeTriggers(const SceneSignals(feetCut: true)),
          contains(CameraTipTrigger.feetCut));
      expect(
          e.activeTriggers(
              const SceneSignals(feetCut: true, isFrontCamera: true)),
          isNot(contains(CameraTipTrigger.feetCut)));
    });

    test('poste ou placa na paisagem = poluição visual', () {
      const pole = [(id: 'pole', confidence: 0.6)];
      expect(
        hasVisualClutter(
            labels: pole, isFrontCamera: false, scene: SceneKind.landscape),
        isTrue,
      );
      expect(hasVisualClutter(labels: pole, isFrontCamera: true), isFalse);
      expect(
        hasVisualClutter(
            labels: pole, isFrontCamera: false, scene: SceneKind.document),
        isFalse,
      );
      expect(
        hasVisualClutter(
          labels: const [(id: 'pole', confidence: 0.1)],
          isFrontCamera: false,
        ),
        isFalse,
      );
      final e = TipEngine();
      expect(e.activeTriggers(const SceneSignals(visualClutter: true)),
          contains(CameraTipTrigger.visualClutter));
    });

    test('três rostos = grupo; prédio pelos rótulos da IA', () {
      expect(
        classifyScene(labels: const [], faces: 3, isFrontCamera: false),
        SceneKind.group,
      );
      expect(
        classifyScene(
          labels: const [(id: 'structure', confidence: 0.8)],
          faces: 0,
          isFrontCamera: false,
        ),
        SceneKind.building,
      );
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

    test('contraluz: rosto bem mais escuro que a cena', () {
      final e = TipEngine();
      // O celular expôs pela média: centro e borda parecidos, mas o rosto
      // está escuro e tem janela estourada atrás.
      const s = SceneSignals(
        meanLuma: 140,
        centerLuma: 120,
        edgeLuma: 150,
        faces: 1,
        faceLuma: 60,
        highlights: 0.1,
      );
      expect(e.activeTriggers(s), contains(CameraTipTrigger.backlit));
    });

    test('contraluz: muita área estourada com o centro escuro', () {
      final e = TipEngine();
      const s = SceneSignals(
        meanLuma: 130,
        centerLuma: 80,
        edgeLuma: 140,
        highlights: 0.2,
      );
      expect(e.activeTriggers(s), contains(CameraTipTrigger.backlit));
    });

    test('rosto bem iluminado com fundo claro não é contraluz', () {
      final e = TipEngine();
      const s = SceneSignals(
        meanLuma: 140,
        centerLuma: 135,
        edgeLuma: 145,
        faces: 1,
        faceLuma: 130,
        highlights: 0.03,
      );
      expect(e.activeTriggers(s), isNot(contains(CameraTipTrigger.backlit)));
    });

    test('macro: dica de foto de pertinho no lugar das outras cenas', () {
      final e = TipEngine();
      const s = SceneSignals(
        macro: true,
        scene: SceneKind.landscape,
        visualClutter: true,
        feetCut: true,
      );
      final active = e.activeTriggers(s);
      expect(active, contains(CameraTipTrigger.sceneMacro));
      expect(active, isNot(contains(CameraTipTrigger.sceneLandscape)));
      expect(active, isNot(contains(CameraTipTrigger.visualClutter)));
      expect(active, isNot(contains(CameraTipTrigger.feetCut)));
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

  group('classifyScene', () {
    test('criança vence pessoa genérica', () {
      expect(
        classifyScene(
          labels: [
            (id: 'people', confidence: 0.9),
            (id: 'child', confidence: 0.6)
          ],
          faces: 1,
          faceArea: 0.05,
          isFrontCamera: false,
        ),
        SceneKind.child,
      );
    });

    test('rótulos do ML Kit (maiúsculas) também valem', () {
      expect(
        classifyScene(
          labels: [(id: 'Dog', confidence: 0.8)],
          faces: 0,
          isFrontCamera: false,
        ),
        SceneKind.pet,
      );
    });

    test('rosto na frontal = selfie; na traseira = retrato', () {
      expect(
        classifyScene(labels: const [], faces: 1, isFrontCamera: true),
        SceneKind.selfie,
      );
      expect(
        classifyScene(
          labels: const [],
          faces: 1,
          faceArea: 0.05,
          isFrontCamera: false,
        ),
        SceneKind.portrait,
      );
    });

    test('confiança baixa é ignorada', () {
      expect(
        classifyScene(
          labels: [(id: 'food', confidence: 0.1)],
          faces: 0,
          isFrontCamera: false,
        ),
        isNull,
      );
    });
  });

  group('aulas por cena', () {
    test('aparece, some sozinha e não repete logo', () {
      final e = TipEngine();
      const s = SceneSignals(scene: SceneKind.food);
      e.update(s, at(0));
      expect(e.update(s, at(1300)), CameraTipTrigger.sceneFood);
      expect(e.update(s, at(5000)), CameraTipTrigger.sceneFood);
      expect(e.update(s, at(8400)), isNull); // passou 7s: some
      expect(e.update(s, at(60000)), isNull); // em cooldown
    });

    test('problema novo passa na frente da aula', () {
      final e = TipEngine();
      e.update(const SceneSignals(scene: SceneKind.child), at(0));
      expect(
        e.update(const SceneSignals(scene: SceneKind.child), at(1300)),
        CameraTipTrigger.sceneChild,
      );
      const tilted = SceneSignals(scene: SceneKind.child, tiltDegrees: 8);
      e.update(tilted, at(1400));
      expect(e.update(tilted, at(2700)), CameraTipTrigger.tilted);
    });

    test('horizonte torto só em paisagem', () {
      final e = TipEngine();
      expect(
        e.activeTriggers(
          const SceneSignals(scene: SceneKind.landscape, horizonDegrees: 6),
        ),
        contains(CameraTipTrigger.horizonTilted),
      );
      expect(
        e.activeTriggers(
          const SceneSignals(scene: SceneKind.food, horizonDegrees: 6),
        ),
        isNot(contains(CameraTipTrigger.horizonTilted)),
      );
    });

    test('olhos fechados', () {
      final e = TipEngine();
      expect(
        e.activeTriggers(const SceneSignals(eyesClosed: true)),
        contains(CameraTipTrigger.eyesClosed),
      );
    });
  });

  group('você acertou', () {
    test('problema corrigido vira "resolvido"', () {
      final e = TipEngine();
      const tilted = SceneSignals(tiltDegrees: 8);
      e.update(tilted, at(0));
      expect(e.update(tilted, at(1300)), CameraTipTrigger.tilted);
      e.update(const SceneSignals(tiltDegrees: 0.5), at(1400));
      expect(e.update(const SceneSignals(tiltDegrees: 0.5), at(2400)), isNull);
      expect(e.takeResolved(), CameraTipTrigger.tilted);
      expect(e.takeResolved(), isNull); // lido uma vez só
    });

    test('fechar no X não conta como resolvido', () {
      final e = TipEngine();
      const dark = SceneSignals(meanLuma: 20);
      e.update(dark, at(0));
      e.update(dark, at(1300));
      e.dismiss(at(1400));
      expect(e.takeResolved(), isNull);
    });
  });

  group('TipLog', () {
    test('guarda o que apareceu e o que aconteceu', () {
      final log = TipLog();
      log.shown(CameraTipTrigger.tilted, at(0));
      log.shown(CameraTipTrigger.sceneFood, at(2000));
      log.resolved(CameraTipTrigger.tilted);
      log.seen(CameraTipTrigger.sceneFood);
      final entries = log.entries;
      expect(entries.first.trigger, CameraTipTrigger.sceneFood);
      expect(entries.last.status, TipLogStatus.resolved);
    });

    test('dicas desta foto = só as desde a foto anterior', () {
      final log = TipLog();
      log.shown(CameraTipTrigger.tilted, at(0));
      log.markPhoto(at(1000));
      log.shown(CameraTipTrigger.tooDark, at(2000));
      expect(
        log.sinceLastPhoto.map((e) => e.trigger),
        [CameraTipTrigger.tooDark],
      );
    });
  });
}
