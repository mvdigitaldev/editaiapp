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
  selfieTooClose('selfie_too_close'),
  eyesClosed('eyes_closed'),
  shaky('shaky'),
  feetCut('feet_cut'),
  zoomHigh('zoom_high'),

  // Aulas rápidas por tipo de cena (aparecem uma vez e somem sozinhas).
  /// Foto bem de perto (macro): vem antes das outras cenas.
  sceneMacro('scene_macro', lesson: true),

  /// Poste, placa, semáforo… na foto ("poluição visual").
  visualClutter('visual_clutter', lesson: true),
  sceneChild('scene_child', lesson: true),
  scenePet('scene_pet', lesson: true),
  sceneGroup('scene_group', lesson: true),
  sceneFood('scene_food', lesson: true),
  sceneSunset('scene_sunset', lesson: true),
  sceneLandscape('scene_landscape', lesson: true),
  sceneBuilding('scene_building', lesson: true),
  sceneDocument('scene_document', lesson: true),
  sceneFlower('scene_flower', lesson: true),
  scenePortrait('scene_portrait', lesson: true),
  sceneSelfie('scene_selfie', lesson: true),

  /// Várias fotos seguidas da mesma cena: sugestão criativa, sem dizer que
  /// a pessoa está errando.
  manyAttempts('many_attempts', lesson: true);

  const CameraTipTrigger(this.key, {this.lesson = false});

  /// Chave usada na tabela `camera_tips` do Supabase.
  final String key;

  final bool lesson;

  /// Dica educativa (por cena): some sozinha e não repete logo.
  bool get isLesson => lesson;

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
    this.libraryId,
  });

  final CameraTipTrigger trigger;

  /// Dica da biblioteca do Fabiano ([PhotoTip.id]) quando o cartão é uma
  /// delas. A voz fala só a frase dela, sem o título.
  final String? libraryId;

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
    message: 'Apoie o celular em uma superfície firme ao fotografar à noite.',
  ),
  CameraTipTrigger.faceDark: CameraTip(
    trigger: CameraTipTrigger.faceDark,
    title: 'Seu rosto está escuro',
    message: 'Vire de frente para a luz para iluminar melhor seu rosto.',
  ),
  CameraTipTrigger.backlit: CameraTip(
    trigger: CameraTipTrigger.backlit,
    title: 'A luz está atrás',
    message: 'Posicione a pessoa de frente para a luz.',
  ),
  CameraTipTrigger.shaky: CameraTip(
    trigger: CameraTipTrigger.shaky,
    title: 'Segure firme',
    message: 'Segure o celular com as duas mãos para evitar fotos tremidas.',
  ),
  CameraTipTrigger.horizonTilted: CameraTip(
    trigger: CameraTipTrigger.horizonTilted,
    title: 'O horizonte está inclinado',
    message: 'Mantenha a linha do horizonte reta.',
  ),
  CameraTipTrigger.selfieTooClose: CameraTip(
    trigger: CameraTipTrigger.selfieTooClose,
    title: 'Celular muito perto',
    message: 'Afaste o celular do rosto para evitar distorções.',
  ),
  CameraTipTrigger.feetCut: CameraTip(
    trigger: CameraTipTrigger.feetCut,
    title: 'Pés cortados',
    message: 'Não corte os pés da pessoa em uma foto de corpo inteiro.',
    libraryId: 'people_01',
  ),
  CameraTipTrigger.visualClutter: CameraTip(
    trigger: CameraTipTrigger.visualClutter,
    title: 'Poluição visual',
    message:
        'Aproxime-se ou use o zoom para eliminar elementos desnecessários.',
    libraryId: 'composition_03',
  ),
  CameraTipTrigger.zoomHigh: CameraTip(
    trigger: CameraTipTrigger.zoomHigh,
    title: 'Muito zoom',
    message: 'Evite exagerar no zoom digital para não perder qualidade.',
  ),
  CameraTipTrigger.sceneGroup: CameraTip(
    trigger: CameraTipTrigger.sceneGroup,
    title: 'Foto em grupo',
    message: 'Confira se todas as pessoas estão dentro do enquadramento.',
  ),
  CameraTipTrigger.sceneBuilding: CameraTip(
    trigger: CameraTipTrigger.sceneBuilding,
    title: 'Prédio ou monumento',
    message: 'Afaste-se um pouco para fotografar o monumento inteiro.',
  ),
  CameraTipTrigger.manyAttempts: CameraTip(
    trigger: CameraTipTrigger.manyAttempts,
    title: 'Dica do fotógrafo',
    message:
        'Não se contente com a primeira foto. Experimente novas possibilidades.',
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
  CameraTipTrigger.sceneMacro: CameraTip(
    trigger: CameraTipTrigger.sceneMacro,
    title: 'Foto de pertinho',
    message: 'Toque na tela sobre o elemento que deseja deixar em foco.',
  ),
  CameraTipTrigger.sceneSelfie: CameraTip(
    trigger: CameraTipTrigger.sceneSelfie,
    title: 'Selfie mais bonita',
    message: 'Segure o celular um pouco acima dos olhos.',
  ),
};

/// Frase de parabéns (voz do Fabiano) quando a pessoa corrige o problema.
String? resolvedMessage(CameraTipTrigger t) => switch (t) {
      CameraTipTrigger.tilted ||
      CameraTipTrigger.horizonTilted =>
        'Perfeito! Agora ficou retinho.',
      CameraTipTrigger.tooDark ||
      CameraTipTrigger.faceDark =>
        'Muito bem! Agora a iluminação está ótima.',
      CameraTipTrigger.backlit => 'Isso mesmo! Esse ângulo ficou muito melhor.',
      CameraTipTrigger.selfieTooClose => 'Olha só como ficou mais bonito!',
      CameraTipTrigger.feetCut => 'Excelente enquadramento!',
      CameraTipTrigger.zoomHigh => 'Isso! Agora pode fotografar.',
      CameraTipTrigger.eyesClosed ||
      CameraTipTrigger.shaky =>
        'Isso! Agora pode fotografar.',
      _ => null,
    };

/// De vez em quando, no lugar do elogio específico, um incentivo geral.
/// [count] é quantas correções a pessoa já fez nesta sessão (1, 2, 3…).
String? encouragementFor(int count) => switch (count) {
      3 => 'Viu como uma pequena mudança faz toda a diferença?',
      6 || 12 || 20 => 'Parabéns! Você está fotografando cada vez melhor.',
      _ => null,
    };
