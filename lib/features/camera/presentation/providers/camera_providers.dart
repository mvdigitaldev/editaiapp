import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../editor/filter_presets/filter_preset.dart';
import '../../../editor/filter_presets/filter_presets_provider.dart';
import '../../data/camera_tips_datasource.dart';
import '../../domain/camera_filters.dart';
import '../../domain/camera_beauty.dart';
import '../../domain/camera_tip.dart';

final cameraTipsDataSourceProvider = Provider<CameraTipsDataSource>(
  (ref) => CameraTipsDataSource(Supabase.instance.client),
);

final cameraTipsProvider =
    FutureProvider<Map<CameraTipTrigger, CameraTip>>((ref) {
  return ref.watch(cameraTipsDataSourceProvider).fetchTips();
});

/// Filtros básicos da câmera + presets do app + filtros do usuário.
final cameraFiltersProvider = FutureProvider<List<FilterPreset>>((ref) async {
  List<FilterPreset> appPresets;
  try {
    appPresets = await ref.watch(filterPresetsProvider.future);
  } catch (_) {
    appPresets = const [];
  }
  return buildCameraFilterList(appPresets);
});

/// Preferências da câmera, guardadas no aparelho.
class CameraPreferences {
  const CameraPreferences({
    this.tipsEnabled = true,
    this.voiceEnabled = true,
    this.gridEnabled = true,
    this.sharpEnabled = true,
    this.maxResolution = false,
    this.beauty = CameraBeauty.off,
    this.beautyIntensity = CameraBeauty.defaultIntensity,
    this.lipShade = LipShade.rose,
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

  CameraPreferences copyWith({
    bool? tipsEnabled,
    bool? voiceEnabled,
    bool? gridEnabled,
    bool? sharpEnabled,
    bool? maxResolution,
    CameraBeauty? beauty,
    double? beautyIntensity,
    LipShade? lipShade,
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
  static const _maxResKey = 'camera_max_resolution';
  static const _beautyKey = 'camera_beauty_level';
  static const _intensityKey = 'camera_beauty_intensity';
  static const _lipKey = 'camera_lip_shade';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = CameraPreferences(
        tipsEnabled: prefs.getBool(_tipsKey) ?? true,
        voiceEnabled: prefs.getBool(_voiceKey) ?? true,
        gridEnabled: prefs.getBool(_gridKey) ?? true,
        sharpEnabled: prefs.getBool(_sharpKey) ?? true,
        maxResolution: prefs.getBool(_maxResKey) ?? false,
        beauty: CameraBeauty.fromIndex(prefs.getInt(_beautyKey)),
        beautyIntensity: CameraBeauty.clampIntensity(
          prefs.getDouble(_intensityKey) ?? CameraBeauty.defaultIntensity,
        ),
        lipShade: LipShade.fromIndex(prefs.getInt(_lipKey)),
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

  /// Próximo nível: sem retoque → pele lisa → pele + maquiagem.
  CameraBeauty cycleBeauty() {
    state = state.copyWith(beauty: state.beauty.next);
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

  void toggleGrid() {
    state = state.copyWith(gridEnabled: !state.gridEnabled);
    _save();
  }
}

final cameraPreferencesProvider =
    StateNotifierProvider<CameraPreferencesNotifier, CameraPreferences>(
  (ref) => CameraPreferencesNotifier(),
);
