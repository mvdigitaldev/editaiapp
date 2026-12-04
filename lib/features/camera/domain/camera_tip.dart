/// Situações que a câmera sabe reconhecer e para as quais mostra uma dica.
///
/// A ordem do enum é a prioridade: quando duas situações acontecem ao mesmo
/// tempo, a que vem primeiro ganha (uma dica por vez).
enum CameraTipTrigger {
  // Problemas (aparecem enquanto o problema existe).
  tilted('tilted'),
  horizonTilted('horizon_tilted'),
  tooDark('too_dark'),
  faceDark('face_dark'),
  backlit('backlit'),
  eyesClosed('eyes_closed'),
  shaky('shaky'),

  // Aulas rápidas por tipo de cena (aparecem uma vez e somem sozinhas).
  sceneChild('scene_child'),
  scenePet('scene_pet'),
  sceneFood('scene_food'),
  sceneSunset('scene_sunset'),
  sceneLandscape('scene_landscape'),
  sceneDocument('scene_document'),
  sceneFlower('scene_flower'),
  scenePortrait('scene_portrait'),
  sceneSelfie('scene_selfie');

  const CameraTipTrigger(this.key);

  /// Chave usada na tabela `camera_tips` do Supabase.
  final String key;

  /// Dica educativa (por cena): some sozinha e não repete logo.
  bool get isLesson => key.startsWith('scene_');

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
  CameraTipTrigger.horizonTilted: CameraTip(
    trigger: CameraTipTrigger.horizonTilted,
    title: 'O horizonte está inclinado',
    message: 'Gire o celular de leve até o mar ou o chão ficar reto.',
  ),
  CameraTipTrigger.eyesClosed: CameraTip(
    trigger: CameraTipTrigger.eyesClosed,
    title: 'Alguém fechou os olhos',
    message: 'Espere um instante e tire de novo.',
  ),
  CameraTipTrigger.sceneChild: CameraTip(
    trigger: CameraTipTrigger.sceneChild,
    title: 'Fique na altura da criança',
    message: 'Abaixe-se até os olhos dela. A foto fica muito mais bonita.',
  ),
  CameraTipTrigger.scenePet: CameraTip(
    trigger: CameraTipTrigger.scenePet,
    title: 'Abaixe-se até o bichinho',
    message: 'Na altura dos olhos dele a foto fica mais viva.',
  ),
  CameraTipTrigger.sceneFood: CameraTip(
    trigger: CameraTipTrigger.sceneFood,
    title: 'Comida fica linda com janela',
    message: 'Fotografe de cima ou de lado, perto da luz natural.',
  ),
  CameraTipTrigger.sceneSunset: CameraTip(
    trigger: CameraTipTrigger.sceneSunset,
    title: 'Pôr do sol',
    message: 'Toque no céu para as cores ficarem mais fortes.',
  ),
  CameraTipTrigger.sceneLandscape: CameraTip(
    trigger: CameraTipTrigger.sceneLandscape,
    title: 'Paisagem',
    message: 'Deixe o horizonte numa linha da grade, não no meio.',
  ),
  CameraTipTrigger.sceneDocument: CameraTip(
    trigger: CameraTipTrigger.sceneDocument,
    title: 'Documento',
    message: 'Fique bem em cima do papel e cuidado com a sua sombra.',
  ),
  CameraTipTrigger.sceneFlower: CameraTip(
    trigger: CameraTipTrigger.sceneFlower,
    title: 'Flor',
    message: 'Chegue pertinho e toque na flor para focar.',
  ),
  CameraTipTrigger.scenePortrait: CameraTip(
    trigger: CameraTipTrigger.scenePortrait,
    title: 'Retrato',
    message: 'Deixe um pouco de espaço acima da cabeça da pessoa.',
  ),
  CameraTipTrigger.sceneSelfie: CameraTip(
    trigger: CameraTipTrigger.sceneSelfie,
    title: 'Selfie mais bonita',
    message: 'Segure o celular um pouco acima dos olhos.',
  ),
};

/// Frase curta de parabéns quando a pessoa corrige o problema.
String? resolvedMessage(CameraTipTrigger t) => switch (t) {
      CameraTipTrigger.tilted => 'Isso! Celular reto',
      CameraTipTrigger.horizonTilted => 'Isso! Horizonte reto',
      CameraTipTrigger.tooDark => 'Boa! Luz melhor',
      CameraTipTrigger.faceDark => 'Boa! Rosto iluminado',
      CameraTipTrigger.backlit => 'Boa! Luz de frente',
      CameraTipTrigger.eyesClosed => 'Olhos abertos!',
      CameraTipTrigger.shaky => 'Isso! Bem firme',
      _ => null,
    };
