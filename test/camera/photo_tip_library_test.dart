import 'package:editaiapp/features/camera/domain/camera_tip.dart';
import 'package:editaiapp/features/camera/domain/photo_tip_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('81 dicas, ids únicos, todas as categorias com dicas', () {
    expect(photoTipLibrary.length, 81);
    expect(photoTipLibrary.map((t) => t.id).toSet().length, 81);
    for (final c in PhotoTipCategory.values) {
      expect(photoTipLibrary.where((t) => t.category == c), isNotEmpty,
          reason: c.name);
    }
  });

  test('dicas ao vivo apontam para dicas que existem', () {
    for (final e in liveLessonTips.entries) {
      expect(e.key.isLesson, isTrue, reason: e.key.key);
      for (final id in e.value) {
        expect(() => photoTipById(id), returnsNormally, reason: id);
      }
    }
  });

  test('rodízio: começa pela principal e não repete em seguida', () {
    final r = LessonRotation();
    final first = r.next(CameraTipTrigger.sceneSelfie)!;
    final second = r.next(CameraTipTrigger.sceneSelfie)!;
    expect(first.id, 'selfie_02');
    expect(second.id, isNot(first.id));
    expect(r.next(CameraTipTrigger.sceneFood), isNull);
  });
}
