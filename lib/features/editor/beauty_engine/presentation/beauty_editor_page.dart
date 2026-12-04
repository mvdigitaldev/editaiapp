import 'dart:async' show Timer, unawaited;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' as image_picker;
import 'package:uuid/uuid.dart';

import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../../../core/utils/image_save_utils.dart';
import '../../../../core/widgets/brand_blue_wash.dart';
import '../../../../core/widgets/photo_pick_card.dart';
import '../../../auth/presentation/account_required_page.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../subscription/presentation/pro_plan_invite.dart';
import '../../manual_editor/di/manual_editor_providers.dart';
import '../../presentation/utils/edit_submission_helpers.dart';
import '../body_reshape/brush/brush_warp_field_builder.dart';
import '../body_reshape/models/warp_plan.dart';
import '../controllers/beauty_engine_controller.dart';
import '../di/face_warp_v3_rollout_provider.dart';
import '../di/beauty_engine_providers.dart';
import '../di/body_background_lock_access_provider.dart';
import '../diagnostics/beauty_editor_session_reporter.dart';
import '../diagnostics/beauty_engine_error_reporter.dart';
import '../config/face_warp_v3_rollout.dart';
import '../filters/face/face_filter_pipeline.dart';
import '../filters/body/body_warp_chain.dart';
import '../l10n/beauty_engine_labels.dart';
import '../l10n/body_reshape_labels.dart';
import 'widgets/body_background_lock_pill.dart';
import '../models/beauty_image_loader.dart';
import '../models/face_mesh_result.dart';
import '../models/image_source.dart';
import '../models/image_source_rgba.dart';
import '../models/multi_face_detection.dart';
import '../models/pose_result.dart';
import '../models/processing_pipeline.dart';
import '../performance/device_capability.dart';
import '../segment/person_mask.dart';
import '../rendering/preview_image_decoder.dart';
import 'widgets/beauty_adjustments_panel.dart';
import 'widgets/beauty_rgba_preview.dart';
import 'widgets/face_selection_overlay.dart';
import 'widgets/preview_coordinate_mapper.dart';
import 'widgets/parity_checklist_panel.dart';

/// Editor de retoque beauty — ajustes manuais rosto/nariz/corpo/pele.
class BeautyEditorPage extends ConsumerStatefulWidget {
  const BeautyEditorPage({
    super.key,
    this.bodyOnly = false,
    this.labMode = false,
  });

  final bool bodyOnly;
  final bool labMode;

  @override
  ConsumerState<BeautyEditorPage> createState() => _BeautyEditorPageState();
}

class _BeautyEditorPageState extends ConsumerState<BeautyEditorPage> {
  static final _errorReporter = BeautyEngineErrorReporter();
  static final _sessionReporter = BeautyEditorSessionReporter();
  static const _coordMapper = PreviewCoordinateMapper();
  // Grade densa: o traço do pincel tem gradiente alto e uma grade grossa
  // faria o guard anti-dobra suavizar o traço até quase desaparecer.
  static const _brushBuilder =
      BrushWarpFieldBuilder(gridWidth: 128, gridHeight: 128);

  Uint8List? _imageBytes;
  ui.Image? _previewImage;
  ui.Image? _originalPreviewImage;
  int _previewImageGeneration = 0;
  String? _imagePath;
  ImageSource? _source;
  ImageSource? _previewSource;
  FaceMeshResult? _cachedFace;
  List<FaceMeshResult> _detectedFaces = const [];
  int _selectedFaceIndex = 0;
  PoseResult? _cachedPose;
  PersonMask? _cachedPersonMask;
  bool _landmarksReady = false;
  bool _recognitionNoticeShown = false;
  String? _bodyNotice;
  Timer? _bodyNoticeTimer;
  bool _processing = false;
  bool _loadingPhoto = false;
  bool _saving = false;
  final ValueNotifier<bool> _compareHold = ValueNotifier(false);
  bool _compareHeld = false;
  bool _linkEyes = true;
  int? _lastApplyMs;
  String? _debugActiveToolKey;
  DeviceCapabilityProfile? _deviceProfile;
  BeautyEngineController? _engine;
  WarpPlan? _lastBodyWarpPlan;
  bool _prewarmed = false;
  bool _previewQueued = false;

  // Pincel manual (Facetune-style).
  bool _brushMode = false;
  WarpBrushMode _brushTool = WarpBrushMode.push;
  double _brushRadius = 0.08;
  double _brushStrength = 0.65;
  final BrushStrokeHistory _brushHistory = BrushStrokeHistory();
  final List<Offset> _activeStrokePoints = [];
  final TransformationController _viewerTransform = TransformationController();
  final GlobalKey _previewImageKey = GlobalKey();

  late Map<String, double> _params =
      BeautyAdjustmentsPanel.initialParams(linkEyes: true);

