/// Situações que a câmera sabe reconhecer e para as quais mostra uma dica.
///
/// A ordem do enum é a prioridade: quando duas situações acontecem ao mesmo
/// tempo, a que vem primeiro ganha (uma dica por vez).
enum CameraTipTrigger {
  tilted('tilted'),
  tooDark('too_dark'),
  faceDark('face_dark'),
  backlit('backlit'),
  shaky('shaky');

  const CameraTipTrigger(this.key);

  /// Chave usada na tabela `camera_tips` do Supabase.
  final String key;

  static CameraTipTrigger? fromKey(String? key) {
    for (final t in values) {
      if (t.key == key) return t;
    }
    return null;
  }
}

/// Texto de uma dica. O sócio fotógrafo edita no Supabase (`camera_tips`).
class CameraTip {
  const CameraTip({
    required this.trigger,
    required this.title,
    required this.message,
    this.detail,
  });

  final CameraTipTrigger trigger;

  /// Frase curta, imperativa (até ~8 palavras). Ex.: "Deixe o celular reto".
  final String title;

  /// Complemento de uma linha. Ex.: "Alinhe com a linha do meio".
  final String message;

  /// Explicação mais longa para a aba "Aprenda" (fase 3).
  final String? detail;

  factory CameraTip.fromJson(Map<String, dynamic> json) {
    final trigger = CameraTipTrigger.fromKey(json['trigger_key'] as String?);
    if (trigger == null) {
      throw FormatException('trigger_key desconhecido: ${json['trigger_key']}');
    }
    return CameraTip(
      trigger: trigger,
      title: (json['title'] as String?)?.trim() ?? '',
      message: (json['message'] as String?)?.trim() ?? '',
      detail: (json['detail'] as String?)?.trim(),
    );
  }
}

/// Textos padrão — usados offline ou enquanto o Supabase não responde.
const Map<CameraTipTrigger, CameraTip> defaultCameraTips = {
  CameraTipTrigger.tilted: CameraTip(
    trigger: CameraTipTrigger.tilted,
    title: 'Deixe o celular reto',
    message: 'Alinhe a linha do meio com o horizonte.',
  ),
  CameraTipTrigger.tooDark: CameraTip(
    trigger: CameraTipTrigger.tooDark,
    title: 'Está escuro',
    message: 'Procure um lugar com mais luz ou ligue o flash.',
  ),
  CameraTipTrigger.faceDark: CameraTip(
    trigger: CameraTipTrigger.faceDark,
    title: 'Seu rosto está escuro',
    message: 'Vire o rosto para a janela ou para a luz.',
  ),
  CameraTipTrigger.backlit: CameraTip(
    trigger: CameraTipTrigger.backlit,
    title: 'A luz está atrás',
    message: 'Mude de lado para a luz bater de frente.',
  ),
  CameraTipTrigger.shaky: CameraTip(
    trigger: CameraTipTrigger.shaky,
    title: 'Segure firme',
    message: 'Use as duas mãos e respire antes de tirar.',
  ),
};
