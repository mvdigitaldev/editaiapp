/// Câmera nativa do Editaí.
///
/// - iOS: AVFoundation + Core Image (prioridade de qualidade, até 48 MP,
///   lente ultra-angular 0,5×, nitidez/clareza nativa).
/// - Android: CameraX + Camera Extensions do Google (HDR/Noite automáticos
///   quando o aparelho suporta) + nitidez/clareza.
///
/// O preview é sempre entregue em retrato; a foto sai já em pé (orientação
/// aplicada nos pixels) e espelhada na câmera frontal, como o iPhone faz.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum EditaiFlashMode { off, auto, on }

class EditaiCameraException implements Exception {
  EditaiCameraException(this.code, [this.message]);

  /// `permission_denied`, `no_camera`, `not_open`, `capture_failed`…
  final String code;
  final String? message;

  @override
  String toString() => 'EditaiCameraException($code, $message)';
}

/// Informações da câmera aberta.
class EditaiCameraPreview {
  const EditaiCameraPreview({
    required this.textureId,
    required this.bufferWidth,
    required this.bufferHeight,
    required this.quarterTurns,
    required this.mirror,
    required this.isFront,
    required this.minZoom,
    required this.maxZoom,
    required this.hasFlash,
    this.enhancement,
    this.photoMegapixels,
    this.liveBeauty = false,
    this.nativePortrait = false,
    this.macroCapable = false,
  });

  factory EditaiCameraPreview.fromMap(Map<dynamic, dynamic> m) {
    return EditaiCameraPreview(
      textureId: (m['textureId'] as num).toInt(),
      bufferWidth: (m['width'] as num).toDouble(),
      bufferHeight: (m['height'] as num).toDouble(),
      quarterTurns: (m['quarterTurns'] as num?)?.toInt() ?? 0,
      mirror: m['mirror'] as bool? ?? false,
      isFront: m['isFront'] as bool? ?? false,
      minZoom: (m['minZoom'] as num?)?.toDouble() ?? 1,
      maxZoom: (m['maxZoom'] as num?)?.toDouble() ?? 1,
      hasFlash: m['hasFlash'] as bool? ?? false,
      enhancement: m['enhancement'] as String?,
      photoMegapixels: (m['photoMegapixels'] as num?)?.toDouble(),
      liveBeauty: m['liveBeauty'] as bool? ?? false,
      nativePortrait: m['nativePortrait'] as bool? ?? false,
      macroCapable: m['macroCapable'] as bool? ?? false,
    );
  }

  final int textureId;

  /// Tamanho do buffer que chega na textura (antes de girar).
  final double bufferWidth;
  final double bufferHeight;

  /// Quantos quartos de volta (horário) girar o buffer para ficar em pé.
  /// iOS: sempre 0 (o buffer já vem em retrato). Android: depende do sensor.
  final int quarterTurns;

  /// Espelhar o preview na horizontal (câmera frontal no Android).
  final bool mirror;
  final bool isFront;

  /// Zoom mínimo/máximo em "x" (0.5 = ultra-angular).
  final double minZoom;
  final double maxZoom;
  final bool hasFlash;

  /// Melhoria automática ativa: `auto`, `hdr` (Android Extensions) ou
  /// `quality` (iOS: fusão de várias fotos da Apple).
  final String? enhancement;

  /// Resolução da foto que será tirada, em megapixels (se conhecida).
  final double? photoMegapixels;

  /// Pele lisa/maquiagem aparecem no preview (iOS). No Android só na foto.
  final bool liveBeauty;

  /// O retrato usa o desfoque do próprio celular: profundidade real das
  /// câmeras no iPhone (com a abertura da barrinha) ou o modo Bokeh do
  /// fabricante no Android (aí a barrinha não muda a força).
  final bool nativePortrait;

  /// O celular tem macro de verdade (lente que foca a poucos centímetros,
  /// como a ultra-angular dos iPhone Pro).
  final bool macroCapable;

