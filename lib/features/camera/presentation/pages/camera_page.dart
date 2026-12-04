import 'dart:async';
import 'dart:io';

import 'package:beauty_mediapipe/beauty_mediapipe.dart';
import 'package:editai_camera/editai_camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/voice_prompt_service.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../../editor/filter_presets/filter_grade_engine.dart';
import '../../../editor/filter_presets/filter_grade_provider.dart';
import '../../../editor/filter_presets/filter_preset.dart';
import '../../domain/camera_beauty.dart';
import '../../domain/camera_filters.dart';
import '../../domain/camera_modes.dart';
import '../../domain/camera_tip.dart';
import '../../domain/scene_kind.dart';
import '../../domain/scene_signals.dart';
import '../../domain/tip_engine.dart';
import '../../domain/tip_log.dart';
import '../providers/camera_providers.dart';
import '../widgets/camera_filter_carousel.dart';
import '../widgets/camera_overlays.dart';
import '../widgets/camera_tip_card.dart';
import '../widgets/camera_tips_sheet.dart';
import 'camera_result_page.dart';

/// Argumentos da rota `/camera`.
class CameraPageArgs {
  const CameraPageArgs({this.returnPhotoPath = false});

  /// Quando `true` (ex.: aberta pelo editor manual), a câmera devolve o
  /// caminho da foto com `Navigator.pop(path)` em vez de abrir as ações.
  final bool returnPhotoPath;
}

/// Câmera do Editaí: nível, dicas na hora, filtros ao vivo e foto em
/// qualidade máxima pelo plugin nativo `editai_camera`.
class CameraPage extends ConsumerStatefulWidget {
  const CameraPage({super.key, this.args = const CameraPageArgs()});

