import 'camera_tip.dart';
import 'scene_kind.dart';
import 'scene_signals.dart';

/// Decide qual dica (no máximo uma) mostrar, sem "piscar" na tela.
///
/// Regras:
/// - uma situação precisa durar [showAfter] para a dica aparecer;
/// - a dica some quando a situação some por [hideAfter];
/// - se a pessoa fecha no X, aquela dica fica quieta por [dismissCooldown];
/// - prioridade pela ordem de [CameraTipTrigger];
/// - aulas por cena ([CameraTipTrigger.isLesson]) ficam [lessonDuration] na
///   tela, somem sozinhas e só voltam depois de [lessonCooldown].
class TipEngine {
  TipEngine({
    this.showAfter = const Duration(milliseconds: 1200),
    this.hideAfter = const Duration(milliseconds: 900),
    this.dismissCooldown = const Duration(seconds: 30),
    this.tiltThresholdDegrees = 3.5,
    this.tiltOkDegrees = 1.5,
    this.darkLuma = 50,
    this.shakyThreshold = 0.35,
    this.lessonDuration = const Duration(seconds: 7),
    this.lessonCooldown = const Duration(minutes: 10),
    this.horizonThresholdDegrees = 3,
    this.selfieTooCloseArea = 0.24,
    this.selfieOkArea = 0.19,
    this.highZoom = 6,
    this.manyShots = 4,
  });

  /// Rosto ocupando mais que isso da imagem na selfie = celular perto demais
  /// (o rosto fica distorcido). Volta ao normal abaixo de [selfieOkArea].
  final double selfieTooCloseArea;
  final double selfieOkArea;

  /// Zoom a partir do qual a foto perde qualidade (zoom digital).
  final double highZoom;

  /// Fotos seguidas que disparam a sugestão criativa.
  final int manyShots;

  final Duration lessonDuration;
  final Duration lessonCooldown;
  final double horizonThresholdDegrees;

  final Duration showAfter;
  final Duration hideAfter;
  final Duration dismissCooldown;

  /// Acima disso o celular é considerado torto.
  final double tiltThresholdDegrees;

  /// Abaixo disso o celular é considerado reto (histerese).
  final double tiltOkDegrees;

  final double darkLuma;
  final double shakyThreshold;

  final Map<CameraTipTrigger, DateTime> _activeSince = {};
  final Map<CameraTipTrigger, DateTime> _dismissedAt = {};
  CameraTipTrigger? _current;
  DateTime? _currentClearSince;
  DateTime? _currentShownAt;
  CameraTipTrigger? _resolved;

  CameraTipTrigger? get current => _current;

  /// Problema que acabou de ser corrigido pela pessoa (lido uma vez só).
  CameraTipTrigger? takeResolved() {
    final r = _resolved;
    _resolved = null;
    return r;
  }

  /// Atualiza com a leitura mais recente e devolve a dica a mostrar.
  CameraTipTrigger? update(SceneSignals s, DateTime now) {
    final active = activeTriggers(s);

    for (final t in CameraTipTrigger.values) {
      if (active.contains(t)) {
        _activeSince.putIfAbsent(t, () => now);
      } else {
        _activeSince.remove(t);
      }
    }

    // Aula por cena: some sozinha depois de um tempo.
    final shownAt = _currentShownAt;
    if (_current != null &&
        _current!.isLesson &&
        shownAt != null &&
        now.difference(shownAt) >= lessonDuration) {
      dismiss(now);
    }

    // Um problema novo tem prioridade sobre uma aula na tela.
    if (_current != null && _current!.isLesson) {
      final problem = _firstReady(now, onlyProblems: true);
      if (problem != null) {
        _current = problem;
        _currentShownAt = now;
        _currentClearSince = null;
        return problem;
      }
    }

    // Mantém a dica atual enquanto a situação continua (ou até sumir de vez).
    if (_current != null) {
      if (active.contains(_current)) {
        _currentClearSince = null;
        return _current;
      }
      _currentClearSince ??= now;
      if (now.difference(_currentClearSince!) < hideAfter) return _current;
      if (!_current!.isLesson) _resolved = _current;
      _current = null;
      _currentClearSince = null;
    }

    final next = _firstReady(now);
    if (next != null) {
      _current = next;
      _currentShownAt = now;
    }
    return next;
  }

  CameraTipTrigger? _firstReady(DateTime now, {bool onlyProblems = false}) {
    for (final t in CameraTipTrigger.values) {
      if (onlyProblems && t.isLesson) continue;
      final since = _activeSince[t];
      if (since == null || now.difference(since) < showAfter) continue;
      final dismissed = _dismissedAt[t];
      final cooldown = t.isLesson ? lessonCooldown : dismissCooldown;
      if (dismissed != null && now.difference(dismissed) < cooldown) {
        continue;
      }
      return t;
    }
    return null;
  }

  /// Pessoa fechou a dica no X.
  void dismiss(DateTime now) {
    final t = _current;
    if (t == null) return;
    _dismissedAt[t] = now;
    _activeSince.remove(t);
    _current = null;
    _currentClearSince = null;
    _currentShownAt = null;
  }

  void reset() {
    _activeSince.clear();
    _current = null;
    _currentClearSince = null;
    _currentShownAt = null;
  }