  /// Proporção largura/altura do preview já em pé.
  double get aspectRatio {
    final w = quarterTurns.isOdd ? bufferHeight : bufferWidth;
    final h = quarterTurns.isOdd ? bufferWidth : bufferHeight;
    return h == 0 ? 3 / 4 : w / h;
  }
}

/// Brilho da imagem (0–255) no momento: média, centro e borda.
class EditaiFrameStats {
  const EditaiFrameStats({
    required this.mean,
    required this.center,
    required this.edge,
    this.highlights,
    this.top,
    this.macro = false,
    this.macroNative = false,
  });

  final double mean;
  final double center;
  final double edge;

  /// Parte da imagem quase estourada (brilho > 235), 0–1.
  final double? highlights;

  /// Brilho do terço de cima (céu, janela atrás da pessoa).
  final double? top;

  /// Câmera focando bem de perto (foto macro).
  final bool macro;

  /// Macro de verdade do celular ligado agora (a lente macro assumiu).
  final bool macroNative;
}

/// O que a IA do aparelho (Vision no iOS, ML Kit no Android) viu na cena.
class EditaiSceneInfo {
  const EditaiSceneInfo({
    required this.labels,
    required this.faces,
    this.faceArea,
    this.eyesClosed,
    this.eyeClosure,
    this.horizonDegrees,
    this.feetCut = false,
    this.faceLuma,
  });

  factory EditaiSceneInfo.fromMap(Map<dynamic, dynamic> m) {
    final raw = (m['labels'] as List?) ?? const [];
    return EditaiSceneInfo(
      labels: [
        for (final l in raw)
          if (l is Map)
            (
              id: (l['id'] as String? ?? '').toLowerCase(),
              confidence: (l['confidence'] as num?)?.toDouble() ?? 0,
            ),
      ],
      faces: (m['faces'] as num?)?.toInt() ?? 0,
      faceArea: (m['faceArea'] as num?)?.toDouble(),
      eyesClosed: m['eyesClosed'] as bool?,
      eyeClosure: (m['eyeClosure'] as num?)?.toDouble(),
      horizonDegrees: (m['horizon'] as num?)?.toDouble(),
      feetCut: m['feetCut'] == true,
      faceLuma: (m['faceLuma'] as num?)?.toDouble(),
    );
  }

  /// Categorias (minúsculas) com confiança 0–1, da mais provável à menos.
  final List<({String id, double confidence})> labels;

  /// Quantos rostos aparecem.
  final int faces;

  /// Área do maior rosto em relação à imagem (0–1).
  final double? faceArea;

  /// Alguém de olhos fechados (null = não deu para saber).
  final bool? eyesClosed;

  /// Quanto os olhos estão fechados no pior rosto (0 aberto – 1 fechado).
  final double? eyeClosure;

  /// Inclinação do horizonte na imagem, em graus (só iOS, câmera traseira).
  final double? horizonDegrees;

  /// Pessoa de corpo inteiro com os pés fora da foto (câmera traseira).
  final bool feetCut;

  /// Brilho médio (0–255) dentro do maior rosto.
  final double? faceLuma;
}

/// Nota estética da foto (iOS 18+).
class EditaiAesthetics {
  const EditaiAesthetics({required this.score, required this.isUtility});

  /// -1 (ruim) a 1 (ótima).
  final double score;

  /// Foto "utilitária" (documento, print, recibo): a nota não se aplica.
  final bool isUtility;
}

class EditaiPhoto {
  const EditaiPhoto({
    required this.path,
    required this.width,
    required this.height,
    this.aesthetics,
  });

  final String path;
  final int width;
  final int height;
  final EditaiAesthetics? aesthetics;

  double get megapixels => width * height / 1e6;
}

class EditaiCamera {
  EditaiCamera._();

  static const _method = MethodChannel('com.editaiapp/editai_camera');
  static const _events = EventChannel('com.editaiapp/editai_camera/events');

  static Stream<EditaiFrameStats>? _stats;
  static Stream<EditaiSceneInfo>? _scene;
  static Stream<dynamic>? _raw;
  static int _requestSeq = 0;

