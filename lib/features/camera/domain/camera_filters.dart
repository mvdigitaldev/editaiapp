import '../../editor/filter_presets/filter_preset.dart';

/// Filtros simples da câmera, com nomes fáceis para o público do Editaí.
///
/// Depois deles vêm os presets do app (Natural, Glam, Cinema…) e os filtros
/// que o próprio usuário criou ou instalou no marketplace.
const String cameraOriginalFilterId = 'camera_original';

const List<FilterPreset> cameraBasicFilters = [
  FilterPreset(id: cameraOriginalFilterId, name: 'Original', isBundled: true),
  FilterPreset(
    id: 'camera_quente',
    name: 'Quente',
    isBundled: true,
    tune: FilterTuneParams(temperature: 0.35, saturation: 0.08, contrast: 0.05),
  ),
  FilterPreset(
    id: 'camera_frio',
    name: 'Frio',
    isBundled: true,
    tune: FilterTuneParams(temperature: -0.35, contrast: 0.05),
  ),
  FilterPreset(
    id: 'camera_vivo',
    name: 'Cores vivas',
    isBundled: true,
    tune: FilterTuneParams(vibrance: 0.35, saturation: 0.15, contrast: 0.1),
  ),
  FilterPreset(
    id: 'camera_pb',
    name: 'Preto e branco',
    isBundled: true,
    tune: FilterTuneParams(saturation: -1, contrast: 0.15),
  ),
  FilterPreset(
    id: 'camera_suave',
    name: 'Suave',
    isBundled: true,
    tune: FilterTuneParams(fade: 0.12, contrast: -0.08, brightness: 0.04),
  ),
];

/// Junta os filtros básicos com os presets do app, sem repetir.
List<FilterPreset> buildCameraFilterList(List<FilterPreset> appPresets) {
  final seen = <String>{};
  return [
    for (final p in [...cameraBasicFilters, ...appPresets])
      if (p.id == cameraOriginalFilterId || p.hasAdvancedGrade)
        if (seen.add(p.id)) p,
  ];
}