  final CameraPageArgs args;

  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

enum _CameraStatus { loading, ready, noCamera, denied, error }

class _CameraPageState extends ConsumerState<CameraPage>
    with WidgetsBindingObserver {
  EditaiCameraPreview? _preview;
  _CameraStatus _status = _CameraStatus.loading;
  bool _front = false;
  bool _hasFront = false;
  bool _opening = false;

  EditaiFlashMode _flash = EditaiFlashMode.off;
  double _zoom = 1;
  Offset? _focusPoint;
  Timer? _focusTimer;

  int _filterIndex = 0;
  String? _filterToast;
  Timer? _filterToastTimer;

  /// Barrinha de intensidade + cores de batom (some sozinha).
  bool _beautyPanel = false;
  Timer? _beautyPanelTimer;

  bool _capturing = false;

  // Sensores e análise.
  final _tipEngine = TipEngine();
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<EditaiFrameStats>? _statsSub;
  StreamSubscription<EditaiSceneInfo>? _sceneSub;
  EditaiSceneInfo? _scene;
  DateTime? _sceneAt;
  double _gx = 0, _gy = 9.8, _gz = 0;
  double _shake = 0;
  EditaiFrameStats? _luma;
  Timer? _tickTimer;
  CameraTipTrigger? _shownTip;
  bool _wasLevel = false;

  final _tts = FlutterTts();

  // Histórico de dicas, elogio quando acerta e modo diagnóstico.
  final _tipLog = TipLog();
  int _newTips = 0;
  String? _praise;
  Timer? _praiseTimer;
  bool _debug = false;
  String? _faceModelPath;

  // Temporizador e "diga xis".
  int? _countdown;
  Timer? _countdownTimer;
  final _voice = VoicePromptService();
  Timer? _voiceTimer;
  bool _voiceStarting = false;
  List<FilterPreset> _filters = const [];

  double? get _tilt => tiltFromGravity(_gx, _gy, _gz);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A tela da câmera fica em retrato (como o app Câmera do iPhone). A foto
    // tirada com o celular deitado sai em pé: o plugin gira os pixels.
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _statsSub = EditaiCamera.frameStats.listen((s) => _luma = s);
    _sceneSub = EditaiCamera.scene.listen((s) {
      _scene = s;
      _sceneAt = DateTime.now();
    });
    _startSensors();
    _setupVoice();
    _boot();
    _tickTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _tick(),
    );
    // Mantém o microfone ouvindo o "xis" (o reconhecedor para sozinho
    // depois de um silêncio).
    _voiceTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => _keepListening(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    _focusTimer?.cancel();
    _filterToastTimer?.cancel();
    _beautyPanelTimer?.cancel();
    _countdownTimer?.cancel();
    _voiceTimer?.cancel();
    _voice.dispose();
    _praiseTimer?.cancel();
    _accelSub?.cancel();
    _gyroSub?.cancel();
    _statsSub?.cancel();
    _sceneSub?.cancel();
    _tts.stop();
    EditaiCamera.close();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_preview != null) {
        EditaiCamera.close();
        setState(() {
          _preview = null;
          _status = _CameraStatus.loading;
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        _preview == null &&
        _status != _CameraStatus.noCamera) {
      _open();
    }
  }

  // ------------------------------------------------------------- voz

  Future<void> _setupVoice() async {
    try {
      // Toca mesmo com o iPhone no modo silencioso.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
        IosTextToSpeechAudioMode.voicePrompt,
      );
      await _tts.setLanguage('pt-BR');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1);
    } catch (_) {}
  }

  void _speak(CameraTip tip) {
    _tts.stop();
    _tts.speak('${tip.title}. ${tip.message}');
  }

  // ----------------------------------------------------------- câmera

  Future<void> _boot() async {
    try {
      final cams = await EditaiCamera.availableCameras();
      _hasFront = cams.front;
      if (!cams.back && !cams.front) {
        if (mounted) setState(() => _status = _CameraStatus.noCamera);
        return;
      }
      if (!cams.back) _front = true;
    } catch (_) {}
    await _open();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final prefs = ref.read(cameraPreferencesProvider);
    try {
      // Modelo de rosto do MediaPipe (olhos fechados no iOS).
      if (_faceModelPath == null) {
        try {
          _faceModelPath = await MediapipeModelLoader.ensureFaceModelOnDisk();
        } catch (_) {}
      }
      final preview = await EditaiCamera.open(
        front: _front,
        maxResolution: prefs.maxResolution,
        faceModelPath: _faceModelPath,
      );
      await EditaiCamera.setFlash(_flash);
      await _sendBeauty(prefs);
      try {
        await EditaiCamera.setPortrait(prefs.portrait);
      } catch (_) {}
      if (!mounted) {
        await EditaiCamera.close();
        return;
      }
      _tipEngine.reset();
      setState(() {
        _preview = preview;
        _zoom = 1;
        _luma = null;
        _status = _CameraStatus.ready;
      });
    } on EditaiCameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _status = switch (e.code) {
          'permission_denied' => _CameraStatus.denied,
          'no_camera' => _CameraStatus.noCamera,
          _ => _CameraStatus.error,
        };
      });
    } finally {
      _opening = false;
    }
  }

  // ---------------------------------------------------------- sensores

  void _startSensors() {
    _accelSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).listen((e) {
      // Filtro passa-baixa: pega só a gravidade, ignora os trancos.
      const a = 0.15;
      _gx = _gx + a * (e.x - _gx);
      _gy = _gy + a * (e.y - _gy);
      _gz = _gz + a * (e.z - _gz);
    }, onError: (_) {});

    _gyroSub = gyroscopeEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).listen((e) {
      final mag = (e.x.abs() + e.y.abs() + e.z.abs());
      _shake = _shake + 0.1 * (mag - _shake);
    }, onError: (_) {});
  }

  void _tick() {
    if (!mounted || _status != _CameraStatus.ready) return;
    final prefs = ref.read(cameraPreferencesProvider);
    final tilt = _tilt;

    // Retorno positivo: vibra quando o celular fica reto.
    final isLevel = tilt != null && tilt.abs() <= _tipEngine.tiltOkDegrees;
    if (isLevel && !_wasLevel) HapticFeedback.selectionClick();
    _wasLevel = isLevel;

    // Cena "velha" (mais de 3s sem análise) não vale.
    final sceneAt = _sceneAt;
    final scene = (sceneAt != null &&
            DateTime.now().difference(sceneAt) < const Duration(seconds: 3))
        ? _scene
        : null;
    final sceneKind = scene == null
        ? null
        : classifyScene(
            labels: scene.labels,
            faces: scene.faces,
            faceArea: scene.faceArea,
            isFrontCamera: _front,
          );

    CameraTipTrigger? next;
    if (prefs.tipsEnabled && !_capturing) {
      next = _tipEngine.update(
        SceneSignals(
          tiltDegrees: tilt,
          meanLuma: _luma?.mean,
          centerLuma: _luma?.center,
          edgeLuma: _luma?.edge,
          shakiness: _shake,
          isFrontCamera: _front,
          scene: sceneKind,
          eyesClosed: scene?.eyesClosed ?? false,
          horizonDegrees: scene?.horizonDegrees,
        ),
        DateTime.now(),
      );
    }

    final previous = _shownTip;
    final resolved = _tipEngine.takeResolved();
    if (next != previous) {
      if (previous != null) {
        if (resolved == previous) {
          _tipLog.resolved(previous);
          _showPraise(previous);
        } else if (previous.isLesson) {
          _tipLog.seen(previous);
        }
      }
      if (next != null) {
        _tipLog.shown(next, DateTime.now());
        _newTips++;
        if (prefs.voiceEnabled) _speak(_tipFor(next));
      }
    }
    _lastSceneKind = sceneKind;
    setState(() => _shownTip = next);
  }

  SceneKind? _lastSceneKind;

  /// "✓ Isso! Celular reto" por um instante quando a pessoa acerta.
  void _showPraise(CameraTipTrigger t) {
    final text = resolvedMessage(t);
    if (text == null) return;
    HapticFeedback.lightImpact();
    _praise = text;
    _praiseTimer?.cancel();
    _praiseTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _praise = null);
    });
  }

  void _openTips() {
    setState(() => _newTips = 0);
    showCameraTipsSheet(context, entries: _tipLog.entries);
  }

  CameraTip _tipFor(CameraTipTrigger t) {
    final tips = ref.read(cameraTipsProvider).valueOrNull;
    return tips?[t] ?? defaultCameraTips[t]!;
  }

  /// Como a pessoa segura o celular (graus, anti-horário).
  int _deviceRotation() {
    final x = _gx, y = _gy;
    if (x.abs() < 4 && y.abs() < 4) return 0; // apontado p/ mesa ou teto
    if (y.abs() >= x.abs()) return y >= 0 ? 0 : 180;
    return x > 0 ? 90 : 270;
  }

  // ------------------------------------------------------------- ações

  void _onTapPreview(TapUpDetails d, BoxConstraints box) {
    if (_preview == null) return;
    final x = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final y = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    setState(() => _focusPoint = d.localPosition);
    _focusTimer?.cancel();
    _focusTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _focusPoint = null);
    });
    EditaiCamera.setFocusPoint(x, y).catchError((_) {});
  }

  void _selectFilter(int index, List<FilterPreset> filters) {
    if (index < 0 || index >= filters.length || index == _filterIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _filterIndex = index);
    _showToast(filters[index].name);
  }

  void _showToast(String text, {int ms = 900}) {
    setState(() => _filterToast = text);
    _filterToastTimer?.cancel();
    _filterToastTimer = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _filterToast = null);
    });
  }

  Future<void> _sendBeauty(CameraPreferences prefs) async {
    final b = prefs.beauty;
    final lip = prefs.lipShade;
    try {
      await EditaiCamera.setBeauty(
        smooth: b.smoothFor(prefs.beautyIntensity),
        makeup: b.makeupFor(prefs.beautyIntensity),
        lipColor: (r: lip.r, g: lip.g, b: lip.b),
      );
    } catch (_) {}
  }

  /// Botão "Beleza": sem retoque → pele lisa → pele + maquiagem.
  void _cycleBeauty() {
    HapticFeedback.selectionClick();
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    final next = notifier.cycleBeauty();
    _sendBeauty(ref.read(cameraPreferencesProvider));
    final live = _preview?.liveBeauty ?? false;
    _showToast(
      next.isOn && !live ? '${next.label}\n(aparece na foto)' : next.label,
      ms: 1400,
    );
    if (next.isOn) {
      _keepBeautyPanel();
    } else {
      _beautyPanelTimer?.cancel();
      setState(() => _beautyPanel = false);
    }
  }

  /// Mostra a barrinha e esconde depois de alguns segundos parada.
  void _keepBeautyPanel() {
    _beautyPanelTimer?.cancel();
    if (!_beautyPanel) setState(() => _beautyPanel = true);
    _beautyPanelTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _beautyPanel = false);
    });
  }

  void _onIntensity(double v, {bool done = false}) {
    ref
        .read(cameraPreferencesProvider.notifier)
        .setBeautyIntensity(v, save: done);
    _sendBeauty(ref.read(cameraPreferencesProvider));
    _keepBeautyPanel();
  }

  void _onLipShade(LipShade shade) {
    HapticFeedback.selectionClick();
    ref.read(cameraPreferencesProvider.notifier).setLipShade(shade);
    _sendBeauty(ref.read(cameraPreferencesProvider));
    _keepBeautyPanel();
  }

  // ------------------------------------------- temporizador / voz / retrato

  void _onShutterPressed() {
    if (_countdown != null) {
      _cancelCountdown();
      return;
    }
    final seconds = ref.read(cameraPreferencesProvider).timer.seconds;
    if (seconds == 0) {
      _capture(_filters);
      return;
    }
    _countdownTimer?.cancel();
    setState(() => _countdown = seconds);
    _announceCount(seconds);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      final left = (_countdown ?? 1) - 1;
      if (left <= 0) {
        t.cancel();
        setState(() => _countdown = null);
        _capture(_filters);
      } else {
        setState(() => _countdown = left);
        _announceCount(left);
      }
    });
  }

  void _announceCount(int n) {
    HapticFeedback.selectionClick();
    SystemSound.play(SystemSoundType.click);
    final prefs = ref.read(cameraPreferencesProvider);
    if (prefs.voiceEnabled && n <= 5) {
      _tts.stop();
      _tts.speak('$n');
    }
  }

  void _cancelCountdown() {
    _countdownTimer?.cancel();
    setState(() => _countdown = null);
    _showToast('Cancelado');
  }

  void _cycleTimer() {
    HapticFeedback.selectionClick();
    final t = ref.read(cameraPreferencesProvider.notifier).cycleTimer();
    _showToast(t == CameraTimer.off ? 'Temporizador desligado' : t.label);
  }

  Future<void> _toggleVoiceShutter() async {
    HapticFeedback.selectionClick();
    final on =
        ref.read(cameraPreferencesProvider.notifier).toggleVoiceShutter();
    if (!on) {
      await _voice.cancelListening();
      _showToast('Foto por voz desligada');
      return;
    }
    _showToast('Diga "XIS" para tirar a foto', ms: 1800);
    final ok = await _voice.ensureInitialized(force: true);
    if (!ok && mounted) {
      ref.read(cameraPreferencesProvider.notifier).toggleVoiceShutter();
      _showToast('Não deu para usar o microfone', ms: 1800);
      return;
    }
    _keepListening();
  }

  /// Liga o microfone quando faz sentido; desliga durante a foto.
  void _keepListening() {
    if (!mounted) return;
    final prefs = ref.read(cameraPreferencesProvider);
    final route = ModalRoute.of(context);
    final canListen = prefs.voiceShutter &&
        _status == _CameraStatus.ready &&
        !_capturing &&
        _countdown == null &&
        (route?.isCurrent ?? true);
    if (!canListen) {
      if (_voice.isListening) _voice.cancelListening();
      return;
    }
    if (_voice.isListening || _voiceStarting) return;
    _voiceStarting = true;
    _voice.startListening(
      onResult: (words, _) {
        if (!isShutterWord(words) || _capturing) return;
        _voice.cancelListening();
        _countdownTimer?.cancel();
        if (_countdown != null) setState(() => _countdown = null);
        _capture(_filters);
      },
    ).whenComplete(() => _voiceStarting = false);
  }

  void _togglePortrait() {
    HapticFeedback.selectionClick();
    final on = ref.read(cameraPreferencesProvider.notifier).togglePortrait();
    EditaiCamera.setPortrait(on).catchError((_) {});
    final live = _preview?.liveBeauty ?? false;
    _showToast(
      on
          ? (live
              ? 'Retrato: fundo desfocado'
              : 'Retrato: fundo desfocado\n(aparece na foto)')
          : 'Retrato desligado',
      ms: 1500,
    );
  }

  Future<void> _toggleFlash() async {
    final next = switch (_flash) {
      EditaiFlashMode.off => EditaiFlashMode.auto,
      EditaiFlashMode.auto => EditaiFlashMode.on,
      EditaiFlashMode.on => EditaiFlashMode.off,
    };
    setState(() => _flash = next);
    await EditaiCamera.setFlash(next).catchError((_) {});
  }

  Future<void> _setZoom(double zoom) async {
    final p = _preview;
    if (p == null) return;
    final z = zoom.clamp(p.minZoom, p.maxZoom);
    HapticFeedback.selectionClick();
    setState(() => _zoom = z);
    await EditaiCamera.setZoom(z).catchError((_) {});
  }

  Future<void> _switchCamera() async {
    if (!_hasFront || _capturing || _opening) return;
    setState(() {
      _front = !_front;
      _preview = null;
      _status = _CameraStatus.loading;
    });
    await EditaiCamera.close();
    await _open();
  }

  Future<void> _reopenWithNewQuality() async {
    setState(() {
      _preview = null;
      _status = _CameraStatus.loading;
    });
    await EditaiCamera.close();
    await _open();
  }

  Future<void> _capture(List<FilterPreset> filters) async {
    if (_preview == null || _capturing) return;
    final prefs = ref.read(cameraPreferencesProvider);
    final photoTips = _tipLog.sinceLastPhoto;
    _tipLog.markPhoto(DateTime.now());
    setState(() => _capturing = true);
    HapticFeedback.mediumImpact();

    String? outputPath;
    EditaiAesthetics? aesthetics;
    try {
      final photo = await EditaiCamera.takePicture(
        deviceRotation: _deviceRotation(),
        clarity: prefs.sharpEnabled ? 0.6 : 0,
      );
      outputPath = photo.path;
      aesthetics = photo.aesthetics;

      final filter = filters.isEmpty ? null : filters[_filterIndex];
      if (filter != null && filter.hasAdvancedGrade) {
        final FilterGradeEngine engine = ref.read(filterGradeEngineProvider);
        final bytes = await engine.applyPresetToJpeg(
          jpegBytes: await File(photo.path).readAsBytes(),
          preset: filter,
          quality: 95,
        );
        await File(photo.path).writeAsBytes(bytes, flush: true);
      }
    } catch (_) {
      outputPath = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não deu para tirar a foto. Tente de novo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }

    if (!mounted || outputPath == null) return;

    final used = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CameraResultPage(
          imagePath: outputPath!,
          useMode: widget.args.returnPhotoPath,
          aestheticsScore:
              aesthetics?.isUtility == true ? null : aesthetics?.score,
          tips: photoTips,
        ),
      ),
    );

    if (!mounted) return;
    if (used == true && widget.args.returnPhotoPath) {
      Navigator.of(context).pop(outputPath);
      return;
    }
    _tipEngine.reset();
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(cameraFiltersProvider).valueOrNull ??
        buildCameraFilterList(const []);
    if (_filterIndex >= filters.length) _filterIndex = 0;
    _filters = filters;
    final prefs = ref.watch(cameraPreferencesProvider);
    // Carrega os textos do Supabase cedo.
    ref.watch(cameraTipsProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(
                flash: _flash,
                showFlash: _preview?.hasFlash ?? false,
                prefs: prefs,
                megapixels: _preview?.photoMegapixels,
                newTips: _newTips,
                onTips: _openTips,
                onTipsLongPress: () => setState(() => _debug = !_debug),
                onClose: () => Navigator.of(context).maybePop(),
                onFlash: _toggleFlash,
                onQualityChanged: _reopenWithNewQuality,
              ),
              Expanded(child: _buildPreviewArea(filters, prefs)),
              const SizedBox(height: 8),
              _ModeRow(
                prefs: prefs,
                listening: prefs.voiceShutter && _voice.isListening,
                onTimer: _cycleTimer,
                onVoice: _toggleVoiceShutter,
                onPortrait: _togglePortrait,
              ),
              const SizedBox(height: 6),
              CameraFilterCarousel(
                filters: filters,
                selectedIndex: _filterIndex,
                onSelected: (i) => _selectFilter(i, filters),
              ),
              const SizedBox(height: 8),
              _BottomControls(
                capturing: _capturing,
                enabled: _status == _CameraStatus.ready,
                canSwitch: _hasFront,
                sharpEnabled: prefs.sharpEnabled,
                onSharp:
                    ref.read(cameraPreferencesProvider.notifier).toggleSharp,
                counting: _countdown != null,
                onShutter: _onShutterPressed,
                onSwitch: _switchCamera,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewArea(
      List<FilterPreset> filters, CameraPreferences prefs) {
    switch (_status) {
      case _CameraStatus.loading:
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      case _CameraStatus.noCamera:
        return const _CameraMessage(
          icon: Icons.no_photography_outlined,
          title: 'Câmera não encontrada',
          message: 'Este aparelho não tem câmera disponível.',
        );
      case _CameraStatus.denied:
        return _CameraMessage(
          icon: Icons.lock_outline_rounded,
          title: 'Precisamos da sua câmera',
          message:
              'Para tirar fotos, permita o acesso à câmera nos Ajustes do celular.',
          actionLabel: 'Abrir Ajustes',
          onAction: () => launchUrl(Uri.parse('app-settings:')),
        );
      case _CameraStatus.error:
        return _CameraMessage(
          icon: Icons.error_outline_rounded,
          title: 'A câmera não abriu',
          message: 'Feche e abra a câmera de novo.',
          actionLabel: 'Tentar de novo',
          onAction: _open,
        );
      case _CameraStatus.ready:
        break;
    }

    final preview = _preview!;
    final filter = filters.isEmpty ? null : filters[_filterIndex];
    final tilt = _tilt;
    final isLevel = tilt != null && tilt.abs() <= _tipEngine.tiltOkDegrees;
    final tip = _shownTip == null ? null : _tipFor(_shownTip!);

    return Center(
      child: AspectRatio(
        aspectRatio: preview.aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: LayoutBuilder(
            builder: (context, box) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTapPreview(d, box),
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -200) _selectFilter(_filterIndex + 1, filters);
                  if (v > 200) _selectFilter(_filterIndex - 1, filters);
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColorFiltered(
                      colorFilter: ColorFilter.matrix(
                        filterTuneToMergedColorMatrix(
                          filter?.tune ?? const FilterTuneParams(),
                        ),
                      ),
                      child: EditaiCameraView(preview: preview),
                    ),
                    if (prefs.gridEnabled) const ThirdsGrid(),
                    LevelIndicator(
                      tiltDegrees: tilt,
                      rollDegrees: rollFromGravity(_gx, _gy),
                      isLevel: isLevel,
                    ),
                    if (_focusPoint != null) FocusRing(position: _focusPoint!),
                    if (_filterToast != null)
                      Center(
                        child: IgnorePointer(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 140),
                            child: Text(
                              _filterToast!,
                              textAlign: TextAlign.center,
                              style: BrandVisual.title(
                                size: 30,
                                color: Colors.white,
                              ).copyWith(
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 12,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: tip == null
                            ? const SizedBox.shrink()
                            : CameraTipCard(
                                key: ValueKey(tip.trigger),
                                tip: tip,
                                onClose: () {
                                  _tipLog.closed(tip.trigger);
                                  _tipEngine.dismiss(DateTime.now());
                                  _tts.stop();
                                  setState(() => _shownTip = null);
                                },
                              ),
                      ),
                    ),
                    Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _ZoomToggle(
                          zoom: _zoom,
                          levels: [
                            if (preview.minZoom <= 0.6) 0.5,
                            1,
                            if (preview.maxZoom >= 2) 2,
                            if (preview.maxZoom >= 5) 5,
                          ],
                          onChanged: _setZoom,
                        ),
                      ),
                    ),
                    if (_beautyPanel && prefs.beauty.isOn)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 84,
                        child: _BeautyPanel(
                          prefs: prefs,
                          onIntensity: (v) => _onIntensity(v),
                          onIntensityEnd: (v) => _onIntensity(v, done: true),
                          onLipShade: _onLipShade,
                        ),
                      ),
                    Positioned(
                      right: 10,
                      bottom: 8,
                      child: _BeautyButton(
                        beauty: prefs.beauty,
                        onTap: _cycleBeauty,
                      ),
                    ),
                    if (_praise != null && tip == null)
                      Positioned(
                        top: 16,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Semantics(
                            liveRegion: true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Text(
                                '✓ $_praise',
                                style: BrandVisual.title(
                                  size: 19,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_debug)
                      Positioned(
                        left: 8,
                        bottom: 70,
                        child: _DebugPanel(
                          scene: _scene,
                          kind: _lastSceneKind,
                          luma: _luma,
                          tilt: tilt,
                          shake: _shake,
                        ),
                      ),
                    if (_countdown != null)
                      IgnorePointer(
                        child: Center(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              '$_countdown',
                              style: BrandVisual.title(
                                size: 140,
                                color: Colors.white,
                              ).copyWith(
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_capturing)
                      Container(
                        color: Colors.black.withValues(alpha: 0.35),
                        alignment: Alignment.center,
                        child: Text(
                          prefs.sharpEnabled
                              ? 'Deixando a foto nítida…'
                              : 'Salvando a foto…',
                          style: BrandVisual.text(
                            size: 18,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- widgets

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.flash,
    required this.showFlash,
    required this.prefs,
    required this.megapixels,
    required this.newTips,
    required this.onTips,
    required this.onTipsLongPress,
    required this.onClose,
    required this.onFlash,
    required this.onQualityChanged,
  });

  final EditaiFlashMode flash;
  final bool showFlash;
  final CameraPreferences prefs;
  final double? megapixels;
  final int newTips;
  final VoidCallback onTips;
  final VoidCallback onTipsLongPress;
  final VoidCallback onClose;
  final VoidCallback onFlash;
  final VoidCallback onQualityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (flashIcon, flashLabel) = switch (flash) {
      EditaiFlashMode.auto => (Icons.flash_auto_rounded, 'Flash automático'),
      EditaiFlashMode.on => (Icons.flash_on_rounded, 'Flash ligado'),
      EditaiFlashMode.off => (Icons.flash_off_rounded, 'Flash desligado'),
    };
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    final mp = megapixels;

    return SizedBox(
      height: 60,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Fechar câmera',
            onPressed: onClose,
            iconSize: 30,
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
          if (showFlash)
            IconButton(
              tooltip: flashLabel,
              onPressed: onFlash,
              iconSize: 28,
              icon: Icon(flashIcon, color: Colors.white),
            ),
          if (mp != null)
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white54),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${mp.round()} MP',
                style: BrandVisual.text(
                  size: 13,
                  weight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          const Spacer(),
          // "Dicas": abre a aba com as dicas que apareceram.
          // Segurar o botão liga o modo diagnóstico (o que a IA está vendo).
          GestureDetector(
            onLongPress: onTipsLongPress,
            child: Badge(
              isLabelVisible: newTips > 0,
              label: Text('$newTips'),
              backgroundColor: const Color(0xFFEF4444),
              offset: const Offset(-4, 4),
              child: TextButton.icon(
                onPressed: onTips,
                style: TextButton.styleFrom(
                  foregroundColor: prefs.tipsEnabled
                      ? const Color(0xFFFFC83D)
                      : Colors.white70,
                  minimumSize: const Size(48, 48),
                ),
                icon: Icon(
                  prefs.tipsEnabled
                      ? Icons.lightbulb_rounded
                      : Icons.lightbulb_outline_rounded,
                ),
                label: Text(
                  'Dicas',
                  style: BrandVisual.text(
                    size: 15,
                    weight: FontWeight.w700,
                    color: prefs.tipsEnabled
                        ? const Color(0xFFFFC83D)
                        : Colors.white70,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: prefs.voiceEnabled
                ? 'Desligar a voz das dicas'
                : 'Ligar a voz das dicas',
            onPressed: notifier.toggleVoice,
            iconSize: 28,
            icon: Icon(
              prefs.voiceEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              color:
                  prefs.voiceEnabled ? const Color(0xFFFFC83D) : Colors.white70,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opções da câmera',
            iconSize: 28,
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onSelected: (v) {
              if (v == 'grid') notifier.toggleGrid();
              if (v == 'maxres') {
                notifier.toggleMaxResolution();
                onQualityChanged();
              }
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'grid',
                checked: prefs.gridEnabled,
                child: const Text('Mostrar grade'),
              ),
              CheckedPopupMenuItem(
                value: 'maxres',
                checked: prefs.maxResolution,
                child: const Text('Qualidade máxima (arquivos maiores)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.capturing,
    required this.enabled,
    required this.canSwitch,
    required this.sharpEnabled,
    required this.counting,
    required this.onSharp,
    required this.onShutter,
    required this.onSwitch,
  });

  final bool capturing;
  final bool enabled;
  final bool canSwitch;
  final bool sharpEnabled;

  /// Contagem do temporizador em andamento (o botão vira "cancelar").
  final bool counting;
  final VoidCallback onSharp;
  final VoidCallback onShutter;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final sharpColor = sharpEnabled ? const Color(0xFFFFC83D) : Colors.white70;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // "Nítido": clareza + nitidez nativas, ligado por padrão.
        Semantics(
          button: true,
          toggled: sharpEnabled,
          label: sharpEnabled ? 'Modo nítido ligado' : 'Modo nítido desligado',
          child: GestureDetector(
            onTap: onSharp,
            child: SizedBox(
              width: 72,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.12),
                      border: Border.all(color: sharpColor, width: 2),
                    ),
                    child: Icon(
                      Icons.auto_fix_high_rounded,
                      color: sharpColor,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ExcludeSemantics(
                    child: Text(
                      'Nítido',
                      style: BrandVisual.text(
                        size: 13,
                        weight: FontWeight.w700,
                        color: sharpColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: counting ? 'Cancelar temporizador' : 'Tirar foto',
          child: GestureDetector(
            onTap: enabled && !capturing ? onShutter : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 86,
              height: 86,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 5),
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled
                      ? (capturing ? Colors.white54 : Colors.white)
                      : Colors.white24,
                ),
                child: counting
                    ? const Icon(
                        Icons.close_rounded,
                        color: BrandVisual.navy,
                        size: 40,
                      )
                    : capturing
                        ? const Padding(
                            padding: EdgeInsets.all(22),
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: BrandVisual.navy,
                            ),
                          )
                        : null,
              ),
            ),
          ),
        ),
        SizedBox(
          width: 72,
          height: 64,
          child: canSwitch
              ? Center(
                  child: IconButton(
                    tooltip: 'Virar câmera',
                    onPressed: enabled ? onSwitch : null,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      minimumSize: const Size(56, 56),
                    ),
                    iconSize: 30,
                    icon: const Icon(
                      Icons.cameraswitch_rounded,
                      color: Colors.white,
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

/// Linha de modos: temporizador, foto por voz e retrato.
class _ModeRow extends StatelessWidget {
  const _ModeRow({
    required this.prefs,
    required this.listening,
    required this.onTimer,
    required this.onVoice,
    required this.onPortrait,
  });

  final CameraPreferences prefs;
  final bool listening;
  final VoidCallback onTimer;
  final VoidCallback onVoice;
  final VoidCallback onPortrait;

  @override
  Widget build(BuildContext context) {
    final timer = prefs.timer;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Expanded(
            child: _ModePill(
              icon: switch (timer) {
                CameraTimer.off => Icons.timer_outlined,
                CameraTimer.three => Icons.timer_3_rounded,
                CameraTimer.ten => Icons.timer_10_rounded,
              },
              label:
                  timer == CameraTimer.off ? 'Tempo' : '${timer.seconds} seg',
              on: timer != CameraTimer.off,
              semantics: timer == CameraTimer.off
                  ? 'Temporizador desligado. Toque para 3 segundos.'
                  : 'Temporizador de ${timer.label}. Toque para mudar.',
              onTap: onTimer,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ModePill(
              icon: prefs.voiceShutter
                  ? Icons.mic_rounded
                  : Icons.mic_none_rounded,
              label: prefs.voiceShutter ? 'Diga "xis"' : 'Voz',
              on: prefs.voiceShutter,
              pulse: listening,
              semantics: prefs.voiceShutter
                  ? 'Foto por voz ligada: diga xis. Toque para desligar.'
                  : 'Foto por voz desligada. Toque para ligar.',
              onTap: onVoice,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ModePill(
              icon: Icons.portrait_rounded,
              label: 'Retrato',
              on: prefs.portrait,
              semantics: prefs.portrait
                  ? 'Modo retrato ligado: fundo desfocado. Toque para desligar.'
                  : 'Modo retrato desligado. Toque para ligar.',
              onTap: onPortrait,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.icon,
    required this.label,
    required this.on,
    required this.semantics,
    required this.onTap,
    this.pulse = false,
  });

  final IconData icon;
  final String label;
  final bool on;
  final bool pulse;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? const Color(0xFFFFC83D) : Colors.white;
    return Semantics(
      button: true,
      toggled: on,
      label: semantics,
      child: ExcludeSemantics(
        child: Material(
          color: on
              ? const Color(0xFFFFC83D).withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.10),
          shape: StadiumBorder(
            side: BorderSide(color: on ? color : Colors.white24, width: 1.5),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: 24),
                  if (pulse) ...[
                    const SizedBox(width: 2),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BrandVisual.text(
                        size: 15,
                        weight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barrinha "Leve — Forte" e as cores de batom.
class _BeautyPanel extends StatelessWidget {
  const _BeautyPanel({
    required this.prefs,
    required this.onIntensity,
    required this.onIntensityEnd,
    required this.onLipShade,
  });

  final CameraPreferences prefs;
  final ValueChanged<double> onIntensity;
  final ValueChanged<double> onIntensityEnd;
  final ValueChanged<LipShade> onLipShade;

  @override
  Widget build(BuildContext context) {
    final label = BrandVisual.text(
      size: 15,
      weight: FontWeight.w700,
      color: Colors.white,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('Leve', style: label),
              Expanded(
                child: Slider(
                  value: prefs.beautyIntensity,
                  min: CameraBeauty.minIntensity,
                  max: 1,
                  activeColor: const Color(0xFFFF8FB1),
                  inactiveColor: Colors.white24,
                  semanticFormatterCallback: (v) =>
                      'Intensidade ${(v * 100).round()} por cento',
                  onChanged: onIntensity,
                  onChangeEnd: onIntensityEnd,
                ),
              ),
              Text('Forte', style: label),
            ],
          ),
          if (prefs.beauty.hasMakeup)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final shade in LipShade.values)
                  Semantics(
                    button: true,
                    selected: shade == prefs.lipShade,
                    label: 'Batom ${shade.label}',
                    child: GestureDetector(
                      onTap: () => onLipShade(shade),
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Color(shade.argb),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: shade == prefs.lipShade
                                      ? Colors.white
                                      : Colors.white24,
                                  width: shade == prefs.lipShade ? 3 : 1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(shade.label,
                                style: label.copyWith(fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Botão "Beleza" no canto do preview (pele lisa / maquiagem).
class _BeautyButton extends StatelessWidget {
  const _BeautyButton({required this.beauty, required this.onTap});

  final CameraBeauty beauty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = beauty.isOn;
    final color = on ? const Color(0xFFFF8FB1) : Colors.white;
    return Semantics(
      button: true,
      label: 'Beleza: ${beauty.label}. Toque para mudar.',
      child: GestureDetector(
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.45),
                  border: Border.all(color: color, width: on ? 2.5 : 1.5),
                ),
                child: Icon(
                  beauty == CameraBeauty.skinMakeup
                      ? Icons.brush_rounded
                      : Icons.face_retouching_natural_rounded,
                  color: color,
                  size: 28,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Beleza',
                style: BrandVisual.text(
                  size: 13,
                  weight: FontWeight.w800,
                  color: color,
                ).copyWith(
                  shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomToggle extends StatelessWidget {
  const _ZoomToggle({
    required this.zoom,
    required this.levels,
    required this.onChanged,
  });

  final double zoom;
  final List<double> levels;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    if (levels.length < 2) return const SizedBox.shrink();

    String label(double v) => v < 1
        ? '.5'
        : '${v.toStringAsFixed(0)}${(zoom - v).abs() < 0.1 ? '×' : ''}';

    Widget chip(double value) {
      final selected = (zoom - value).abs() < 0.1;
      return Semantics(
        button: true,
        selected: selected,
        label: value < 1
            ? 'Grande angular, meio zoom'
            : 'Zoom ${value.toStringAsFixed(0)} vezes',
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected
                  ? Colors.black.withValues(alpha: 0.65)
                  : Colors.transparent,
            ),
            child: Text(
              label(value),
              style: TextStyle(
                color: selected ? const Color(0xFFFFC83D) : Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (final l in levels) chip(l)],
      ),
    );
  }
}

class _CameraMessage extends StatelessWidget {
  const _CameraMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white70, size: 64),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: BrandVisual.title(size: 24, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: BrandVisual.text(size: 18, color: Colors.white70),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: BrandVisual.blue,
                  minimumSize: const Size(220, 56),
                ),
                child: Text(
                  actionLabel!,
                  style: BrandVisual.text(
                    size: 18,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Modo diagnóstico: mostra o que a IA está vendo (para ajustar as dicas).
class _DebugPanel extends StatelessWidget {
  const _DebugPanel({
    required this.scene,
    required this.kind,
    required this.luma,
    required this.tilt,
    required this.shake,
  });

  final EditaiSceneInfo? scene;
  final SceneKind? kind;
  final EditaiFrameStats? luma;
  final double? tilt;
  final double shake;

  @override
  Widget build(BuildContext context) {
    final s = scene;
    final face = s?.faceArea;
    final eyes = s?.eyeClosure;
    final lines = <String>[
      'cena: ${kind?.name ?? '-'}',
      if (s != null)
        for (final l in s.labels.take(4))
          '  ${l.id} ${(l.confidence * 100).round()}%',
      'rostos: ${s?.faces ?? 0}'
          '${face != null ? ' (${(face * 100).toStringAsFixed(1)}%)' : ''}',
      'olhos fechados: ${eyes != null ? '${(eyes * 100).round()}%' : '-'}'
          '${s?.eyesClosed == true ? ' SIM' : ''}',
      'horizonte: ${s?.horizonDegrees?.toStringAsFixed(1) ?? '-'}°',
      'nível: ${tilt?.toStringAsFixed(1) ?? '-'}°  '
          'tremor: ${shake.toStringAsFixed(2)}',
      if (luma != null)
        'luz: ${luma!.mean.round()} centro ${luma!.center.round()} '
            'borda ${luma!.edge.round()}',
    ];
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          lines.join('\n'),
          style: const TextStyle(
            color: Color(0xFF86EFAC),
            fontSize: 12,
            fontFamily: 'Menlo',
            height: 1.3,
          ),
        ),
      ),
    );
  }
}
