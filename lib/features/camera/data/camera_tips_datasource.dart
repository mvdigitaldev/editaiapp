import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/camera_tip.dart';

/// Lê os textos das dicas da tabela `camera_tips` (editável pelo admin).
class CameraTipsDataSource {
  CameraTipsDataSource(this._supabase);

  final SupabaseClient _supabase;

  /// Devolve as dicas do Supabase por cima das padrão. Nunca lança erro:
  /// sem internet a câmera continua funcionando com os textos padrão.
  Future<Map<CameraTipTrigger, CameraTip>> fetchTips() async {
    final tips = Map<CameraTipTrigger, CameraTip>.of(defaultCameraTips);
    try {
      final rows = await _supabase
          .from('camera_tips')
          .select('trigger_key, title, message, detail')
          .eq('active', true)
          .order('sort_order');
      for (final row in rows) {
        try {
          final tip = CameraTip.fromJson(row);
          if (tip.title.isNotEmpty) tips[tip.trigger] = tip;
        } on FormatException {
          // Gatilho que esta versão do app ainda não conhece: ignora.
        }
      }
    } catch (_) {
      // Offline ou tabela ainda não criada: mantém os textos padrão.
    }
    return tips;
  }
}
