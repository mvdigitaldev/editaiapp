import 'camera_tip.dart';
import 'photo_tip_library.dart';

/// Áudios gravados com a voz do Fabiano (ElevenLabs, voz clonada com a
/// autorização dele) em `assets/audios/camera/`.
///
/// Cada dica só toca o áudio se o texto atual (que pode vir do Supabase) for
/// exatamente o texto gravado. Se alguém editar a dica, o app volta para a voz
/// do celular até um áudio novo ser gerado: a voz nunca fala algo diferente do
/// que está na tela.
///
/// Para regravar: gere o áudio com o texto "Título. Mensagem", salve como
/// `assets/audios/camera/<trigger_key>.mp3` e atualize o texto aqui.
///
/// Estes são os textos antigos (ainda no Supabase até a migration nova ser
/// aplicada). Os textos novos do Fabiano estão em [_fabianoV2Tips].
const Map<CameraTipTrigger, String> fabianoRecordedTips = {
  CameraTipTrigger.tilted:
      'Deixe o celular reto. Alinhe a linha do meio com o horizonte.',
  CameraTipTrigger.horizonTilted:
      'O horizonte está inclinado. Gire o celular de leve até o mar ou o chão ficar reto.',
  CameraTipTrigger.tooDark:
      'Está escuro. Procure um lugar com mais luz ou ligue o flash.',
  CameraTipTrigger.faceDark:
      'Seu rosto está escuro. Vire o rosto para a janela ou para a luz.',
  CameraTipTrigger.backlit:
      'A luz está atrás. Mude de lado para a luz bater de frente.',
  CameraTipTrigger.eyesClosed:
      'Alguém fechou os olhos. Espere um instante e tire de novo.',
  CameraTipTrigger.shaky:
      'Segure firme. Use as duas mãos e respire antes de tirar.',
  CameraTipTrigger.sceneChild:
      'Fique na altura da criança. Abaixe-se até os olhos dela. A foto fica muito mais bonita.',
  CameraTipTrigger.scenePet:
      'Abaixe-se até o bichinho. Na altura dos olhos dele a foto fica mais viva.',
  CameraTipTrigger.sceneFood:
      'Comida fica linda com janela. Fotografe de cima ou de lado, perto da luz natural.',
  CameraTipTrigger.sceneSunset:
      'Pôr do sol. Toque no céu para as cores ficarem mais fortes.',
  CameraTipTrigger.sceneLandscape:
      'Paisagem. Deixe o horizonte numa linha da grade, não no meio.',
  CameraTipTrigger.sceneDocument:
      'Documento. Fique bem em cima do papel e cuidado com a sua sombra.',
  CameraTipTrigger.sceneFlower:
      'Flor. Chegue pertinho e toque na flor para focar.',
  CameraTipTrigger.scenePortrait:
      'Retrato. Deixe um pouco de espaço acima da cabeça da pessoa.',
  CameraTipTrigger.sceneSelfie:
      'Selfie mais bonita. Segure o celular um pouco acima dos olhos.',
};

/// Textos novos das dicas de problema (frases do Fabiano), gravados em
/// `assets/audios/camera/v2/<trigger_key>.mp3`.
const Map<CameraTipTrigger, String> _fabianoV2Tips = {
  CameraTipTrigger.tooDark:
      'Está escuro. Apoie o celular em uma superfície firme ao fotografar à noite.',
  CameraTipTrigger.faceDark:
      'Seu rosto está escuro. Vire de frente para a luz para iluminar melhor seu rosto.',
  CameraTipTrigger.backlit:
      'A luz está atrás. Posicione a pessoa de frente para a luz.',
  CameraTipTrigger.shaky:
      'Segure firme. Segure o celular com as duas mãos para evitar fotos tremidas.',
  CameraTipTrigger.horizonTilted:
      'O horizonte está inclinado. Mantenha a linha do horizonte reta.',
  CameraTipTrigger.selfieTooClose:
      'Celular muito perto. Afaste o celular do rosto para evitar distorções.',
  CameraTipTrigger.zoomHigh:
      'Muito zoom. Evite exagerar no zoom digital para não perder qualidade.',
};

/// Elogios e incentivos do Fabiano, em `assets/audios/camera/praise/`.
const Map<String, String> fabianoPraise = {
  'Perfeito! Agora ficou retinho.': 'retinho',
  'Isso mesmo! Esse ângulo ficou muito melhor.': 'angulo',
  'Muito bem! Agora a iluminação está ótima.': 'iluminacao',
  'Olha só como ficou mais bonito!': 'mais_bonito',
  'Excelente enquadramento!': 'enquadramento',
  'Isso! Agora pode fotografar.': 'pode_fotografar',
  'Viu como uma pequena mudança faz toda a diferença?': 'pequena_mudanca',
  'Parabéns! Você está fotografando cada vez melhor.': 'parabens',
};

/// Texto falado de uma dica: "Título. Mensagem". Dicas da biblioteca falam
/// só a frase (o título é só "Dica de selfie", "Dica de luz"…).
String spokenTipText(CameraTip tip) {
  final title = tip.title.trim();
  final message = tip.message.trim();
  if (tip.libraryId != null) return message;
  if (message.isEmpty) return title;
  final sep = RegExp(r'[.!?]$').hasMatch(title) ? ' ' : '. ';
  return '$title$sep$message';
}

String _norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Todo texto que tem gravação, apontando para o áudio.
final Map<String, String> _recorded = {
  for (final e in fabianoRecordedTips.entries)
    _norm(e.value): 'audios/camera/${e.key.key}.mp3',
  for (final e in _fabianoV2Tips.entries)
    _norm(e.value): 'audios/camera/v2/${e.key.key}.mp3',
  for (final t in photoTipLibrary) _norm(t.text): t.asset,
  for (final e in fabianoPraise.entries)
    _norm(e.key): 'audios/camera/praise/${e.value}.mp3',
};

/// Áudio com a voz do Fabiano para este texto exato, ou null.
String? fabianoAssetFor(String? text) =>
    text == null ? null : _recorded[_norm(text)];

/// Caminho do áudio (relativo a `assets/`) da dica, ou null se o texto atual
/// não for um texto gravado.
String? fabianoTipAsset(CameraTip tip) => fabianoAssetFor(spokenTipText(tip));

/// Áudio de uma dica da biblioteca (aba "Aprenda").
String? fabianoLibraryAsset(PhotoTip tip) => fabianoAssetFor(tip.text);

/// Áudio do elogio, ou null se o texto não tem gravação.
String? fabianoPraiseAsset(String? text) => fabianoAssetFor(text);

/// Contagem do temporizador (1 a 5).
String? fabianoCountAsset(int n) =>
    n >= 1 && n <= 5 ? 'audios/camera/count_$n.mp3' : null;
