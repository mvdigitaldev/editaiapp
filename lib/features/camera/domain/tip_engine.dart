import 'camera_tip.dart';
import 'scene_signals.dart';

/// Decide qual dica (no máximo uma) mostrar, sem "piscar" na tela.
///
/// Regras:
/// - uma situação precisa durar [showAfter] para a dica aparecer;
/// - a dica some quando a situação some por [hideAfter];
/// - se a pessoa fecha no X, aquela dica fica quieta por [dismissCooldown];
/// - prioridade pela ordem de [CameraTipTrigger].
class TipEngine {
  TipEngine({
    this.showAfter = const Duration(milliseconds: 1200),
    this.hideAfter = const Duration(milliseconds: 900),
    this.dismissCooldown = const Duration(seconds: 30),
    this.tiltThresholdDegrees = 3.5,
    this.tiltOkDegrees = 1.5,
    this.darkLuma = 50,
    this.shakyThreshold = 0.35,
  });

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

  CameraTipTrigger? get current => _current;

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

    // Mantém a dica atual enquanto a situação continua (ou até sumir de vez).
    if (_current != null) {
      if (active.contains(_current)) {
        _currentClearSince = null;
        return _current;
      }
      _currentClearSince ??= now;
      if (now.difference(_currentClearSince!) < hideAfter) return _current;
      _current = null;
      _currentClearSince = null;
    }

    for (final t in CameraTipTrigger.values) {
      final since = _activeSince[t];
      if (since == null || now.difference(since) < showAfter) continue;
      final dismissed = _dismissedAt[t];
      if (dismissed != null && now.difference(dismissed) < dismissCooldown) {
        continue;
      }
      _current = t;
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
  }

  void reset() {
    _activeSince.clear();
    _current = null;
    _currentClearSince = null;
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
    final center = s.centerLuma;
    final edge = s.edgeLuma;
    if (mean != null && mean < darkLuma) {
      result.add(CameraTipTrigger.tooDark);
    } else if (center != null && edge != null && edge > 0) {
      final ratio = center / edge;
      if (s.isFrontCamera) {
        if (center < 95 && ratio < 0.7) result.add(CameraTipTrigger.faceDark);
      } else if (edge > 170 && ratio < 0.55) {
        result.add(CameraTipTrigger.backlit);
      }
    }

    if (s.shakiness > shakyThreshold) result.add(CameraTipTrigger.shaky);

    return result;
  }
}
