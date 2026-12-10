import '../../editor/filter_presets/filter_preset.dart';
import 'editai_grade.dart';

/// Um filtro da câmera (linha da tabela `camera_filters`).
class CameraFilterDef {
  const CameraFilterDef({
    required this.id,
    required this.name,
    required this.grade,
    this.sortOrder = 0,
    this.active = true,
  });

  final String id;
  final String name;
  final EditaiGrade grade;
  final int sortOrder;
  final bool active;

  factory CameraFilterDef.fromRow(Map<String, dynamic> r) => CameraFilterDef(
        id: r['id'] as String,
        name: (r['name'] as String?)?.trim() ?? 'Filtro',
        grade: EditaiGrade.fromJson(
          r['params'] is Map
              ? Map<String, dynamic>.from(r['params'] as Map)
              : null,
        ),
        sortOrder: (r['sort_order'] as num?)?.toInt() ?? 0,
        active: r['active'] as bool? ?? true,
      );

  Map<String, dynamic> toRow() => {
        'id': id,
        'name': name,
        'params': grade.toJson(),
        'sort_order': sortOrder,
        'active': active,
      };

  /// Para a lista da câmera (que trabalha com [FilterPreset]).
  FilterPreset toPreset() => FilterPreset(
        id: id,
        name: name,
        isBundled: true,
        gradeParams: grade.values,
      );
}

/// Valores de um preset da câmera como [EditaiGrade].
EditaiGrade gradeOfPreset(FilterPreset? f) =>
    EditaiGrade(f?.gradeParams ?? const {});
