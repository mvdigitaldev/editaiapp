import '../../editor/filter_presets/filter_preset.dart';

/// Filtros simples da câmera, com nomes fáceis para o público do Editaí.
///
/// Depois deles vêm os presets do app (Natural, Glam, Cinema…) e os filtros
/// que o próprio usuário criou ou instalou no marketplace.
const String cameraOriginalFilterId = 'camera_original';

/// "Flash retrô": o visual das câmeras antigas com flash sempre disparando
/// (rosto bem iluminado, fundo escuro, cor quente e contraste forte).
/// Com ele escolhido, a câmera liga o flash sozinha.
const String cameraFlashRetroFilterId = 'camera_flash_retro';

/// O filtro precisa do flash ligado para dar o efeito.
bool filterForcesFlash(FilterPreset? f) => f?.id == cameraFlashRetroFilterId;

/// Intensidade do "acabamento de filme" na foto (curva que segura os
/// brancos, pretos lavados e grão). Só o Flash retrô usa.
double filterFilmLook(FilterPreset? f) =>
    f?.id == cameraFlashRetroFilterId ? 1 : 0;

const List<FilterPreset> cameraBasicFilters = [
  FilterPreset(id: cameraOriginalFilterId, name: 'Original', isBundled: true),
  FilterPreset(
    id: cameraFlashRetroFilterId,
    name: 'Flash retrô',
    isBundled: true,
    // Foto de flash de câmera antiga: rosto claro mas com cor (não estoura),
    // fundo escuro, tom quente de filme, pretos levemente lavados. O flash
    // já clareia a pessoa, então aqui a exposição desce um pouco. A curva
    // que segura os brancos e o grão entram só na foto ([filmLook]).
    tune: FilterTuneParams(
      exposure: -0.12,
      contrast: 0.12,
      temperature: 0.05,
      tint: 0.12,
      saturation: 0.06,
      blacks: -0.03,
      vignette: 0.38,
    ),
  ),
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

/// Coloca os favoritos logo depois do "Original", na ordem em que foram
/// marcados; o resto segue na ordem normal.
List<FilterPreset> orderCameraFilters(
  List<FilterPreset> filters,
  List<String> favoriteIds,
) {
  final byId = {for (final f in filters) f.id: f};
  final favs = [
    for (final id in favoriteIds)
      if (id != cameraOriginalFilterId && byId[id] != null) byId[id]!,
  ];
  final favSet = {for (final f in favs) f.id};
  return [
    for (final f in filters)
      if (f.id == cameraOriginalFilterId) f,
    ...favs,
    for (final f in filters)
      if (f.id != cameraOriginalFilterId && !favSet.contains(f.id)) f,
  ];
}