  @override
  void initState() {
    super.initState();
    _engine = ref.read(beautyEngineControllerProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prewarmShaders());
      unawaited(_resolveDeviceCapability());
      unawaited(_logEditorOpen());
    });
  }

  Future<void> _logEditorOpen() async {
    final snapshot = ref.read(faceWarpV3RolloutSnapshotProvider).valueOrNull;
    await _sessionReporter.logEvent(
      'editor_open',
      metadata: {
        'body_only': widget.bodyOnly,
        'lab_mode': widget.labMode,
        ...?snapshot?.toTelemetry(),
      },
    );
  }

  Future<void> _resolveDeviceCapability() async {
    final profile = await ref.read(deviceCapabilityManagerProvider).resolve();
    if (!mounted) {
      return;
    }
    ref.read(beautyEngineControllerProvider).deviceProfile = profile;
    setState(() => _deviceProfile = profile);
    unawaited(
      ref.read(hotPathRendererProvider).probeCapabilities(),
    );
  }

  @override
  void dispose() {
    _bodyNoticeTimer?.cancel();
    // Sem ref: se o ecrã fecha no meio do reconhecimento, o elemento já
    // foi descartado e ref.read rebenta a árvore.
    _engine?.clearDragGpuPreview();
    _previewImage?.dispose();
    _originalPreviewImage?.dispose();
    _viewerTransform.dispose();
    _compareHold.dispose();
    super.dispose();
  }

  void _disposePreviewImage() {
    _previewImage?.dispose();
    _previewImage = null;
  }

  void _disposeOriginalPreviewImage() {
    _originalPreviewImage?.dispose();
    _originalPreviewImage = null;
  }

  /// Troca a foto do ecrã e só liberta a anterior no frame seguinte.
  /// Dispô-la dentro do setState rebenta o unmount no iOS e desloca a vista.
  void _adoptPreviewImage(ui.Image image) {
    final previous = _previewImage;
    if (!_compareHeld && _compareHold.value) {
      _compareHold.value = false;
    }
    setState(() {
      _previewImage = image;
    });
    if (previous != null && !identical(previous, image)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previous.dispose();
      });
    }
  }

  Future<void> _loadInitialPreviewImage(ImageSource previewSource) async {
    final rgba = ImageSourceRgba.ensureRgba(previewSource);
    final generation = ++_previewImageGeneration;
    final image = await PreviewImageDecoder.fromRgba(
      rgba.bytes,
      rgba.width,
      rgba.height,
    );
    final original = await PreviewImageDecoder.fromRgba(
      rgba.bytes,
      rgba.width,
      rgba.height,
    );
    if (!mounted || generation != _previewImageGeneration) {
      image.dispose();
      original.dispose();
      return;
    }
    _disposePreviewImage();
    _disposeOriginalPreviewImage();
    setState(() {
      _previewImage = image;
      _originalPreviewImage = original;
    });
  }

  Future<void> _prewarmShaders() async {
    if (_prewarmed) {
      return;
    }
    _prewarmed = true;
    try {
      await ref.read(shaderPrewarmServiceProvider).prewarm(
            ref.read(gpuRendererProvider),
          );
    } catch (_) {
      // Prewarm best-effort — não bloqueia editor.
    }
  }

  static const _v2FaceLabAssets = {
    'p01': 'test/beauty_engine/warp/fixtures/phase12/p01-man-5021469.png',
    'p05': 'test/beauty_engine/warp/fixtures/phase12/p05-young-woman.png',
    'p12': 'test/beauty_engine/warp/fixtures/phase12/p12.jpg',
    'p15': 'test/beauty_engine/warp/fixtures/phase12/p15-office-blazer.png',
  };

  static const _v2BodyLabAssets = {
    'p01':
        'test/beauty_engine/warp/fixtures/body/real/p01-woman-desert-full.png',
    'p02':
        'test/beauty_engine/warp/fixtures/body/real/p02-woman-indoor-hands.png',
    'p03': 'test/beauty_engine/warp/fixtures/body/real/p03-man-rooftop.png',
    'p04':
        'test/beauty_engine/warp/fixtures/body/real/p04-woman-window-full.png',
  };

  Map<String, String> get _labAssets =>
      widget.bodyOnly ? _v2BodyLabAssets : _v2FaceLabAssets;

  Future<void> _pickImage() async {
    if (_loadingPhoto) {
      return;
    }
    final picker = image_picker.ImagePicker();
    final file =
        await picker.pickImage(source: image_picker.ImageSource.gallery);
    if (file == null || !mounted) {
      return;
    }
    setState(() => _loadingPhoto = true);
    try {
      await _applyLoadedBytes(await file.readAsBytes(), path: file.path);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error))),
      );
    } finally {
      if (mounted && _loadingPhoto) {
        setState(() => _loadingPhoto = false);
      }
    }
  }

  Future<void> _loadV2LabPhoto(String id) async {
    if (_loadingPhoto) {
      return;
    }
    final asset = _labAssets[id];
    if (asset == null) {
      return;
    }
    setState(() => _loadingPhoto = true);
    try {
      final data = await rootBundle.load(asset);
      await _applyLoadedBytes(data.buffer.asUint8List(), path: asset);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error))),
      );
    } finally {
      if (mounted && _loadingPhoto) {
        setState(() => _loadingPhoto = false);
      }
    }
  }

  Future<void> _applyLoadedBytes(Uint8List bytes,
      {required String path}) async {
    final profile = _deviceProfile ??
        await ref.read(deviceCapabilityManagerProvider).resolve();
    _deviceProfile ??= profile;
    ref.read(beautyEngineControllerProvider)
      ..deviceProfile = profile
      ..clearDragGpuPreview();

    // Normalização, RGBA e downscale no isolate. Na isolate da interface
    // isto prende o ecrã no Android real antes de a foto aparecer.
    final loaded = await BeautyImageLoader.loadEditor(
      bytes: bytes,
      profilePreviewMaxEdge: profile.previewMaxEdge,
      bodyOnly: widget.bodyOnly,
    );
    final source = loaded.source;
    final previewSource = loaded.preview;

    if (!mounted) {
      return;
    }
    _compareHold.value = false;
    setState(() {
      _imageBytes = source.bytes;
      _disposePreviewImage();
      _disposeOriginalPreviewImage();
      _imagePath = path;
      _source = source;
      _previewSource = previewSource;
      _cachedFace = null;
      _detectedFaces = const [];
      _selectedFaceIndex = 0;
      _cachedPose = null;
      _cachedPersonMask = null;
      _landmarksReady = false;
      _recognitionNoticeShown = false;
      _lastApplyMs = null;
      _compareHeld = false;
      _params = BeautyAdjustmentsPanel.initialParams(linkEyes: _linkEyes);
      _brushHistory.clear();
      _activeStrokePoints.clear();
      _brushMode = false;
      _viewerTransform.value = Matrix4.identity();
    });
    ref.read(beautyEngineControllerProvider).manualBrushField = null;
    ref.read(beautyEngineControllerProvider).invalidateRenderStageCache();
    await _loadInitialPreviewImage(previewSource);
    if (!mounted) {
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }
    _schedulePreview();
  }

  void _syncBrushFieldToController() {
    final controller = ref.read(beautyEngineControllerProvider);
    final preview = _previewSource;
    if (preview == null || _brushHistory.strokes.isEmpty) {
      controller.manualBrushField = null;
      return;
    }
    final size = Size(preview.width.toDouble(), preview.height.toDouble());
    controller.manualBrushField = _brushHistory.buildField(
      imageSize: size,
      builder: _brushBuilder,
    );
  }

  void _rebuildBrushForExport() {
    final controller = ref.read(beautyEngineControllerProvider);
    final source = _source;
    if (source == null || _brushHistory.strokes.isEmpty) {
      controller.manualBrushField = null;
      return;
    }
    // Traços em UV normalizado → reconstruir na resolução full.
    final size = Size(source.width.toDouble(), source.height.toDouble());
    controller.manualBrushField = _brushHistory.buildField(
      imageSize: size,
      builder: const BrushWarpFieldBuilder(gridWidth: 128, gridHeight: 128),
    );
  }

  Offset? _localToNormalized(Offset localInImageBox) {
    final box =
        _previewImageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return null;
    }
    return _coordMapper.normalizedInImageBox(
      localPosition: localInImageBox,
      boxSize: box.size,
    );
  }

  void _onBrushStart(Offset local) {
    final uv = _localToNormalized(local);
    if (uv == null) {
      return;
    }
    setState(() {
      _activeStrokePoints
        ..clear()
        ..add(uv);
    });
  }

  void _onBrushUpdate(Offset local) {
    final uv = _localToNormalized(local);
    if (uv == null || _activeStrokePoints.isEmpty) {
      return;
    }
    final last = _activeStrokePoints.last;
    if ((uv - last).distance < 0.004) {
      return;
    }
    setState(() => _activeStrokePoints.add(uv));
  }

  void _onBrushEnd() {
    if (_activeStrokePoints.isEmpty) {
      return;
    }
    final points = List<Offset>.from(_activeStrokePoints);
    // Expand/pinch com um toque: duplicar ponto para o builder.
    if (points.length == 1 &&
        (_brushTool == WarpBrushMode.expand ||
            _brushTool == WarpBrushMode.pinch ||
            _brushTool == WarpBrushMode.restore)) {
      points.add(points.first);
    }
    if (points.length < 2 && _brushTool == WarpBrushMode.push) {
      _activeStrokePoints.clear();
      return;
    }
    _brushHistory.add(
      WarpStroke(
        points: points,
        radiusNormalized: _brushRadius,
        strength: _brushStrength,
        mode: _brushTool,
      ),
    );
    _activeStrokePoints.clear();
    _syncBrushFieldToController();
    _schedulePreview();
  }

  void _onParamChangeStart(String key, double value) {
    ref.read(beautyEngineControllerProvider).clearDragGpuPreview();
  }

  void _onParamChanged(String key, double value) {
    setState(() {
      _params[key] = value;
      _debugActiveToolKey = key;
    });
    _schedulePreview();
  }

  /// Telemetria uma vez por gesto. O frame do arrasto já é a cadeia; soltar
  /// não pede outro, senão o efeito parecia só «aplicar» ao levantar o dedo.
  void _onParamChangeEnd(String key, double value) {
    unawaited(
      _sessionReporter.logEvent(
        'preview_apply',
        metadata: {
          'face_count': _detectedFaces.length,
          'selected_face_index': _selectedFaceIndex,
          'tool_key': key,
          'value': value,
          if (_lastApplyMs != null) 'apply_ms': _lastApplyMs,
        },
      ),
    );
  }

  void _onLinkEyesChanged(bool value) {
    setState(() {
      _linkEyes = value;
      _params['link_eyes'] = value ? 1 : 0;
    });
    _schedulePreview();
  }

  void _schedulePreview() {
    if (_source == null) {
      return;
    }

    // Rosto e corpo: dispara já e coalesca se ainda estiver a processar
    // (sensação Meitu). Um debounce só actualizava quando o dedo parava; os
    // caches dos Fields e da trava fazem o arrasto só reescalar.
    if (_processing) {
      _previewQueued = true;
      return;
    }
    unawaited(_processPreview());
  }

  Future<void> _ensureLandmarks() async {
    if (_landmarksReady || _previewSource == null) {
      return;
    }
    final controller = ref.read(beautyEngineControllerProvider);
    controller.faceLandmarkThrottle.reset();
    controller.poseLandmarkThrottle.reset();
    controller.personMaskThrottle.reset();
    final preview = _previewSource!;
    final faces = widget.bodyOnly
        ? <FaceMeshResult>[]
        : await controller.detectAllFaces(preview);
    final pose = await controller.detectPose(preview);
    // A máscara abre um shader que no telemóvel pode falhar. O rosto e a
    // pose já ficam guardados: se a máscara lançar, o slider ainda deforma.
    _detectedFaces = faces;
    _selectedFaceIndex =
        faces.isEmpty ? 0 : MultiFaceDetection.indexOfLargest(faces);
    _cachedFace = faces.isEmpty ? null : faces[_selectedFaceIndex];
    _cachedPose = pose;
    _landmarksReady = true;
    try {
      _cachedPersonMask = await controller.detectPersonMask(preview);
    } catch (error) {
      _cachedPersonMask = null;
      debugPrint('person mask: $error');
    }
    if (!widget.bodyOnly && _cachedFace != null) {
      try {
        final faceParts = await controller.detectFaceParts(preview);
        await controller.assessImageQuality(
          source: preview,
          face: _cachedFace,
          faceParts: faceParts,
        );
      } catch (error) {
        debugPrint('face parts: $error');
      }
    }
    if (kDebugMode && widget.bodyOnly) {
      final legPoints = pose == null
          ? 'sem pose'
          : [
              for (final l in pose.landmarks)
                if (const {11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28}
                    .contains(l.index))
                  '${l.index}:(${l.normalized.dx.toStringAsFixed(3)},'
                      '${l.normalized.dy.toStringAsFixed(3)}) '
                      'v${l.visibility.toStringAsFixed(2)}',
            ].join(' ');
      debugPrint(
        '[BodyLegs] $legPoints indisponível=$_unavailableBodyTools',
      );
    }
  }

  void _selectFace(int index) {
    if (index < 0 ||
        index >= _detectedFaces.length ||
        index == _selectedFaceIndex) {
      return;
    }
    final controller = ref.read(beautyEngineControllerProvider);
    controller.clearDragGpuPreview();
    setState(() {
      _selectedFaceIndex = index;
      _cachedFace = _detectedFaces[index];
    });
    controller.invalidateRenderStageCache();
    unawaited(_reassessQualityForSelectedFace());
    _schedulePreview();
  }

  Future<void> _reassessQualityForSelectedFace() async {
    final source = _previewSource;
    final face = _cachedFace;
    if (source == null || face == null || widget.bodyOnly) {
      return;
    }
    final controller = ref.read(beautyEngineControllerProvider);
    final faceParts = await controller.detectFaceParts(source);
    await controller.assessImageQuality(
      source: source,
      face: face,
      faceParts: faceParts,
    );
    if (mounted) {
      setState(() {});
    }
  }

  bool _warpSlidersActive(Map<String, double> params) {
    for (final stage in BeautyEngineController.faceWarpChainStages) {
      for (final key in stage.parameters) {
        if ((params[key] ?? 0).abs() > 1e-6) {
          return true;
        }
      }
    }
    return BodyWarpChain.hasActive(params);
  }

  bool _sameRgba(Uint8List a, Uint8List b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  Map<String, double> _gatedParams(BeautyEngineController controller) {
    final params = BodyWarpChain.gatePaidFeatures(
      _params,
      allowed: widget.bodyOnly && ref.read(bodyBackgroundLockAllowedProvider),
    );
    // Lab e pré-produção: sliders crus enquanto o V3 ainda está sendo calibrado.
    if (widget.labMode || FaceWarpV3Rollout.preProductionForceFull) {
      return Map<String, double>.of(params);
    }
    return controller.applyToolGating(params);
  }

  void _showBackgroundLockPaywall() {
    unawaited(showExclusiveFeatureOffer(context, ref));
  }

  /// Ferramentas de corpo que a pose detectada não deixa usar. Antes da
  /// detecção acabar, nenhuma (o painel não pisca cinzento ao abrir).
  Set<String> get _unavailableBodyTools {
    final preview = _previewSource;
    if (!widget.bodyOnly || !_landmarksReady || preview == null) {
      return const {};
    }
    return BodyWarpChain.unavailableKeys(
      pose: _cachedPose,
      imageSize: Size(preview.width.toDouble(), preview.height.toDouble()),
    );
  }

  void _showUnavailableTool(String key) {
    final message = switch (key) {
      BodyWarpChain.armsKey => BodyReshapeLabels.armsNotRecognized,
      BodyWarpChain.chestKey => BodyReshapeLabels.chestNotRecognized,
      BodyWarpChain.shouldersKey => BodyReshapeLabels.shouldersNotRecognized,
      BodyWarpChain.neckKey => BodyReshapeLabels.neckNotRecognized,
      _ when BodyWarpChain.isLegKey(key) => BodyReshapeLabels.legsNotRecognized,
      _ => null,
    };
    if (message == null) {
      return;
    }
    _bodyNoticeTimer?.cancel();
    setState(() => _bodyNotice = message);
    _bodyNoticeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() => _bodyNotice = null);
      }
    });
  }

  void _showProToolPaywall(String _) {
    unawaited(showExclusiveFeatureOffer(context, ref));
  }

  Widget _labPhotoPanel() {
    return Material(
      color: Colors.black.withValues(alpha: 0.62),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Wrap(
          spacing: 4,
          children: [
            for (final id in _labAssets.keys)
              TextButton(
                onPressed: () => unawaited(_loadV2LabPhoto(id)),
                child: Text(
                  'Lab $id',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// O slider mexe o número mesmo quando o reconhecimento veio vazio. Sem
  /// este aviso a foto fica igual e parece que o efeito não existe.
  void _showMissingRecognition() {
    if (!mounted || _recognitionNoticeShown || widget.bodyOnly || !_landmarksReady) {
      return;
    }
    if (_cachedFace != null || !_paramsNeedFaceOrSkin(_params)) {
      return;
    }
    _recognitionNoticeShown = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(BeautyEngineLabels.faceNotDetectedHint),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _processPreview() async {
    if (_source == null || _previewSource == null) {
      return;
    }

    if (_processing) {
      _previewQueued = true;
      return;
    }
    _processing = true;

    final stopwatch = Stopwatch()..start();

    try {
      final controller = ref.read(beautyEngineControllerProvider);
      await _ensureLandmarks();

      final settled = _gatedParams(controller);
      final frame = await controller.renderPreview(
        source: _previewSource!,
        pipeline:
            ProcessingPipeline(overrides: Map<String, double>.of(settled)),
        face: _cachedFace,
        pose: _cachedPose,
        personMask: _cachedPersonMask,
      );

      final preview = _previewSource!;
      final expectedBytes = preview.width * preview.height * 4;
      if (frame.bytes.length != expectedBytes ||
          frame.width != preview.width ||
          frame.height != preview.height) {
        return;
      }
      if (_previewImage != null &&
          _warpSlidersActive(settled) &&
          _sameRgba(frame.bytes, preview.bytes)) {
        _showMissingRecognition();
        return;
      }

      final generation = ++_previewImageGeneration;
      final image = await PreviewImageDecoder.fromRgba(
        frame.bytes,
        frame.width,
        frame.height,
      );
      if (!mounted || generation != _previewImageGeneration) {
        image.dispose();
        return;
      }

      stopwatch.stop();
      final profile = controller.profiler.snapshot();
      // Benchmark por estágio (Sprint 0): agrega p50/p95 e loga a cada 20
      // frames — base de comparação para as migrações CPU→GPU.
      final benchmark = ref.read(beautyBenchmarkProvider);
      benchmark.record(profile);
      if (benchmark.sampleCount % 20 == 0) {
        benchmark.logSummary();
      }

      if (!mounted) {
        return;
      }

      final needsFace = _paramsNeedFaceOrSkin(_params);
      if (_cachedFace == null && needsFace) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(BeautyEngineLabels.faceNotDetectedHint),
            duration: Duration(seconds: 3),
          ),
        );
      }

      _adoptPreviewImage(image);
      setState(() {
        _lastApplyMs = profile.totalMs > 0
            ? profile.totalMs
            : stopwatch.elapsedMilliseconds;
        _lastBodyWarpPlan = controller.lastBodyWarpPlan;
      });
      // A sessão GPU só cai no frame seguinte. Dispô-la no mesmo frame em
      // que a foto nova entra deixava a vista do iOS deslocada, com uma
      // faixa preta na esquerda.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref.read(beautyEngineControllerProvider).clearDragGpuPreview();
      });
    } catch (error, stackTrace) {
      unawaited(_errorReporter.report(
        error,
        context: 'adjustments_preview',
        stackTrace: stackTrace,
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(error))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _processing = false);
        if (_previewQueued) {
          _previewQueued = false;
          _schedulePreview();
        }
      } else {
        _processing = false;
        _previewQueued = false;
      }
    }
  }

  String? _firstActiveFaceWarpKey() {
    if ((_params['head'] ?? 0).abs() > 0.001) {
      return 'head';
    }
    if ((_params['eyebrow_height'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_height_left'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_height_right'] ?? 0).abs() > 0.001) {
      return 'eyebrow_height';
    }
    if ((_params['eyebrow_width'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_width_left'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_width_right'] ?? 0).abs() > 0.001) {
      return 'eyebrow_width';
    }
    if ((_params['eyebrow_end'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_end_left'] ?? 0).abs() > 0.001 ||
        (_params['eyebrow_end_right'] ?? 0).abs() > 0.001) {
      return 'eyebrow_end';
    }
    if ((_params['eye_size'] ?? 0).abs() > 0.001 ||
        (_params['eye_size_left'] ?? 0).abs() > 0.001 ||
        (_params['eye_size_right'] ?? 0).abs() > 0.001) {
      return 'eye_size';
    }
    if ((_params['eye_height'] ?? 0).abs() > 0.001 ||
        (_params['eye_height_left'] ?? 0).abs() > 0.001 ||
        (_params['eye_height_right'] ?? 0).abs() > 0.001) {
      return 'eye_height';
    }
    if ((_params['eye_width'] ?? 0).abs() > 0.001 ||
        (_params['eye_width_left'] ?? 0).abs() > 0.001 ||
        (_params['eye_width_right'] ?? 0).abs() > 0.001) {
      return 'eye_width';
    }
    if ((_params['eye_length'] ?? 0).abs() > 0.001 ||
        (_params['eye_length_left'] ?? 0).abs() > 0.001 ||
        (_params['eye_length_right'] ?? 0).abs() > 0.001) {
      return 'eye_length';
    }
    if ((_params['eye_distance'] ?? 0).abs() > 0.001 ||
        (_params['eye_distance_left'] ?? 0).abs() > 0.001 ||
        (_params['eye_distance_right'] ?? 0).abs() > 0.001) {
      return 'eye_distance';
    }
    if ((_params['eye_puffy'] ?? 0) > 0.001 ||
        (_params['eye_puffy_left'] ?? 0) > 0.001 ||
        (_params['eye_puffy_right'] ?? 0) > 0.001) {
      return 'eye_puffy';
    }
    if ((_params['nose_size'] ?? 0).abs() > 0.001) {
      return 'nose_size';
    }
    if ((_params['nose_lift'] ?? 0).abs() > 0.001) {
      return 'nose_lift';
    }
    if ((_params['nose_ala'] ?? 0).abs() > 0.001 ||
        (_params['nose_ala_left'] ?? 0).abs() > 0.001 ||
        (_params['nose_ala_right'] ?? 0).abs() > 0.001) {
      return 'nose_ala';
    }
    if ((_params['nose_bridge'] ?? 0).abs() > 0.001) {
      return 'nose_bridge';
    }
    if ((_params['lip_size'] ?? 0).abs() > 0.001) {
      return 'lip_size';
    }
    if ((_params['lip_width'] ?? 0).abs() > 0.001) {
      return 'lip_width';
    }
    if ((_params['lip_height'] ?? 0).abs() > 0.001) {
      return 'lip_height';
    }
    if ((_params['lip_angle'] ?? 0).abs() > 0.001) {
      return 'lip_angle';
    }
    if ((_params['lip_plump'] ?? 0).abs() > 0.001 ||
        (_params['lip_plump_upper'] ?? 0).abs() > 0.001 ||
        (_params['lip_plump_lower'] ?? 0).abs() > 0.001) {
      return 'lip_plump';
    }
    if ((_params['lip_smile'] ?? 0).abs() > 0.001) {
      return 'lip_smile';
    }
    for (final key in FaceFilterPipeline.faceWarpParameterKeys) {
      if ((_params[key] ?? 0).abs() > 0.001) {
        return key;
      }
    }
    if ((_params['cheekbone_left'] ?? 0).abs() > 0.001 ||
        (_params['cheekbone_right'] ?? 0).abs() > 0.001) {
      return 'cheekbone';
    }
    if ((_params['v_chin_left'] ?? 0).abs() > 0.001 ||
        (_params['v_chin_right'] ?? 0).abs() > 0.001) {
      return 'v_chin';
    }
    if ((_params['v_shape_left'] ?? 0).abs() > 0.001 ||
        (_params['v_shape_right'] ?? 0).abs() > 0.001) {
      return 'v_shape';
    }
    if ((_params['jaw_angle_left'] ?? 0).abs() > 0.001 ||
        (_params['jaw_angle_right'] ?? 0).abs() > 0.001) {
      return 'jaw_angle';
    }
    return FaceFilterPipeline.faceWarpParameterKeys.first;
  }

  bool _paramsNeedFaceOrSkin(Map<String, double> params) {
    const faceAndSkinKeys = {
      'head',
      'eyebrow_height',
      'eyebrow_width',
      'eyebrow_end',
      'eye_size',
      'eye_height',
      'eye_width',
      'eye_length',
      'eye_distance',
      'eye_puffy',
      'nose_size',
      'nose_lift',
      'nose_ala',
      'nose_bridge',
      'lip_size',
      'lip_width',
      'lip_height',
      'lip_angle',
      'lip_plump',
      'lip_smile',
      'hairline',
      'jaw',
      'jaw_angle',
      'chin',
      'v_chin',
      'v_shape',
      'cheekbone',
      'skin_smooth',
      'skin_whitening',
      'remove_acne',
      'remove_wrinkles',
      'remove_dark_circles',
      'skin_shine',
      'teeth_whitening',
      'blush',
      'contour',
      'eyebrows',
      'eyelashes',
      'iris_enhance',
    };
    for (final key in faceAndSkinKeys) {
      if (key == 'chin' ||
          key == 'hairline' ||
          key == 'head' ||
          key == 'nose_size' ||
          key == 'nose_lift') {
        if ((params[key] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'jaw_angle') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['jaw_angle_left'] ?? 0).abs() > 0 ||
            (params['jaw_angle_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eyebrow_height') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eyebrow_height_left'] ?? 0).abs() > 0 ||
            (params['eyebrow_height_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eyebrow_width') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eyebrow_width_left'] ?? 0).abs() > 0 ||
            (params['eyebrow_width_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eyebrow_end') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eyebrow_end_left'] ?? 0).abs() > 0 ||
            (params['eyebrow_end_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_size') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eye_size_left'] ?? 0).abs() > 0 ||
            (params['eye_size_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_height') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eye_height_left'] ?? 0).abs() > 0 ||
            (params['eye_height_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_width') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eye_width_left'] ?? 0).abs() > 0 ||
            (params['eye_width_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_length') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eye_length_left'] ?? 0).abs() > 0 ||
            (params['eye_length_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_distance') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['eye_distance_left'] ?? 0).abs() > 0 ||
            (params['eye_distance_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'eye_puffy') {
        if ((params[key] ?? 0) > 0 ||
            (params['eye_puffy_left'] ?? 0) > 0 ||
            (params['eye_puffy_right'] ?? 0) > 0) {
          return true;
        }
        continue;
      }
      if (key == 'nose_ala') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['nose_ala_left'] ?? 0).abs() > 0 ||
            (params['nose_ala_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'v_chin') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['v_chin_left'] ?? 0).abs() > 0 ||
            (params['v_chin_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'v_shape') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['v_shape_left'] ?? 0).abs() > 0 ||
            (params['v_shape_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if (key == 'cheekbone') {
        if ((params[key] ?? 0).abs() > 0 ||
            (params['cheekbone_left'] ?? 0).abs() > 0 ||
            (params['cheekbone_right'] ?? 0).abs() > 0) {
          return true;
        }
        continue;
      }
      if ((params[key] ?? 0) > 0) {
        return true;
      }
    }
    return false;
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.contains('init_failed') ||
        text.contains('libmediapipe_tasks_vision_jni.so')) {
      return 'MediaPipe indisponível neste dispositivo.';
    }
    if (text.contains('detect_failed') ||
        text.contains('image_decode_failed')) {
      return 'Não foi possível processar esta foto.';
    }
    return 'Erro ao aplicar ajuste: $error';
  }

  Future<void> _saveEdit() async {
    final source = _source;
    final originalBytes = _imageBytes;
    final imagePath = _imagePath;
    if (source == null ||
        originalBytes == null ||
        imagePath == null ||
        _processing ||
        _saving) {
      return;
    }

    if (!ref.read(authStateProvider).isAuthenticated) {
      final plansOn = ref.read(enablePlansProvider).valueOrNull == true;
      if (plansOn) {
        await Navigator.of(context).pushNamed(
          '/account-required',
          arguments: const AccountRequiredArgs(forSave: true),
        );
        return;
      }
      setState(() => _saving = true);
      try {
        final controller = ref.read(beautyEngineControllerProvider);
        _rebuildBrushForExport();
        final editedBytes = await controller.exportJpeg(
          source: source,
          pipeline: ProcessingPipeline(
            overrides: Map<String, double>.of(_gatedParams(controller)),
          ),
          quality: 92,
        );
        _syncBrushFieldToController();
        final saved = await saveBytesToGallery(editedBytes);
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved
                  ? 'Foto guardada na galeria'
                  : 'Não foi possível salvar a edição. Tente novamente.',
            ),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_saveErrorMessage(error))),
        );
      }
      return;
    }

    setState(() => _saving = true);
    try {
      final controller = ref.read(beautyEngineControllerProvider);
      _rebuildBrushForExport();
      final editedBytes = await controller.exportJpeg(
        source: source,
        pipeline: ProcessingPipeline(
          overrides: Map<String, double>.of(_gatedParams(controller)),
        ),
        quality: 92,
      );
      // Restaura campo do pincel na resolução de preview.
      _syncBrushFieldToController();

      final result =
          await ref.read(manualEditRepositoryProvider).saveEditedImage(
                editedJpeg: editedBytes,
                originalBytes: originalBytes,
                clientRequestId: const Uuid().v4(),
              );

      await trackAcceptedEdit(
        ref,
        editId: result.editId,
        operationType: 'manual_edit',
        status: 'completed',
      );

      unawaited(
        _sessionReporter.logEvent(
          'export_save',
          metadata: {'body_only': widget.bodyOnly},
        ),
      );

      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/comparison',
        (route) => route.settings.name == '/home' || route.isFirst,
        arguments: <String, dynamic>{
          'editId': result.editId,
          'before': imagePath,
        },
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_saveErrorMessage(error))),
      );
    }
  }

  String _saveErrorMessage(Object error) {
    final storageMessage = storageLimitMessageFromError(error);
    if (storageMessage != null) return storageMessage;
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        return data['error'] as String;
      }
    }
    return 'Não foi possível salvar a edição. Tente novamente.';
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(faceWarpV3RolloutAppliedProvider);

    if (_saving) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Salvando na sua galeria...'),
            ],
          ),
        ),
      );
    }

    final noImage = _previewImage == null && _imageBytes == null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : BrandVisual.navy;

    return Scaffold(
      backgroundColor:
          noImage ? (isDark ? BrandVisual.navy : Colors.white) : null,
      extendBodyBehindAppBar: noImage,
      appBar: AppBar(
        backgroundColor: noImage ? Colors.transparent : null,
        surfaceTintColor: noImage ? Colors.transparent : null,
        shadowColor: noImage ? Colors.transparent : null,
        elevation: noImage ? 0 : null,
        scrolledUnderElevation: noImage ? 0 : null,
        forceMaterialTransparency: noImage,
        foregroundColor: noImage ? onSurface : null,
        title: noImage
            ? null
            : Text(
                widget.bodyOnly
                    ? 'Ajustar corpo'
                    : BeautyEngineLabels.beautyEditorTitle,
              ),
        actions: [
          if (_imageBytes != null) ...[
            IconButton(
              tooltip: 'Selecionar foto',
              onPressed: _loadingPhoto ? null : _pickImage,
              icon: const Icon(Icons.photo_library_outlined),
            ),
            IconButton(
              tooltip: 'Salvar edição',
              onPressed: _processing ? null : _saveEdit,
              icon: const Icon(Icons.check_rounded),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (noImage) ...[
                  Positioned.fill(child: BrandBlueWash(isDark: isDark)),
                  Positioned.fill(
                    child: SafeArea(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          24,
                          kToolbarHeight,
                          24,
                          16,
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.bodyOnly
                                        ? 'Ajustar corpo'
                                        : BeautyEngineLabels.beautyEditorTitle,
                                    textAlign: TextAlign.center,
                                    style: BrandVisual.title(
                                      size: 30,
                                      color: onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: BrandSparkle(
                                    size: 16,
                                    color: BrandVisual.blue,
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(top: 16, left: 4),
                                  child: BrandSparkle(
                                    size: 11,
                                    color: BrandVisual.blue,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              widget.bodyOnly
                                  ? BeautyEngineLabels.beautyEditorBodyEmptyHint
                                  : BeautyEngineLabels.beautyEditorEmptyHint,
                              textAlign: TextAlign.center,
                              style: BrandVisual.text(
                                size: 15,
                                color: onSurface.withValues(alpha: 0.62),
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (_loadingPhoto)
                              Padding(
                                padding: const EdgeInsets.only(top: 28),
                                child: Column(
                                  children: [
                                    const CircularProgressIndicator(),
                                    const SizedBox(height: 16),
                                    Text(
                                      'A carregar a foto',
                                      style: BrandVisual.text(
                                        size: 15,
                                        color: onSurface.withValues(alpha: 0.72),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              PhotoPickCard(onTap: _pickImage),
                            if (kDebugMode) ...[
                              const SizedBox(height: 20),
                              Text(
                                widget.bodyOnly
                                    ? 'Lab de corpo — fotos de teste'
                                    : 'Device Lab V2 — fotos de teste',
                                textAlign: TextAlign.center,
                                style: BrandVisual.text(
                                  size: 13,
                                  color: onSurface.withValues(alpha: 0.5),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final id in _labAssets.keys)
                                    FilledButton(
                                      onPressed: () =>
                                          unawaited(_loadV2LabPhoto(id)),
                                      child: Text('Lab $id'),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // A imagem fica num box do tamanho exato do fit, para
                        // que o toque do pincel mapeie 1:1 em UV.
                        final preview = _previewSource;
                        final fitted = preview == null
                            ? constraints.biggest
                            : _coordMapper.fittedImageSize(
                                imageSize: Size(
                                  preview.width.toDouble(),
                                  preview.height.toDouble(),
                                ),
                                viewportSize: constraints.biggest,
                              );
                        return InteractiveViewer(
                          transformationController: _viewerTransform,
                          minScale: 0.5,
                          maxScale: 4,
                          panEnabled: !_brushMode,
                          scaleEnabled: !_brushMode,
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _compareHold,
                            builder: (context, showOriginal, _) {
                              final image = SizedBox(
                                key: _previewImageKey,
                                width: fitted.width,
                                height: fitted.height,
                                child: RepaintBoundary(
                                  child: showOriginal
                                      ? _originalPreviewImage == null
                                          ? const Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            )
                                          : BeautyRgbaPreview(
                                              image: _originalPreviewImage!,
                                              fit: BoxFit.fill,
                                            )
                                      : _previewImage == null
                                          ? const Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            )
                                          : BeautyRgbaPreview(
                                              image: _previewImage!,
                                              fit: BoxFit.fill,
                                            ),
                                ),
                              );
                              return Center(
                                child: _brushMode
                                    ? GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onPanStart: (d) =>
                                            _onBrushStart(d.localPosition),
                                        onPanUpdate: (d) =>
                                            _onBrushUpdate(d.localPosition),
                                        onPanEnd: (_) => _onBrushEnd(),
                                        child: image,
                                      )
                                    : Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          image,
                                          if (!widget.bodyOnly &&
                                              !showOriginal &&
                                              _detectedFaces.length > 1 &&
                                              preview != null)
                                            FaceSelectionOverlay(
                                              faces: _detectedFaces,
                                              selectedIndex: _selectedFaceIndex,
                                              imageSize: Size(
                                                preview.width.toDouble(),
                                                preview.height.toDouble(),
                                              ),
                                              boxSize: fitted,
                                              onSelected: _selectFace,
                                            ),
                                        ],
                                      ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                if (_detectedFaces.length > 1 &&
                    !widget.bodyOnly &&
                    !_processing &&
                    _previewImage != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          BeautyEngineLabels.multiFaceSelectHint(
                            _detectedFaces.length,
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                if (widget.bodyOnly && _imageBytes != null && !_brushMode)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 10,
                    child: Center(
                      child: BodyBackgroundLockPill(
                        value: BodyWarpChain.backgroundLockRequested(_params),
                        allowed: ref.watch(bodyBackgroundLockAllowedProvider),
                        enabled: _source != null,
                        onChanged: (on) => _onParamChanged(
                          BodyWarpChain.backgroundLockKey,
                          on ? 1 : 0,
                        ),
                        onLocked: _showBackgroundLockPaywall,
                      ),
                    ),
                  ),
                if (_imageBytes != null && !_brushMode)
                  Positioned(
                    right: 12,
                    bottom: 10,
                    child: _CompareHoldButton(
                      key: const ValueKey('compare_hold'),
                      onHold: (holding) {
                        // Sem setState: no Android reconstruir o botão no
                        // pointer down cancela o toque e a original não fica.
                        _compareHeld = holding;
                        if (_compareHold.value != holding) {
                          _compareHold.value = holding;
                        }
                      },
                    ),
                  ),
                if (_bodyNotice != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: _BodyNotice(message: _bodyNotice!),
                      ),
                    ),
                  ),
                if (_processing || _loadingPhoto)
                  const Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      color: AppColors.primary,
                    ),
                  ),
                if (widget.labMode &&
                    _imageBytes != null &&
                    !_compareHold.value)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: ParityChecklistPanel(params: _params),
                    ),
                  ),
                if (kDebugMode)
                  Positioned(
                    top: widget.labMode &&
                            _imageBytes != null &&
                            !_compareHold.value
                        ? 168
                        : 12,
                    left: 12,
                    child: _labPhotoPanel(),
                  ),
              ],
            ),
          ),
          if (_brushMode && widget.bodyOnly)
            _BrushToolbar(
              mode: _brushTool,
              radius: _brushRadius,
              strength: _brushStrength,
              onModeChanged: (m) => setState(() => _brushTool = m),
              onRadiusChanged: (v) => setState(() => _brushRadius = v),
              onStrengthChanged: (v) => setState(() => _brushStrength = v),
            )
          else ...[
            BeautyAdjustmentsPanel(
              params: _params,
              enabled: _source != null,
              linkEyes: _linkEyes,
              bodyWarpPlan: _lastBodyWarpPlan,
              bodyOnly: widget.bodyOnly,
              labMode: widget.labMode,
              gatePlan: widget.labMode ||
                      FaceWarpV3Rollout.preProductionForceFull
                  ? null
                  : ref.watch(beautyEngineControllerProvider).lastToolGatePlan,
              onParamChanged: _onParamChanged,
              onParamChangeStart: _onParamChangeStart,
              onParamChangeEnd: _onParamChangeEnd,
              onLinkEyesChanged: _onLinkEyesChanged,
              proToolsAllowed: widget.bodyOnly &&
                  ref.watch(bodyBackgroundLockAllowedProvider),
              onProToolLocked: _showProToolPaywall,
              unavailableToolKeys: _unavailableBodyTools,
              onUnavailableTool: _showUnavailableTool,
            ),
          ],
        ],
      ),
    );
  }
}

/// Aviso curto sobre a foto, como o do Meitu.
class _BodyNotice extends StatelessWidget {
  const _BodyNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('body_notice'),
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3),
      ),
    );
  }
}

/// Comparar sobre a foto: o dedo em baixo mostra a original, soltar volta
/// à editada. [Listener] não entra na arena de gestos, senão um movimento
/// mínimo cancela o toque e a original some.
class _CompareHoldButton extends StatelessWidget {
  const _CompareHoldButton({super.key, required this.onHold});

  final ValueChanged<bool> onHold;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Segure para ver a original',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onHold(true),
        onPointerUp: (_) => onHold(false),
        onPointerCancel: (_) => onHold(false),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.compare, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _BrushToolbar extends StatelessWidget {
  const _BrushToolbar({
    required this.mode,
    required this.radius,
    required this.strength,
    required this.onModeChanged,
    required this.onRadiusChanged,
    required this.onStrengthChanged,
  });

  final WarpBrushMode mode;
  final double radius;
  final double strength;
  final ValueChanged<WarpBrushMode> onModeChanged;
  final ValueChanged<double> onRadiusChanged;
  final ValueChanged<double> onStrengthChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      (WarpBrushMode.push, 'Empurrar', Icons.swipe_rounded),
                      (WarpBrushMode.pinch, 'Afinar', Icons.compress_rounded),
                      (WarpBrushMode.expand, 'Expandir', Icons.expand_rounded),
                      (
                        WarpBrushMode.restore,
                        'Restaurar',
                        Icons.history_rounded
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          selected: mode == entry.$1,
                          label: Text(entry.$2),
                          avatar: Icon(entry.$3, size: 18),
                          onSelected: (_) => onModeChanged(entry.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const SizedBox(width: 64, child: Text('Tamanho')),
                  Expanded(
                    child: Slider(
                      value: radius,
                      min: 0.03,
                      max: 0.2,
                      onChanged: onRadiusChanged,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 64, child: Text('Força')),
                  Expanded(
                    child: Slider(
                      value: strength,
                      min: 0.15,
                      max: 1.0,
                      onChanged: onStrengthChanged,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
