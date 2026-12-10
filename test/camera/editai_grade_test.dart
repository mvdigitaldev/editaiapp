import 'package:editaiapp/features/camera/domain/camera_filter_def.dart';
import 'package:editaiapp/features/camera/domain/camera_filters.dart';
import 'package:editaiapp/features/camera/domain/camera_filters_bundled.dart';
import 'package:editaiapp/features/camera/domain/editai_grade.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('44 valores na ordem combinada com shader e nativo', () {
    expect(gradeUniformOrder.length, 44);
    expect(gradeUniformOrder.toSet().length, 44);
    const g =
        EditaiGrade({'exposure': 0.5, 'hslMagentaLum': -0.3, 'grain': 0.2});
    final v = g.packed;
    expect(v[0], 0.5);
    expect(v[16], 0.2);
    expect(v[43], -0.3);
    // Toda chave da ordem (menos o espaço vazio) é um ajuste do editor.
    for (final k in gradeUniformOrder) {
      if (k == '_pad') continue;
      expect(gradeParamByKey.containsKey(k), isTrue, reason: k);
    }
    // E todo ajuste do editor chega ao shader.
    for (final p in gradeParams) {
      expect(gradeUniformOrder.contains(p.key), isTrue, reason: p.key);
    }
  });

  test('JSON: guarda só o que mudou e respeita os limites', () {
    final g = EditaiGrade.fromJson({
      'exposure': 3, // passa do limite
      'vignette': -1, // não existe vinheta negativa
      'nao_existe': 1,
      'contrast': 0.25,
    });
    expect(g['exposure'], 1);
    expect(g['vignette'], 0);
    expect(g.values.containsKey('nao_existe'), isFalse);
    expect(g.toJson(), {'exposure': 1.0, 'contrast': 0.25});
    expect(const EditaiGrade().isIdentity, isTrue);
  });

  test('lista da câmera: Original + filtros ativos do Fabiano', () {
    final list = buildCameraFilterList([
      ...bundledCameraFilters,
      const CameraFilterDef(
          id: 'x', name: 'Escondido', grade: EditaiGrade(), active: false),
    ]);
    expect(list.first.id, cameraOriginalFilterId);
    expect(list.length, bundledCameraFilters.length + 1);
    expect(list.any((f) => f.name == 'Escondido'), isFalse);
    expect(gradeOfPreset(list[1]).isIdentity, isFalse);
  });

  test('filtros de fábrica têm nome e ajustes', () {
    expect(bundledCameraFilters.length, greaterThanOrEqualTo(10));
    for (final f in bundledCameraFilters) {
      expect(f.name.trim(), isNotEmpty);
      expect(f.grade.isIdentity, isFalse, reason: f.name);
    }
  });
}