  static Stream<dynamic> get _eventStream =>
      _raw ??= _events.receiveBroadcastStream().asBroadcastStream();

  /// O que está sendo fotografado (~1 vez por segundo).
  static Stream<EditaiSceneInfo> get scene {
    return _scene ??= _eventStream
        .where((e) => e is Map && e['type'] == 'scene')
        .map((e) => EditaiSceneInfo.fromMap(e as Map))
        .asBroadcastStream();
  }

  /// Brilho da cena ~3 vezes por segundo (enquanto a câmera está aberta).
  static Stream<EditaiFrameStats> get frameStats {
    return _stats ??=
        _eventStream.where((e) => e is Map && e['type'] == 'stats').map((e) {
      final m = e as Map;
      return EditaiFrameStats(
        mean: (m['mean'] as num).toDouble(),
        center: (m['center'] as num).toDouble(),
        edge: (m['edge'] as num).toDouble(),
        highlights: (m['highlights'] as num?)?.toDouble(),
        top: (m['top'] as num?)?.toDouble(),
        macro: m['macro'] == true || m['macro'] == 1,
        macroNative: m['macroNative'] == true || m['macroNative'] == 1,
      );
    }).asBroadcastStream();
  }

  /// Quais câmeras existem no aparelho.
  static Future<({bool back, bool front})> availableCameras() async {
    final m = await _invoke<Map>('availableCameras');
    return (
      back: m?['back'] as bool? ?? false,
      front: m?['front'] as bool? ?? false,
    );
  }

  /// Abre a câmera (pede permissão se preciso).
  ///
  /// [maxResolution]: usa a maior resolução do sensor (ex.: 48 MP).
  /// Sem ela, usa ~12–24 MP (mais rápido e arquivos menores).
  ///
  /// [faceModelPath]: caminho do `face_landmarker.task` do MediaPipe no
  /// disco. No iOS ele detecta olhos fechados com precisão.
  static Future<EditaiCameraPreview> open({
    required bool front,
    bool maxResolution = false,
    String? faceModelPath,
  }) async {
    final m = await _invoke<Map>('open', {
      'front': front,
      'maxResolution': maxResolution,
      'faceModelPath': faceModelPath,
    });
    if (m == null) throw EditaiCameraException('open_failed');
    return EditaiCameraPreview.fromMap(m);
  }

  static Future<void> close() => _invoke('close');

  static Future<void> setFlash(EditaiFlashMode mode) =>
      _invoke('setFlash', {'mode': mode.name});

  /// Zoom em "x" (0.5, 1, 2…), dentro de [minZoom, maxZoom].
  static Future<void> setZoom(double zoom) =>
      _invoke('setZoom', {'zoom': zoom});

  /// Pele lisa e maquiagem (0 = desligado, 1 = máximo). Aparece ao vivo e
  /// é aplicado igual na foto.
  /// [lipColor]: cor do batom (r, g, b de 0 a 1).
  static Future<void> setBeauty({
    double smooth = 0,
    double makeup = 0,
    ({double r, double g, double b}) lipColor = (r: 0.78, g: 0.30, b: 0.36),
  }) =>
      _invoke('setBeauty', {
        'smooth': smooth,
        'makeup': makeup,
        'lipR': lipColor.r,
        'lipG': lipColor.g,
        'lipB': lipColor.b,
      });

  /// Modo retrato: fundo desfocado atrás da pessoa. No iOS aparece ao vivo;
  /// no Android, só na foto.
  /// [strength] 0–1, como a abertura do iPhone: 0 = f/13 (bem suave),
  /// 1 = f/1.4 (fundo bem desfocado).
  static Future<void> setPortrait(bool enabled, {double strength = 0}) =>
      _invoke('setPortrait', {
        'enabled': enabled,
        'strength': strength.clamp(0.0, 1.0),
      });

  /// Foco e exposição no ponto tocado (0–1, como aparece na tela).
  static Future<void> setFocusPoint(double x, double y) =>
      _invoke('setFocusPoint', {'x': x, 'y': y});

