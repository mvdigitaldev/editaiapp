import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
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
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/macro_hint.dart';
import '../../domain/portrait_depth.dart';
import '../../domain/camera_beauty.dart';
import '../../domain/camera_filters.dart';
import '../../domain/camera_modes.dart';
import '../../domain/camera_tip.dart';
import '../../domain/camera_filter_def.dart';
import '../../domain/fabiano_voice.dart';
import '../../domain/photo_tip_library.dart';
import '../../domain/scene_kind.dart';
import '../../domain/scene_signals.dart';
import '../../../../core/utils/image_save_utils.dart';
import '../../domain/tip_engine.dart';
import '../../domain/tip_log.dart';
import '../providers/camera_providers.dart';
import '../widgets/editai_grade_view.dart';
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
  /// Formato único das fotos: 9:16 (tamanho dos Stories), como o Fabiano
  /// ensina. Deitado vira 16:9.
  static const double _photoAspect = 9 / 16;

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

  /// Barrinha de profundidade do retrato (f/).
  bool _portraitPanel = false;
  Timer? _portraitPanelTimer;

  bool _capturing = false;

  /// Fotos capturadas que ainda estão sendo processadas/salvas.
  int _processing = 0;

  /// Piscada preta rápida do obturador (como o app Câmera).
  bool _blink = false;

  /// Fotos tiradas enquanto o app está aberto (já salvas na galeria), da
  /// mais nova para a mais antiga. A mais nova aparece na miniatura ao lado
  /// do botão, como na câmera do iPhone.
  static final List<CameraShot> _taken = [];
  static const int _maxTaken = 40;

  String? get _lastPhotoPath => _taken.isEmpty ? null : _taken.first.path;

  /// Tela branca que serve de flash na câmera da frente (Flash retrô).
  bool _screenFlash = false;

  /// Filtro com LUT sendo aplicado depois da foto (mais demorado).
  bool _applyingFilter = false;

  /// Filtro "Flash retrô" escolhido: o flash fica sempre ligado.
  bool get _retro =>
      _filterIndex < _filters.length &&
      filterForcesFlash(_filters[_filterIndex]);

  /// Flash que vale agora (o retrô força ligado sem mudar a escolha da pessoa).
  EditaiFlashMode get _activeFlash => _retro ? EditaiFlashMode.on : _flash;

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

  /// Dicas paradas porque há outra tela por cima da câmera.
  bool _tipsPaused = false;

  /// Aviso de macro na tela (e quando a flor/inseto foi visto por último).
  MacroHint? _macroHint;
  DateTime? _macroHintAt;
  DateTime? _macroSubjectAt;
  CameraTipTrigger? _shownTip;

  /// Texto da dica na tela (as aulas por cena vêm da biblioteca do Fabiano,
  /// em rodízio, então o texto é escolhido quando ela aparece).
  CameraTip? _shownCard;
  final _lessons = LessonRotation();
  int _fixedCount = 0;
  final List<DateTime> _shots = [];
  bool _wasLevel = false;

  final _tts = FlutterTts();

  /// Voz do Fabiano (áudios gravados). Sem áudio para o texto, usa [_tts].
  final _player = AudioPlayer();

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
    _portraitPanelTimer?.cancel();
    _countdownTimer?.cancel();
    _voiceTimer?.cancel();
    _voice.dispose();
    _praiseTimer?.cancel();
    _accelSub?.cancel();
    _gyroSub?.cancel();
    _statsSub?.cancel();
    _sceneSub?.cancel();
    _tts.stop();
    _player.dispose();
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
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {
              AVAudioSessionOptions.mixWithOthers,
              AVAudioSessionOptions.duckOthers,
            },
          ),
          android: const AudioContextAndroid(
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
    } catch (_) {}
  }

  /// Para o que estiver sendo falado (gravação ou voz do celular).
  void _stopVoice() {
    _tts.stop();
    _player.stop();
  }

  /// Toca o áudio gravado; sem ele, fala [fallback] com a voz do celular.
  void _say(String? asset, String? fallback) {
    _stopVoice();
    if (asset != null) {
      _player.play(AssetSource(asset)).catchError((_) {
        if (fallback != null) _tts.speak(fallback);
      });
    } else if (fallback != null) {
      _tts.speak(fallback);
    }
  }

  void _speak(CameraTip tip) => _say(fabianoTipAsset(tip), spokenTipText(tip));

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
      await EditaiCamera.setFlash(_activeFlash);
      await _sendBeauty(prefs);
      try {
        await EditaiCamera.setPortrait(
          prefs.portrait,
          strength: prefs.portraitStrength,
        );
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
    // Outra tela por cima (galeria das fotos, editor…): a câmera não está
    // à vista, então não analisa, não mostra nem fala dicas.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      if (!_tipsPaused) {
        _tipsPaused = true;
        _stopVoice();
        _praiseTimer?.cancel();
        _tipEngine.reset();
        _shownCard = null;
        setState(() {
          _shownTip = null;
          _praise = null;
          _macroHint = null;
        });
      }
      return;
    }
    if (_tipsPaused) {
      // Voltou para a câmera: começa do zero (sem dica antiga na tela).
      _tipsPaused = false;
      _tipEngine.reset();
    }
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

    _updateMacroHint(scene);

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
          faces: scene?.faces ?? 0,
          faceArea: scene?.faceArea,
          zoom: _zoom,
          recentShots: _recentShots(),
          feetCut: scene?.feetCut ?? false,
          highlights: _luma?.highlights,
          faceLuma: scene?.faceLuma,
          macro: _luma?.macro ?? false,
          visualClutter: scene != null &&
              hasVisualClutter(
                labels: scene.labels,
                isFrontCamera: _front,
                scene: sceneKind,
              ),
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
      _shownCard = null;
      if (next != null) {
        final card = _cardFor(next);
        _shownCard = card;
        _tipLog.shown(next, DateTime.now(), card: card);
        _newTips++;
        if (prefs.voiceEnabled) _speak(card);
      }
    }
    _lastSceneKind = sceneKind;
    setState(() => _shownTip = next);
  }

  /// Aviso de macro: "Fotografia macro ativada" só quando o macro do
  /// celular liga de verdade; nos outros casos é uma recomendação.
  void _updateMacroHint(EditaiSceneInfo? scene) {
    final now = DateTime.now();
    if (scene != null && hasMacroSubject(scene.labels)) _macroSubjectAt = now;
    final seen = _macroSubjectAt;
    // A IA "pisca" entre um quadro e outro: vale o que viu há pouco.
    final subject = seen != null &&
        now.difference(seen) < const Duration(milliseconds: 2500);
    final hint = macroHintFor(
      isFrontCamera: _front,
      macroCapable: _preview?.macroCapable ?? false,
      macroNative: _luma?.macroNative ?? false,
      subject: subject,
      zoom: _zoom,
    );
    if (hint != null) {
      if (hint == MacroHint.active && _macroHint != MacroHint.active) {
        HapticFeedback.lightImpact();
      }
      _macroHint = hint;
      _macroHintAt = now;
    } else if (_macroHint != null &&
        now.difference(_macroHintAt ?? now) >
            const Duration(milliseconds: 1200)) {
      _macroHint = null;
    }
  }

  /// Texto do cartão: aula por cena = próxima dica da biblioteca do Fabiano;
  /// problema = texto do Supabase (ou o padrão).
  CameraTip _cardFor(CameraTipTrigger t) {
    if (t.isLesson) {
      final lesson = _lessons.next(t);
      if (lesson != null) return lessonCard(t, lesson);
    }
    return _tipFor(t);
  }

  /// Fotos tiradas nos últimos 2 minutos.
  int _recentShots() {
    final limit = DateTime.now().subtract(const Duration(minutes: 2));
    _shots.removeWhere((d) => d.isBefore(limit));
    return _shots.length;
  }

  SceneKind? _lastSceneKind;

  /// "✓ Isso! Celular reto" por um instante quando a pessoa acerta.
  void _showPraise(CameraTipTrigger t) {
    final specific = resolvedMessage(t);
    if (specific == null) return;
    _fixedCount++;
    final text = encouragementFor(_fixedCount) ?? specific;
    HapticFeedback.lightImpact();
    // Só com a voz do Fabiano: a voz do celular falando elogio fica estranha.
    final asset = fabianoPraiseAsset(text);
    if (asset != null && ref.read(cameraPreferencesProvider).voiceEnabled) {
      _say(asset, null);
    }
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
    // O preview aparece recortado (9:16) no meio do quadro da câmera:
    // converte o toque para a posição no quadro inteiro.
    var x = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    var y = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    final frameAr = _preview!.aspectRatio;
    final boxAr = box.maxWidth / box.maxHeight;
    if (frameAr > boxAr) {
      x = 0.5 + (x - 0.5) * (boxAr / frameAr);
    } else if (frameAr < boxAr) {
      y = 0.5 + (y - 0.5) * (frameAr / boxAr);
    }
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
    final wasRetro = filterForcesFlash(filters[_filterIndex]);
    final isRetro = filterForcesFlash(filters[index]);
    setState(() => _filterIndex = index);
    if (isRetro) {
      final hasFlash = _preview?.hasFlash ?? false;
      _showToast(
        hasFlash
            ? 'Flash retrô\nO flash vai disparar'
            : 'Flash retrô\nA tela acende como flash',
        ms: 1600,
      );
    } else {
      _showToast(filters[index].name);
    }
    if (wasRetro != isRetro) {
      EditaiCamera.setFlash(_activeFlash).catchError((_) {});
    }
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

  /// Botão "Beleza" (pele lisa) ou "Maquiagem": cada um liga e desliga o seu.
  void _toggleBeauty({required bool makeup}) {
    HapticFeedback.selectionClick();
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    final next = makeup ? notifier.toggleMakeup() : notifier.toggleSkin();
    _sendBeauty(ref.read(cameraPreferencesProvider));
    final turnedOn = makeup ? next.hasMakeup : next.hasSkin;
    final name = makeup ? 'Maquiagem' : 'Pele lisa';
    final live = _preview?.liveBeauty ?? false;
    final text = turnedOn ? '$name ligada' : '$name desligada';
    _showToast(
      turnedOn && !live ? '$text\n(aparece na foto)' : text,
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
    _hidePortraitPanel();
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
    if (prefs.voiceEnabled && n <= 5) _say(fabianoCountAsset(n), '$n');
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
    EditaiCamera.setPortrait(
      on,
      strength: ref.read(cameraPreferencesProvider).portraitStrength,
    ).catchError((_) {});
    if (on) {
      _keepPortraitPanel();
    } else {
      _hidePortraitPanel();
    }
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

  /// Mostra a barrinha do retrato e esconde depois de alguns segundos parada.
  void _keepPortraitPanel() {
    _portraitPanelTimer?.cancel();
    if (_beautyPanel) {
      _beautyPanelTimer?.cancel();
      _beautyPanel = false;
    }
    if (!_portraitPanel) setState(() => _portraitPanel = true);
    _portraitPanelTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _portraitPanel = false);
    });
  }

  void _hidePortraitPanel() {
    _portraitPanelTimer?.cancel();
    if (_portraitPanel) setState(() => _portraitPanel = false);
  }

  void _onPortraitStrength(double v, {bool done = false}) {
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    final before = PortraitDepth.fNumber(
      ref.read(cameraPreferencesProvider).portraitStrength,
    );
    notifier.setPortraitStrength(v, save: done);
    // Um "clique" a cada parada de abertura, como no iPhone.
    if (PortraitDepth.fNumber(v) != before) HapticFeedback.selectionClick();
    EditaiCamera.setPortrait(true, strength: v).catchError((_) {});
    _keepPortraitPanel();
  }

  Future<void> _toggleFlash() async {
    if (_retro) {
      _showToast('No Flash retrô o flash\nfica sempre ligado', ms: 1600);
      return;
    }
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

  Future<void> _capture(List<FilterPreset> filters) async {
    if (_preview == null || _capturing) return;
    final prefs = ref.read(cameraPreferencesProvider);
    final photoTips = _tipLog.sinceLastPhoto;
    _tipLog.markPhoto(DateTime.now());
    _shots.add(DateTime.now());
    // Aberta pelo editor: espera a foto pronta para mostrar. Na câmera
    // normal o botão volta assim que o sensor captura (fotos em sequência).
    final waitAll = widget.args.returnPhotoPath;
    setState(() {
      _capturing = true;
      _processing++;
      _blink = true;
    });
    HapticFeedback.mediumImpact();
    Future<void>.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _blink = false);
    });
    void released() {
      if (!waitAll && mounted && _capturing) {
        setState(() => _capturing = false);
      }
    }

    String? outputPath;
    EditaiAesthetics? aesthetics;
    try {
      // Sem flash de verdade (câmera da frente), a tela branca faz o papel.
      final screenFlash = _retro && !(_preview?.hasFlash ?? false);
      if (screenFlash) {
        setState(() => _screenFlash = true);
        await Future<void>.delayed(const Duration(milliseconds: 280));
      }
      // Cor e vinheta vão para o nativo (rápido e igual ao preview). Só
      // filtros com LUT ainda passam pelo motor de filtros do editor.
      final filter = filters.isEmpty ? null : filters[_filterIndex];
      final tune = filter?.tune ?? const FilterTuneParams();
      final grade = gradeOfPreset(filter);
      final nativeColor = filter != null &&
          filter.gradeParams == null &&
          !filter.hasLut &&
          !tune.isEmpty;
      final EditaiPhoto photo;
      try {
        photo = await EditaiCamera.takePicture(
          onCaptured: () {
            if (screenFlash && mounted) setState(() => _screenFlash = false);
            released();
          },
          deviceRotation: _deviceRotation(),
          clarity: prefs.sharpEnabled ? 0.6 : 0,
          colorMatrix: nativeColor ? filterTuneToMergedColorMatrix(tune) : null,
          vignette: tune.vignette,
          cropAspect: _photoAspect,
          filmLook: filterFilmLook(filter),
          // Filtro do Fabiano: a mesma conta da prévia, no nativo.
          editaiGrade: grade.isIdentity ? null : grade.packed,
        );
      } finally {
        if (screenFlash && mounted) setState(() => _screenFlash = false);
      }
      outputPath = photo.path;
      aesthetics = photo.aesthetics;

      released();
      if (filter != null && filter.hasLut) {
        if (mounted && waitAll) setState(() => _applyingFilter = true);
        final FilterGradeEngine engine = ref.read(filterGradeEngineProvider);
        final bytes = await engine.applyToJpeg(
          jpegBytes: await File(photo.path).readAsBytes(),
          lutAssetPath: filter.lutAssetPath,
          lutIntensity: filter.lutIntensity,
          // A vinheta já foi aplicada no nativo.
          tune: tune.copyWith(vignette: 0),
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
      if (mounted) {
        setState(() {
          if (waitAll || _capturing) _capturing = false;
          _applyingFilter = false;
          _processing = (_processing - 1).clamp(0, 99);
        });
      } else {
        _processing = (_processing - 1).clamp(0, 99);
      }
    }

    if (!mounted || outputPath == null) return;
    final path = outputPath;
    final score = aesthetics?.isUtility == true ? null : aesthetics?.score;

    // Aberta por outra tela (editor): mostra a foto para confirmar o uso.
    if (widget.args.returnPhotoPath) {
      final used = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => CameraResultPage(
            shots: [
              CameraShot(path: path, aestheticsScore: score, tips: photoTips),
            ],
            useMode: true,
          ),
        ),
      );
      if (!mounted) return;
      if (used == true) {
        Navigator.of(context).pop(path);
        return;
      }
      _tipEngine.reset();
      return;
    }

    // Igual à câmera do celular: salva direto na galeria e continua
    // na câmera, com a miniatura da foto no canto.
    setState(() {
      _taken.insert(
        0,
        CameraShot(path: path, aestheticsScore: score, tips: photoTips),
      );
      if (_taken.length > _maxTaken) _taken.removeLast();
    });
    _tipEngine.reset();
    final ok = await saveLocalImageToGallery(path);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não deu para salvar na galeria. Verifique a permissão de Fotos.',
            style: TextStyle(fontSize: 17),
          ),
        ),
      );
    }
  }

  /// Toque na miniatura: abre a última foto; arrastando para o lado, as
  /// outras tiradas desde que o app abriu.
  Future<void> _openLastPhoto() async {
    if (_capturing || _processing > 0) return;
    _taken.removeWhere((s) => !File(s.path).existsSync());
    if (_taken.isEmpty) {
      setState(() {});
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CameraResultPage(
          shots: List.of(_taken),
          alreadySaved: true,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(cameraPreferencesProvider);
    final filters = orderCameraFilters(
      ref.watch(cameraFiltersProvider).valueOrNull ??
          buildCameraFilterList(const []),
      prefs.favoriteFilters,
    );
    if (_filterIndex >= filters.length) _filterIndex = 0;
    _filters = filters;
    // Carrega os textos do Supabase cedo.
    ref.watch(cameraTipsProvider);

    final page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(
                flash: _activeFlash,
                showFlash: _preview?.hasFlash ?? false,
                prefs: prefs,
                megapixels: _preview?.photoMegapixels,
                newTips: _newTips,
                onTips: _openTips,
                onTipsLongPress: () => setState(() => _debug = !_debug),
                onClose: () => Navigator.of(context).maybePop(),
                onFlash: _toggleFlash,
              ),
              Expanded(child: _buildPreviewArea(filters, prefs)),
              const SizedBox(height: 8),
              CameraFilterCarousel(
                filters: filters,
                selectedIndex: _filterIndex,
                favoriteIds: prefs.favoriteFilters.toSet(),
                onSelected: (i) => _selectFilter(i, filters),
                onLongPress: (i) => _toggleFavorite(i, filters),
                onCreate: (ref.watch(authStateProvider).user?.isAdmin ?? false)
                    ? _openFilterStudio
                    : null,
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
    if (!_screenFlash) return page;
    return Stack(
      children: [
        page,
        const Positioned.fill(child: ColoredBox(color: Colors.white)),
      ],
    );
  }

  /// Admin: fecha a câmera, abre o estúdio de filtros e volta.
  Future<void> _openFilterStudio() async {
    setState(() {
      _preview = null;
      _status = _CameraStatus.loading;
    });
    await EditaiCamera.close().catchError((_) {});
    if (!mounted) return;
    await Navigator.of(context).pushNamed('/admin/camera-filters');
    ref.invalidate(cameraFiltersProvider);
    if (mounted) await _open();
  }

  /// Segurar no filtro: favorita (vai para o começo da fila) ou desfavorita.
  void _toggleFavorite(int index, List<FilterPreset> filters) {
    if (index < 0 || index >= filters.length) return;
    final filter = filters[index];
    if (filter.id == cameraOriginalFilterId) return;
    HapticFeedback.mediumImpact();
    final selectedId = filters[_filterIndex].id;
    final added = ref
        .read(cameraPreferencesProvider.notifier)
        .toggleFavoriteFilter(filter.id);
    final reordered = orderCameraFilters(
      filters,
      ref.read(cameraPreferencesProvider).favoriteFilters,
    );
    final i = reordered.indexWhere((f) => f.id == selectedId);
    setState(() => _filterIndex = i < 0 ? 0 : i);
    _showToast(
      added
          ? '♥ ${filter.name}\nnos favoritos'
          : '${filter.name}\nsaiu dos favoritos',
      ms: 1400,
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
    final tip = _shownTip == null ? null : (_shownCard ?? _tipFor(_shownTip!));

    return Align(
      alignment: Alignment.topCenter,
      child: AspectRatio(
        aspectRatio: _photoAspect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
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
                    EditaiGradeView(
                      grade: gradeOfPreset(filter),
                      child: ClipRect(child: _CoverPreview(preview: preview)),
                    ),
                    // Sem shader (Android), a vinheta vem por cima.
                    if (!EditaiGradeShader.supported &&
                        gradeOfPreset(filter)['vignette'] > 0)
                      _VignetteOverlay(
                        strength: gradeOfPreset(filter)['vignette'],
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
                                key: ValueKey(
                                    '${tip.trigger.key}:${tip.libraryId}'),
                                tip: tip,
                                onClose: () {
                                  _tipLog.closed(tip.trigger);
                                  _tipEngine.dismiss(DateTime.now());
                                  _stopVoice();
                                  setState(() {
                                    _shownTip = null;
                                    _shownCard = null;
                                  });
                                },
                              ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _ToolRail(
                          prefs: prefs,
                          listening: prefs.voiceShutter && _voice.isListening,
                          onTimer: _cycleTimer,
                          onVoice: _toggleVoiceShutter,
                          onPortrait: _togglePortrait,
                          onBeauty: () => _toggleBeauty(makeup: false),
                          onMakeup: () => _toggleBeauty(makeup: true),
                          onSharp: ref
                              .read(cameraPreferencesProvider.notifier)
                              .toggleSharp,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 112,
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
                    if (_macroHint != null &&
                        !(_portraitPanel && prefs.portrait) &&
                        !(_beautyPanel && prefs.beauty.isOn))
                      Positioned(
                        left: 10,
                        right: 76,
                        bottom: 168,
                        child: Center(
                          child: _MacroBadge(
                            hint: _macroHint!,
                            onZoom:
                                preview.maxZoom >= 2 ? () => _setZoom(2) : null,
                          ),
                        ),
                      ),
                    if (_portraitPanel && prefs.portrait)
                      Positioned(
                        left: 10,
                        right: 76,
                        bottom: 168,
                        child: _PortraitPanel(
                          // Android com Bokeh do fabricante: a força é a do
                          // próprio celular (sem barrinha).
                          fixed: Platform.isAndroid &&
                              (_preview?.nativePortrait ?? false),
                          strength: prefs.portraitStrength,
                          onChanged: (v) => _onPortraitStrength(v),
                          onChangeEnd: (v) =>
                              _onPortraitStrength(v, done: true),
                        ),
                      ),
                    if (_beautyPanel && prefs.beauty.isOn)
                      Positioned(
                        left: 10,
                        // Deixa livre a barra de botões da direita, para dar
                        // para desligar Beleza/Maquiagem com o painel aberto.
                        right: 76,
                        bottom: 168,
                        child: _BeautyPanel(
                          prefs: prefs,
                          onIntensity: (v) => _onIntensity(v),
                          onIntensityEnd: (v) => _onIntensity(v, done: true),
                          onLipShade: _onLipShade,
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: _BottomControls(
                        capturing: _capturing,
                        enabled: _status == _CameraStatus.ready,
                        canSwitch: _hasFront,
                        lastPhotoPath: _lastPhotoPath,
                        processing: _processing > 0,
                        onLastPhoto: _openLastPhoto,
                        counting: _countdown != null,
                        onShutter: _onShutterPressed,
                        onSwitch: _switchCamera,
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
                        bottom: 200,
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
                    if (_blink)
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: ColoredBox(color: Colors.black54),
                        ),
                      ),
                    if (_capturing && widget.args.returnPhotoPath)
                      Container(
                        color: Colors.black.withValues(alpha: 0.35),
                        alignment: Alignment.center,
                        child: Text(
                          _applyingFilter
                              ? 'Aplicando o filtro…'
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
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'grid',
                checked: prefs.gridEnabled,
                child: const Text('Mostrar grade'),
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
    required this.lastPhotoPath,
    required this.processing,
    required this.counting,
    required this.onLastPhoto,
    required this.onShutter,
    required this.onSwitch,
  });

  final bool capturing;
  final bool enabled;
  final bool canSwitch;

  /// Última foto tirada (null antes da primeira).
  final String? lastPhotoPath;

  /// Ainda processando a foto que acabou de ser tirada.
  final bool processing;

  /// Contagem do temporizador em andamento (o botão vira "cancelar").
  final bool counting;
  final VoidCallback onLastPhoto;
  final VoidCallback onShutter;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final last = lastPhotoPath;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // Miniatura da última foto, como na câmera do iPhone.
        SizedBox(
          width: 72,
          height: 64,
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: last == null
                  ? (processing
                      ? Container(
                          key: const ValueKey('processing'),
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 2),
                            color: Colors.black,
                          ),
                          alignment: Alignment.center,
                          child: const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        )
                      : const SizedBox(width: 56, height: 56))
                  : Semantics(
                      key: ValueKey(last),
                      button: true,
                      label: 'Ver a última foto',
                      child: GestureDetector(
                        onTap: onLastPhoto,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 2),
                            color: Colors.black,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(
                                File(last),
                                fit: BoxFit.cover,
                                cacheWidth: 168,
                                gaplessPlayback: true,
                                excludeFromSemantics: true,
                              ),
                              // A foto seguinte ainda está sendo salva.
                              if (processing)
                                const ColoredBox(
                                  color: Colors.black45,
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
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
              width: 80,
              height: 80,
              padding: const EdgeInsets.all(5),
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
                      backgroundColor: Colors.black.withValues(alpha: 0.38),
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

/// Ferramentas na lateral direita, por cima da imagem: temporizador, foto
/// por voz, retrato e beleza.
class _ToolRail extends StatelessWidget {
  const _ToolRail({
    required this.prefs,
    required this.listening,
    required this.onTimer,
    required this.onVoice,
    required this.onPortrait,
    required this.onBeauty,
    required this.onMakeup,
    required this.onSharp,
  });

  final CameraPreferences prefs;
  final bool listening;
  final VoidCallback onTimer;
  final VoidCallback onVoice;
  final VoidCallback onPortrait;
  final VoidCallback onBeauty;
  final VoidCallback onMakeup;
  final VoidCallback onSharp;

  @override
  Widget build(BuildContext context) {
    final timer = prefs.timer;
    final beauty = prefs.beauty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RailButton(
            icon: switch (timer) {
              CameraTimer.off => Icons.timer_outlined,
              CameraTimer.three => Icons.timer_3_rounded,
              CameraTimer.ten => Icons.timer_10_rounded,
            },
            label: timer == CameraTimer.off ? 'Tempo' : '${timer.seconds}s',
            on: timer != CameraTimer.off,
            semantics: timer == CameraTimer.off
                ? 'Temporizador desligado. Toque para 3 segundos.'
                : 'Temporizador de ${timer.label}. Toque para mudar.',
            onTap: onTimer,
          ),
          _RailButton(
            icon:
                prefs.voiceShutter ? Icons.mic_rounded : Icons.mic_none_rounded,
            label: prefs.voiceShutter ? '"Xis"' : 'Voz',
            on: prefs.voiceShutter,
            pulse: listening,
            semantics: prefs.voiceShutter
                ? 'Foto por voz ligada: diga xis. Toque para desligar.'
                : 'Foto por voz desligada. Toque para ligar.',
            onTap: onVoice,
          ),
          _RailButton(
            icon: Icons.portrait_rounded,
            label: 'Retrato',
            on: prefs.portrait,
            semantics: prefs.portrait
                ? 'Modo retrato ligado: fundo desfocado. Toque para desligar.'
                : 'Modo retrato desligado. Toque para ligar.',
            onTap: onPortrait,
          ),
          _RailButton(
            icon: Icons.face_retouching_natural_rounded,
            label: 'Beleza',
            on: beauty.hasSkin,
            onColor: const Color(0xFFFF8FB1),
            semantics: beauty.hasSkin
                ? 'Pele lisa ligada. Toque para desligar.'
                : 'Pele lisa desligada. Toque para ligar.',
            onTap: onBeauty,
          ),
          _RailButton(
            icon: Icons.brush_rounded,
            label: 'Maquiagem',
            on: beauty.hasMakeup,
            onColor: const Color(0xFFFF8FB1),
            semantics: beauty.hasMakeup
                ? 'Maquiagem ligada. Toque para desligar.'
                : 'Maquiagem desligada. Toque para ligar.',
            onTap: onMakeup,
          ),
          // "Nítido": clareza + nitidez nativas, ligado por padrão.
          _RailButton(
            icon: Icons.auto_fix_high_rounded,
            label: 'Nítido',
            on: prefs.sharpEnabled,
            semantics: prefs.sharpEnabled
                ? 'Modo nítido ligado. Toque para desligar.'
                : 'Modo nítido desligado. Toque para ligar.',
            onTap: onSharp,
          ),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.on,
    required this.semantics,
    required this.onTap,
    this.pulse = false,
    this.onColor = const Color(0xFFFFC83D),
  });

  final IconData icon;
  final String label;
  final bool on;
  final bool pulse;
  final Color onColor;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? onColor : Colors.white;
    return Semantics(
      button: true,
      toggled: on,
      label: semantics,
      child: ExcludeSemantics(
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(icon, color: color, size: 26),
                    if (pulse)
                      Positioned(
                        right: -3,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEF4444),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: BrandVisual.text(
                      size: 11,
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
    );
  }
}

/// Preview da câmera preenchendo a caixa 9:16 (corta as sobras do quadro,
/// igual ao recorte da foto).
class _CoverPreview extends StatelessWidget {
  const _CoverPreview({required this.preview});

  final EditaiCameraPreview preview;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final ar = preview.aspectRatio;
        var w = box.maxWidth;
        var h = w / ar;
        if (h < box.maxHeight) {
          h = box.maxHeight;
          w = h * ar;
        }
        return ClipRect(
          child: OverflowBox(
            minWidth: w,
            maxWidth: w,
            minHeight: h,
            maxHeight: h,
            child: EditaiCameraView(preview: preview),
          ),
        );
      },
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

/// Barrinha de profundidade do retrato, mostrada em f/ como no iPhone.
class _PortraitPanel extends StatelessWidget {
  const _PortraitPanel({
    required this.strength,
    required this.onChanged,
    required this.onChangeEnd,
    this.fixed = false,
  });

  final bool fixed;
  final double strength;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final small = BrandVisual.text(
      size: 13,
      weight: FontWeight.w700,
      color: Colors.white70,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: fixed
          ? Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Retrato com o desfoque do seu celular',
                textAlign: TextAlign.center,
                style: BrandVisual.text(
                  size: 16,
                  weight: FontWeight.w800,
                  color: const Color(0xFFFFC83D),
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Profundidade  ${PortraitDepth.label(strength)}',
                  style: BrandVisual.text(
                    size: 16,
                    weight: FontWeight.w800,
                    color: const Color(0xFFFFC83D),
                  ),
                ),
                Row(
                  children: [
                    Text('f/13', style: small),
                    Expanded(
                      child: Slider(
                        value: strength,
                        activeColor: const Color(0xFFFFC83D),
                        inactiveColor: Colors.white24,
                        semanticFormatterCallback: (v) =>
                            'Profundidade ${PortraitDepth.label(v)}',
                        onChanged: onChanged,
                        onChangeEnd: onChangeEnd,
                      ),
                    ),
                    Text('f/1.4', style: small),
                  ],
                ),
                Text('Mais à direita = fundo mais desfocado', style: small),
              ],
            ),
    );
  }
}

/// Selo do macro, com a florzinha amarela (igual ao app Câmera do iPhone).
class _MacroBadge extends StatelessWidget {
  const _MacroBadge({required this.hint, this.onZoom});

  final MacroHint hint;

  /// Só no "sem lente macro": toque aproxima com o zoom 2×.
  final VoidCallback? onZoom;

  @override
  Widget build(BuildContext context) {
    final active = hint == MacroHint.active;
    final text = switch (hint) {
      MacroHint.active => 'Fotografia macro ativada',
      MacroHint.getCloser => 'Chegue bem pertinho: o macro liga sozinho',
      MacroHint.zoomIn => onZoom != null
          ? 'Seu celular não tem macro. Fique a um palmo e toque aqui para o zoom 2×'
          : 'Seu celular não tem macro. Fique a um palmo de distância',
    };
    final tap = hint == MacroHint.zoomIn ? onZoom : null;
    return Semantics(
      liveRegion: true,
      button: tap != null,
      child: GestureDetector(
        onTap: tap,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFFFD60A) : const Color(0xCC000000),
            borderRadius: BorderRadius.circular(24),
            border: active
                ? null
                : Border.all(color: const Color(0xFFFFD60A), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_florist_rounded,
                size: 24,
                color: active ? Colors.black : const Color(0xFFFFD60A),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  style: BrandVisual.title(
                    size: active ? 18 : 16,
                    color: active ? Colors.black : Colors.white,
                  ),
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
        // Mesmo fundo leve da barra de botões da direita.
        color: Colors.black.withValues(alpha: 0.16),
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
      'pés cortados: ${s?.feetCut == true ? 'SIM' : 'não'}',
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

/// Vinheta no preview (a foto recebe a vinheta de verdade no filtro).
class _VignetteOverlay extends StatelessWidget {
  const _VignetteOverlay({required this.strength});

  final double strength;

  @override
  Widget build(BuildContext context) {
    final a = strength.clamp(0.0, 1.0);
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 0.95,
            colors: [
              Colors.transparent,
              Colors.transparent,
              Colors.black.withValues(alpha: 0.75 * a),
            ],
            stops: [0, 0.5 - a * 0.2, 1],
          ),
        ),
      ),
    );
  }
}
