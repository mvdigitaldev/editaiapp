import 'package:editaiapp/features/camera/domain/camera_filters.dart';
import 'package:editaiapp/features/camera/domain/camera_filters_bundled.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Flash retrô saiu da lista (só os filtros do Fabiano)', () {
    final list = buildCameraFilterList(bundledCameraFilters);
    expect(list[0].id, cameraOriginalFilterId);
    expect(list.any((f) => f.id == cameraFlashRetroFilterId), isFalse);
    expect(list.any(filterForcesFlash), isFalse);
  });

  test('favoritos vão logo depois do Original, na ordem marcada', () {
    final list = buildCameraFilterList(bundledCameraFilters);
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
