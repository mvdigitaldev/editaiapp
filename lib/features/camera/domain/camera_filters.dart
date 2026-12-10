import '../../editor/filter_presets/filter_preset.dart';
import 'camera_filter_def.dart';

/// Filtros da câmera: o Fabiano cria no editor de filtros (admin) e eles
/// aparecem para todos os alunos.
const String cameraOriginalFilterId = 'camera_original';

/// "Flash retrô" (saiu da lista em dez/2026, quando os filtros passaram a
/// ser os do Fabiano). O suporte a flash forçado e acabamento de filme
/// continua no código caso volte como opção de filtro.
const String cameraFlashRetroFilterId = 'camera_flash_retro';

/// O filtro precisa do flash ligado para dar o efeito.
bool filterForcesFlash(FilterPreset? f) => f?.id == cameraFlashRetroFilterId;

/// Intensidade do "acabamento de filme" na foto (curva que segura os
/// brancos, pretos lavados e grão). Só o Flash retrô usa.
double filterFilmLook(FilterPreset? f) =>
    f?.id == cameraFlashRetroFilterId ? 1 : 0;

/// "Original" (sem filtro) — sempre o primeiro da lista.
const FilterPreset cameraOriginalFilter =
    FilterPreset(id: cameraOriginalFilterId, name: 'Original', isBundled: true);

/// Lista da câmera: "Original" + os filtros do Fabiano (tabela
/// `camera_filters`), na ordem que ele definiu.
List<FilterPreset> buildCameraFilterList(List<CameraFilterDef> defs) {
  final seen = <String>{cameraOriginalFilterId};
  return [
    cameraOriginalFilter,
    for (final d in defs)
      if (d.active && seen.add(d.id)) d.toPreset(),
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
