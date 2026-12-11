import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../editor/filter_presets/filter_preset.dart';
import '../../data/camera_filters_datasource.dart';
import '../../data/camera_tips_datasource.dart';
import '../../domain/portrait_depth.dart';
import '../../domain/camera_filter_def.dart';
import '../../domain/camera_filters.dart';
import '../../domain/camera_modes.dart';
import '../../domain/camera_beauty.dart';
import '../../domain/camera_tip.dart';

final cameraTipsDataSourceProvider = Provider<CameraTipsDataSource>(
  (ref) => CameraTipsDataSource(Supabase.instance.client),
);

final cameraTipsProvider =
    FutureProvider<Map<CameraTipTrigger, CameraTip>>((ref) {
  return ref.watch(cameraTipsDataSourceProvider).fetchTips();
});

final cameraFiltersDataSourceProvider = Provider<CameraFiltersDataSource>(
  (ref) => CameraFiltersDataSource(Supabase.instance.client),
);

/// Filtros da câmera: "Original" + os filtros do Fabiano (tabela
/// `camera_filters`, criados no editor de filtros do admin).
final cameraFiltersProvider = FutureProvider<List<FilterPreset>>((ref) async {
  final defs = await ref.watch(cameraFiltersDataSourceProvider).fetchActive();
  return buildCameraFilterList(defs);
});

/// Todos os filtros (inclusive escondidos), para o editor do admin.
final adminCameraFiltersProvider =
    FutureProvider.autoDispose<List<CameraFilterDef>>((ref) {
  return ref.watch(cameraFiltersDataSourceProvider).fetchAllForAdmin();
});

/// Preferências da câmera, guardadas no aparelho.
class CameraPreferences {
  const CameraPreferences({
    this.tipsEnabled = true,
    this.voiceEnabled = true,
    this.gridEnabled = true,
    this.sharpEnabled = true,
    // 48 MP (todo o sensor principal): mais detalhe que o app Câmera (24 MP).
    this.maxResolution = true,
    this.beauty = CameraBeauty.off,
    this.beautyIntensity = CameraBeauty.defaultIntensity,
    this.lipShade = LipShade.rose,
    this.timer = CameraTimer.off,
    this.voiceShutter = false,
    this.portrait = false,
    this.portraitStrength = PortraitDepth.defaultStrength,
    this.favoriteFilters = const [],
  });

  final bool tipsEnabled;
  final bool voiceEnabled;
  final bool gridEnabled;

  /// "Nítido": clareza + nitidez nativas aplicadas na foto.
  final bool sharpEnabled;

  /// Resolução máxima do sensor (ex.: 48 MP). Arquivos maiores.
  final bool maxResolution;

  /// Pele lisa / maquiagem ao vivo.
  final CameraBeauty beauty;

  /// Barrinha "Leve — Forte" (0,15–1).
  final double beautyIntensity;
  final LipShade lipShade;

  /// Temporizador antes da foto.
  final CameraTimer timer;

  /// Tirar a foto falando "xis".
  final bool voiceShutter;

  /// Fundo desfocado atrás da pessoa.
  final bool portrait;

  /// Profundidade do retrato (0 = f/13, 1 = f/1.4).
  final double portraitStrength;

  /// Filtros favoritos (segurar no filtro), na ordem em que foram marcados.
  final List<String> favoriteFilters;

  CameraPreferences copyWith({
    bool? tipsEnabled,
    bool? voiceEnabled,
    bool? gridEnabled,
    bool? sharpEnabled,
    bool? maxResolution,
    CameraBeauty? beauty,
    double? beautyIntensity,
    LipShade? lipShade,
    CameraTimer? timer,
    bool? voiceShutter,
    bool? portrait,
    double? portraitStrength,
    List<String>? favoriteFilters,
  }) {
    return CameraPreferences(
      tipsEnabled: tipsEnabled ?? this.tipsEnabled,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      gridEnabled: gridEnabled ?? this.gridEnabled,
      sharpEnabled: sharpEnabled ?? this.sharpEnabled,
      maxResolution: maxResolution ?? this.maxResolution,
      beauty: beauty ?? this.beauty,
      beautyIntensity: beautyIntensity ?? this.beautyIntensity,
      lipShade: lipShade ?? this.lipShade,
      timer: timer ?? this.timer,
      voiceShutter: voiceShutter ?? this.voiceShutter,
      portrait: portrait ?? this.portrait,
      portraitStrength: portraitStrength ?? this.portraitStrength,
      favoriteFilters: favoriteFilters ?? this.favoriteFilters,
    );
  }
}

class CameraPreferencesNotifier extends StateNotifier<CameraPreferences> {
  CameraPreferencesNotifier() : super(const CameraPreferences()) {
    _load();
  }