  /// Tira a foto.
  ///
  /// [deviceRotation]: como a pessoa segura o celular, em graus no sentido
  /// anti-horário (0 = em pé, 90 = deitado com o topo à esquerda, 180, 270).
  /// [clarity]: 0–1, nitidez + clareza (contraste local) aplicada na foto.
  /// [colorMatrix]: filtro de cor igual ao `ColorFilter.matrix` do preview
  /// (20 valores, deslocamentos em 0–255), aplicado no nativo (rápido).
  /// [vignette]: 0–1, bordas escurecidas igual ao preview.
  /// [cropAspect]: lado menor ÷ lado maior para recortar a foto no centro
  /// (ex.: 9/16 = formato dos Stories, em pé ou deitada). 0 = sem recorte.
  /// [filmLook] (0–1): acabamento de filme só na foto — segura os brancos,
  /// lava um pouco os pretos e põe grão.
  /// [onCaptured]: chamado assim que o sensor terminou a captura (antes do
  /// processamento): a próxima foto já pode ser tirada.
  static Future<EditaiPhoto> takePicture({
    void Function()? onCaptured,
    int deviceRotation = 0,
    double clarity = 0,
    List<double>? colorMatrix,
    double vignette = 0,
    double cropAspect = 0,
    double filmLook = 0,
    List<double>? editaiGrade,
  }) async {
    final requestId = ++_requestSeq;
    StreamSubscription<dynamic>? sub;
    if (onCaptured != null) {
      sub = _eventStream
          .where((e) =>
              e is Map &&
              e['type'] == 'captured' &&
              e['requestId'] == requestId)
          .take(1)
          .listen((_) => onCaptured());
    }
    final Map? m;
    try {
      m = await _invoke<Map>('takePicture', {
        'requestId': requestId,
        'deviceRotation': deviceRotation,
        'clarity': clarity.clamp(0.0, 1.0),
        if (colorMatrix != null && colorMatrix.length == 20)
          'colorMatrix': colorMatrix,
        'vignette': vignette.clamp(0.0, 1.0),
        if (cropAspect > 0 && cropAspect < 1) 'cropAspect': cropAspect,
        if (filmLook > 0) 'filmLook': filmLook.clamp(0.0, 1.0),
        // "Filtro Editaí" (44 valores, ordem fixa definida no app).
        if (editaiGrade != null && editaiGrade.length == 44)
          'editaiGrade': editaiGrade,
      });
    } finally {
      // Se o aviso de "capturada" não veio (erro), libera do mesmo jeito.
      if (sub != null) {
        await sub.cancel();
      }
    }
    if (m == null) throw EditaiCameraException('capture_failed');
    final a = m['aesthetics'];
    return EditaiPhoto(
      path: m['path'] as String,
      width: (m['width'] as num).toInt(),
      height: (m['height'] as num).toInt(),
      aesthetics: a is Map
          ? EditaiAesthetics(
              score: (a['score'] as num).toDouble(),
              isUtility: a['isUtility'] as bool? ?? false,
            )
          : null,
    );
  }

  static Future<T?> _invoke<T>(String method, [Object? args]) async {
    try {
      return await _method.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw EditaiCameraException(e.code, e.message);
    } on MissingPluginException {
      throw EditaiCameraException('no_camera', 'Plugin indisponível');
    }
  }
}

/// Mostra o preview da câmera já em pé (gira/espelha conforme a plataforma).
class EditaiCameraView extends StatelessWidget {
  const EditaiCameraView({super.key, required this.preview});

  final EditaiCameraPreview preview;

  @override
  Widget build(BuildContext context) {
    Widget child = Texture(textureId: preview.textureId);
    if (preview.quarterTurns != 0) {
      child = RotatedBox(quarterTurns: preview.quarterTurns, child: child);
    }
    if (preview.mirror) {
      child = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(-1, 1, 1),
        child: child,
      );
    }
    return child;
  }
}
