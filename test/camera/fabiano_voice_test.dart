import 'dart:io';

import 'package:editaiapp/features/camera/domain/camera_tip.dart';
import 'package:editaiapp/features/camera/domain/fabiano_voice.dart';
import 'package:editaiapp/features/camera/domain/photo_tip_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('todas as dicas padrão têm áudio gravado', () {
    for (final tip in defaultCameraTips.values) {
      if (tip.trigger.isLesson && liveLessonTips.containsKey(tip.trigger)) {
        continue; // aulas usam as frases da biblioteca
      }
      final asset = fabianoTipAsset(tip);
      expect(asset, isNotNull, reason: tip.trigger.key);
      expect(File('assets/$asset').existsSync(), isTrue, reason: asset);
    }
  });

  test('todas as dicas da biblioteca têm áudio', () {
    for (final t in photoTipLibrary) {
      expect(fabianoLibraryAsset(t), t.asset);
      expect(File('assets/${t.asset}').existsSync(), isTrue, reason: t.id);
    }
  });

  test('aula da biblioteca fala só a frase, com a voz do Fabiano', () {
    final card =
        lessonCard(CameraTipTrigger.sceneSelfie, photoTipById('selfie_02'));
    expect(spokenTipText(card), photoTipById('selfie_02').text);
    expect(fabianoTipAsset(card), 'audios/camera/tips/selfie_02.mp3');
  });

  test('pés cortados e poluição visual usam frases já gravadas', () {
    expect(fabianoTipAsset(defaultCameraTips[CameraTipTrigger.feetCut]!),
        'audios/camera/tips/people_01.mp3');
    final clutter = lessonCard(CameraTipTrigger.visualClutter,
        LessonRotation().next(CameraTipTrigger.visualClutter)!);
    expect(clutter.title, 'Poluição visual');
    expect(fabianoTipAsset(clutter), 'audios/camera/tips/composition_03.mp3');
  });

  test('texto antigo do Supabase continua com a gravação antiga', () {
    const old = CameraTip(
      trigger: CameraTipTrigger.faceDark,
      title: 'Seu rosto está escuro',
      message: 'Vire o rosto para a janela ou para a luz.',
    );
    expect(fabianoTipAsset(old), 'audios/camera/face_dark.mp3');
  });

  test('texto editado volta para a voz do celular', () {
    const edited = CameraTip(
      trigger: CameraTipTrigger.tilted,
      title: 'Deixe o celular retinho',
      message: 'Alinhe a linha do meio com o horizonte.',
    );
    expect(fabianoTipAsset(edited), isNull);
  });

  test('espaços extras não contam como edição', () {
    const tip = CameraTip(
      trigger: CameraTipTrigger.tilted,
      title: ' Deixe o celular reto ',
      message: 'Alinhe a linha do meio  com o horizonte.',
    );
    expect(fabianoTipAsset(tip), 'audios/camera/tilted.mp3');
  });

  test('elogios, incentivos e contagem', () {
    final phrases = {
      for (final t in CameraTipTrigger.values) resolvedMessage(t),
      for (var n = 1; n <= 20; n++) encouragementFor(n),
    }..remove(null);
    for (final text in phrases) {
      final asset = fabianoPraiseAsset(text);
      expect(asset, isNotNull, reason: text);
      expect(File('assets/$asset').existsSync(), isTrue, reason: asset);
    }
    expect(fabianoPraiseAsset('Outro texto'), isNull);
    for (var n = 1; n <= 5; n++) {
      expect(File('assets/${fabianoCountAsset(n)}').existsSync(), isTrue);
    }
    expect(fabianoCountAsset(6), isNull);
  });
}