  /// Contraluz: a luz forte está atrás da pessoa/assunto.
  ///
  /// O celular ajusta a exposição sozinho, então só comparar centro × borda
  /// falhava muito. Sinais usados (qualquer um basta):
  /// - rosto bem mais escuro que a cena;
  /// - muita área estourada (janela, céu) com o centro escuro;
  /// - borda bem mais clara que o centro (o critério antigo, mais solto);
  /// - parte de cima (céu/janela atrás da cabeça) estourada com rosto na foto.
  bool isBacklit(SceneSignals s) {
    final wasOn = _current == CameraTipTrigger.backlit ||
        _current == CameraTipTrigger.faceDark;
    // Histerese: depois de aparecer, precisa melhorar um pouco para sumir.
    final k = wasOn ? 1.12 : 1.0;
    final mean = s.meanLuma;
    final center = s.centerLuma;
    final edge = s.edgeLuma;
    final highlights = s.highlights ?? 0;
    final face = s.faceLuma;

    if (face != null && mean != null && s.faces > 0) {
      final ratio = face / (mean + 1);
      if (ratio < 0.62 * k && (highlights > 0.04 / k || mean > 110 / k)) {
        return true;
      }
      if (face < 70 * k && highlights > 0.08 / k) return true;
    }
    if (center != null && edge != null && edge > 0) {
      final ratio = center / edge;
      if (s.isFrontCamera) {
        if (center < 95 * k && ratio < 0.7 * k) return true;
      } else {
        if (edge > 150 / k && ratio < 0.62 * k) return true;
        if (highlights > 0.12 / k && center < 95 * k) return true;
      }
    }
    return false;
  }

  /// Situações presentes agora (sem tempo mínimo nem cooldown).
  Set<CameraTipTrigger> activeTriggers(SceneSignals s) {
    final result = <CameraTipTrigger>{};

    final tilt = s.tiltDegrees?.abs();
    if (tilt != null) {
      final wasTilted = _current == CameraTipTrigger.tilted;
      final limit = wasTilted ? tiltOkDegrees : tiltThresholdDegrees;
      // Até 25°: claramente uma foto "torta". Mais que isso é intencional.
      if (tilt > limit && tilt < 25) result.add(CameraTipTrigger.tilted);
    }

    final mean = s.meanLuma;
    if (mean != null && mean < darkLuma) {
      result.add(CameraTipTrigger.tooDark);
    } else if (!s.macro && isBacklit(s)) {
      result.add(
        s.isFrontCamera ? CameraTipTrigger.faceDark : CameraTipTrigger.backlit,
      );
    }

    if (s.shakiness > shakyThreshold) result.add(CameraTipTrigger.shaky);

    if (s.eyesClosed) result.add(CameraTipTrigger.eyesClosed);

    // Selfie com o celular colado no rosto (distorce nariz e testa).
    final area = s.faceArea;
    if (s.isFrontCamera && s.faces == 1 && area != null) {
      final wasClose = _current == CameraTipTrigger.selfieTooClose;
      final limit = wasClose ? selfieOkArea : selfieTooCloseArea;
      if (area > limit) result.add(CameraTipTrigger.selfieTooClose);
    }

    // Bem de perto (macro): pés, poluição, horizonte e as aulas das outras
    // cenas não fazem sentido.
    final macro = s.macro && !s.isFrontCamera;

    if (s.feetCut && !s.isFrontCamera && !macro) {
      result.add(CameraTipTrigger.feetCut);
    }

    if (s.zoom >= highZoom) result.add(CameraTipTrigger.zoomHigh);

    if (s.visualClutter && !macro) result.add(CameraTipTrigger.visualClutter);

    // Horizonte torto na imagem com o celular reto (ex.: mar inclinado).
    final horizon = s.horizonDegrees?.abs();
    final isOutdoor =
        s.scene == SceneKind.landscape || s.scene == SceneKind.sunset;
    if (isOutdoor &&
        !macro &&
        horizon != null &&
        horizon > horizonThresholdDegrees &&
        horizon < 20 &&
        !result.contains(CameraTipTrigger.tilted)) {
      result.add(CameraTipTrigger.horizonTilted);
    }

    final lesson = macro
        ? CameraTipTrigger.sceneMacro
        : switch (s.scene) {
            SceneKind.child => CameraTipTrigger.sceneChild,
            SceneKind.pet => CameraTipTrigger.scenePet,
            SceneKind.food => CameraTipTrigger.sceneFood,
            SceneKind.sunset => CameraTipTrigger.sceneSunset,
            SceneKind.landscape => CameraTipTrigger.sceneLandscape,
            SceneKind.document => CameraTipTrigger.sceneDocument,
            SceneKind.flower => CameraTipTrigger.sceneFlower,
            SceneKind.portrait => CameraTipTrigger.scenePortrait,
            SceneKind.selfie => CameraTipTrigger.sceneSelfie,
            SceneKind.building => CameraTipTrigger.sceneBuilding,
            SceneKind.group => CameraTipTrigger.sceneGroup,
            null => null,
          };
    if (lesson != null) result.add(lesson);

    if (s.recentShots >= manyShots) result.add(CameraTipTrigger.manyAttempts);

    return result;
  }
}
