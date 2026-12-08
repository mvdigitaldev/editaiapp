import 'camera_tip.dart';

/// O que aconteceu com uma dica que apareceu na tela.
enum TipLogStatus {
  /// Ainda na tela.
  showing,

  /// A pessoa corrigiu (ex.: endireitou o celular).
  resolved,

  /// A pessoa fechou no X.
  closed,

  /// Aula por cena que já foi mostrada.
  seen,
}

class TipLogEntry {
  TipLogEntry({required this.trigger, required this.lastShownAt, this.card});

  final CameraTipTrigger trigger;

  /// O texto que apareceu (aulas por cena mudam a cada vez).
  CameraTip? card;
  DateTime lastShownAt;
  TipLogStatus status = TipLogStatus.showing;
  int count = 1;
}

/// Histórico das dicas desta sessão da câmera, para a pessoa reler depois.
class TipLog {
  final Map<CameraTipTrigger, TipLogEntry> _entries = {};
  DateTime? _lastPhotoAt;

  /// Mais recentes primeiro.
  List<TipLogEntry> get entries => _entries.values.toList()
    ..sort((a, b) => b.lastShownAt.compareTo(a.lastShownAt));

  int get length => _entries.length;

  /// Dicas que apareceram desde a foto anterior (para a tela da foto).
  List<TipLogEntry> get sinceLastPhoto {
    final mark = _lastPhotoAt;
    return entries
        .where((e) => mark == null || !e.lastShownAt.isBefore(mark))
        .toList();
  }

  void shown(CameraTipTrigger t, DateTime now, {CameraTip? card}) {
    final existing = _entries[t];
    if (existing == null) {
      _entries[t] = TipLogEntry(trigger: t, lastShownAt: now, card: card);
      return;
    }
    existing
      ..card = card ?? existing.card
      ..count += 1
      ..lastShownAt = now
      ..status = TipLogStatus.showing;
  }

  void resolved(CameraTipTrigger t) => _setStatus(t, TipLogStatus.resolved);

  void closed(CameraTipTrigger t) => _setStatus(t, TipLogStatus.closed);

  /// Aula que saiu da tela sozinha.
  void seen(CameraTipTrigger t) => _setStatus(t, TipLogStatus.seen);

  /// Chamado ao tirar a foto.
  void markPhoto(DateTime now) => _lastPhotoAt = now;

  void _setStatus(CameraTipTrigger t, TipLogStatus status) {
    final e = _entries[t];
    if (e != null && e.status == TipLogStatus.showing) e.status = status;
  }
}