  static const _tipsKey = 'camera_tips_enabled';
  // v2: a voz passou a vir ligada por padrão.
  static const _voiceKey = 'camera_voice_enabled_v2';
  static const _gridKey = 'camera_grid_enabled';
  static const _sharpKey = 'camera_sharp_enabled';
  // v2: o padrão virou 48 MP; a chave antiga guardava "desligado" de todo mundo.
  static const _maxResKey = 'camera_max_resolution_v2';
  static const _beautyKey = 'camera_beauty_level';
  static const _intensityKey = 'camera_beauty_intensity';
  static const _lipKey = 'camera_lip_shade';
  static const _timerKey = 'camera_timer';
  static const _voiceShutterKey = 'camera_voice_shutter';
  static const _portraitKey = 'camera_portrait';
  static const _portraitStrengthKey = 'camera_portrait_strength_v2';
  static const _favoritesKey = 'camera_favorite_filters';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = CameraPreferences(
        tipsEnabled: prefs.getBool(_tipsKey) ?? true,
        voiceEnabled: prefs.getBool(_voiceKey) ?? true,
        gridEnabled: prefs.getBool(_gridKey) ?? true,
        sharpEnabled: prefs.getBool(_sharpKey) ?? true,
        // Sempre na qualidade máxima (a opção saiu do menu).
        maxResolution: true,
        beauty: CameraBeauty.fromIndex(prefs.getInt(_beautyKey)),
        beautyIntensity: CameraBeauty.clampIntensity(
          prefs.getDouble(_intensityKey) ?? CameraBeauty.defaultIntensity,
        ),
        lipShade: LipShade.fromIndex(prefs.getInt(_lipKey)),
        timer: CameraTimer.fromIndex(prefs.getInt(_timerKey)),
        voiceShutter: prefs.getBool(_voiceShutterKey) ?? false,
        portrait: prefs.getBool(_portraitKey) ?? false,
        portraitStrength: (prefs.getDouble(_portraitStrengthKey) ??
                PortraitDepth.defaultStrength)
            .clamp(0.0, 1.0),
        favoriteFilters: prefs.getStringList(_favoritesKey) ?? const [],
      );
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_tipsKey, state.tipsEnabled);
      await prefs.setBool(_voiceKey, state.voiceEnabled);
      await prefs.setBool(_gridKey, state.gridEnabled);
      await prefs.setBool(_sharpKey, state.sharpEnabled);
      await prefs.setBool(_maxResKey, state.maxResolution);
      await prefs.setInt(_beautyKey, state.beauty.index);
      await prefs.setDouble(_intensityKey, state.beautyIntensity);
      await prefs.setInt(_lipKey, state.lipShade.index);
      await prefs.setInt(_timerKey, state.timer.index);
      await prefs.setBool(_voiceShutterKey, state.voiceShutter);
      await prefs.setBool(_portraitKey, state.portrait);
      await prefs.setDouble(_portraitStrengthKey, state.portraitStrength);
      await prefs.setStringList(_favoritesKey, state.favoriteFilters);
    } catch (_) {}
  }

  void toggleTips() {
    state = state.copyWith(tipsEnabled: !state.tipsEnabled);
    _save();
  }

  void toggleVoice() {
    state = state.copyWith(voiceEnabled: !state.voiceEnabled);
    _save();
  }

  void toggleSharp() {
    state = state.copyWith(sharpEnabled: !state.sharpEnabled);
    _save();
  }

  void toggleMaxResolution() {
    state = state.copyWith(maxResolution: !state.maxResolution);
    _save();
  }

  /// Botão "Beleza": liga/desliga a pele lisa.
  CameraBeauty toggleSkin() {
    state = state.copyWith(beauty: state.beauty.toggledSkin);
    _save();
    return state.beauty;
  }

  /// Botão "Maquiagem": liga/desliga batom e blush.
  CameraBeauty toggleMakeup() {
    state = state.copyWith(beauty: state.beauty.toggledMakeup);
    _save();
    return state.beauty;
  }

  /// Muda a barrinha (salva quando a pessoa solta).
  void setBeautyIntensity(double v, {bool save = true}) {
    state = state.copyWith(beautyIntensity: CameraBeauty.clampIntensity(v));
    if (save) _save();
  }

  void setLipShade(LipShade shade) {
    state = state.copyWith(lipShade: shade);
    _save();
  }

  CameraTimer cycleTimer() {
    state = state.copyWith(timer: state.timer.next);
    _save();
    return state.timer;
  }

  bool toggleVoiceShutter() {
    state = state.copyWith(voiceShutter: !state.voiceShutter);
    _save();
    return state.voiceShutter;
  }

  void setPortraitStrength(double v, {bool save = true}) {
    state = state.copyWith(portraitStrength: v.clamp(0.0, 1.0));
    if (save) _save();
  }

  bool togglePortrait() {
    state = state.copyWith(portrait: !state.portrait);
    _save();
    return state.portrait;
  }

  /// Marca/desmarca um filtro como favorito. Devolve se ficou favorito.
  bool toggleFavoriteFilter(String id) {
    final list = [...state.favoriteFilters];
    final added = !list.remove(id);
    if (added) list.add(id);
    state = state.copyWith(favoriteFilters: list);
    _save();
    return added;
  }

  void toggleGrid() {
    state = state.copyWith(gridEnabled: !state.gridEnabled);
    _save();
  }
}

final cameraPreferencesProvider =
    StateNotifierProvider<CameraPreferencesNotifier, CameraPreferences>(
  (ref) => CameraPreferencesNotifier(),
);
