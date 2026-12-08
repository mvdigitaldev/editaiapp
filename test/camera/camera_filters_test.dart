import 'package:editaiapp/features/camera/domain/camera_filters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Flash retrô aparece logo depois do Original e força o flash', () {
    final list = buildCameraFilterList(const []);
    expect(list[0].id, cameraOriginalFilterId);
    expect(list[1].id, cameraFlashRetroFilterId);
    expect(filterForcesFlash(list[1]), isTrue);
    expect(list[1].tune.vignette, greaterThan(0));
    expect(filterForcesFlash(list[0]), isFalse);
    expect(filterForcesFlash(null), isFalse);
  });

  test('favoritos vão logo depois do Original, na ordem marcada', () {
    final list = buildCameraFilterList(const []);
    final a = list[3].id;
    final b = list[1].id;
    final ordered = orderCameraFilters(list, [a, 'nao_existe', b]);
    expect(ordered.length, list.length);
    expect(ordered[0].id, cameraOriginalFilterId);
    expect(ordered[1].id, a);
    expect(ordered[2].id, b);
    expect(ordered.map((f) => f.id).toSet(), list.map((f) => f.id).toSet());
    // O Original nunca sai do começo.
    expect(
      orderCameraFilters(list, [cameraOriginalFilterId])[0].id,
      cameraOriginalFilterId,
    );
  });
}
