import 'camera_tip.dart';

/// Assuntos da aba "Aprenda" (dicas do Fabiano, fotógrafo do Editaí).
enum PhotoTipCategory {
  selfie('Selfies', 'Dica de selfie'),
  people('Pessoas e família', 'Dica de retrato'),
  kidsPets('Crianças e animais', 'Dica do fotógrafo'),
  nature('Flores e natureza', 'Dica de natureza'),
  landscape('Paisagens e viagens', 'Dica de paisagem'),
  composition('Composição', 'Dica de composição'),
  framing('Enquadramentos', 'Dica de enquadramento'),
  light('Iluminação', 'Dica de luz'),
  sharpness('Nitidez e qualidade', 'Dica de nitidez'),
  creativity('Criatividade e inspiração', 'Dica do fotógrafo');

  const PhotoTipCategory(this.label, this.cardTitle);

  /// Nome da seção na aba "Aprenda".
  final String label;

  /// Título do cartão quando a dica aparece sozinha na câmera.
  final String cardTitle;
}

/// Uma dica do Fabiano. Cada uma tem um áudio com a voz dele em
/// `assets/audios/camera/tips/<id>.mp3`, gravado com exatamente [text].
class PhotoTip {
  const PhotoTip(this.id, this.category, this.text);

  final String id;
  final PhotoTipCategory category;
  final String text;

  String get asset => 'audios/camera/tips/$id.mp3';
}

const _s = PhotoTipCategory.selfie;
const _p = PhotoTipCategory.people;
const _k = PhotoTipCategory.kidsPets;
const _n = PhotoTipCategory.nature;
const _l = PhotoTipCategory.landscape;
const _c = PhotoTipCategory.composition;
const _f = PhotoTipCategory.framing;
const _li = PhotoTipCategory.light;
const _sh = PhotoTipCategory.sharpness;
const _cr = PhotoTipCategory.creativity;

/// Todas as dicas, na ordem em que o Fabiano escreveu.
const List<PhotoTip> photoTipLibrary = [
  PhotoTip('selfie_01', _s,
      'Vire de frente para a luz para iluminar melhor seu rosto.'),
  PhotoTip(
      'selfie_02', _s, 'Levante o celular um pouco acima da altura dos olhos.'),
  PhotoTip(
      'selfie_03', _s, 'Afaste o celular do rosto para evitar distorções.'),
  PhotoTip('selfie_04', _s,
      'Vire levemente o rosto para o lado e experimente outro ângulo.'),
  PhotoTip('selfie_05', _s, 'Olhe para a lente da câmera, e não para a tela.'),
  PhotoTip('selfie_06', _s,
      'Use a câmera 0,5x ou 0,6x, se disponível, para mostrar mais do ambiente.'),
  PhotoTip('selfie_07', _s, 'Procure um fundo bonito e sem distrações.'),
  PhotoTip(
      'selfie_08', _s, 'Experimente tirar sua selfie perto de uma janela.'),
  PhotoTip('selfie_09', _s,
      'Se o fundo não for importante, faça a selfie usando o modo retrato.'),
  PhotoTip('people_01', _p,
      'Não corte os pés da pessoa em uma foto de corpo inteiro.'),
  PhotoTip('people_02', _p,
      'Evite cortar braços e pernas na altura das articulações.'),
  PhotoTip(
      'people_03', _p, 'Fotografe de baixo para cima para alongar a pessoa.'),
  PhotoTip('people_04', _p,
      'Use o modo retrato para destacar a pessoa e desfocar o fundo.'),
  PhotoTip('people_05', _p,
      'Afaste a pessoa do fundo para conseguir um desfoque mais bonito.'),
  PhotoTip(
      'people_06', _p, 'Experimente usar o zoom 2x para fazer um retrato.'),
  PhotoTip('people_07', _p,
      'Deixe um espaço na direção em que a pessoa está olhando.'),
  PhotoTip('people_08', _p,
      'Fotografe momentos espontâneos, sem pedir para a pessoa posar.'),
  PhotoTip('people_09', _p,
      'Confira se todas as pessoas estão dentro do enquadramento.'),
  PhotoTip('people_10', _p,
      'Use o temporizador para também aparecer na foto da família.'),
  PhotoTip('kids_01', _k,
      'Fotografe a criança da altura dos olhos dela ou de baixo para cima.'),
  PhotoTip('kids_02', _k,
      'Abaixe-se para fotografar o animal da altura dos olhos dele.'),
  PhotoTip('kids_03', _k,
      'Experimente encostar o celular no chão para fotografar seu animal.'),
  PhotoTip(
      'kids_04', _k, 'Fotografe a criança enquanto ela brinca naturalmente.'),
  PhotoTip(
      'kids_05', _k, 'Toque nos olhos do animal na tela para ajustar o foco.'),
  PhotoTip('kids_06', _k,
      'Faça várias fotos em sequência para registrar o melhor momento.'),
  PhotoTip('nature_01', _n,
      'Aproxime-se da flor para valorizar seus detalhes. Ative o Macro.'),
  PhotoTip(
      'nature_02', _n, 'Experimente fotografar a flor de baixo para cima.'),
  PhotoTip('nature_03', _n,
      'Use o modo retrato para destacar a flor e desfocar o fundo.'),
  PhotoTip('nature_04', _n, 'Toque na flor na tela para ajustar o foco.'),
  PhotoTip('nature_05', _n,
      'Procure gotas de água nas folhas e flores para fotografar.'),
  PhotoTip('nature_06', _n,
      'Experimente fotografar através de folhas para criar profundidade.'),
  PhotoTip('nature_07', _n,
      'Use o zoom para destacar pequenos detalhes da natureza.'),
  PhotoTip('nature_08', _n,
      'Experimente fotografar a mesma flor de três ângulos diferentes.'),
  PhotoTip('landscape_01', _l, 'Mantenha a linha do horizonte reta.'),
  PhotoTip('landscape_02', _l,
      'Use a câmera 0,5x, se disponível, para registrar uma paisagem mais ampla.'),
  PhotoTip('landscape_03', _l,
      'Experimente posicionar o horizonte fora do centro da fotografia.'),
  PhotoTip('landscape_04', _l,
      'Se o céu estiver bonito, mostre mais céu na fotografia.'),
  PhotoTip('landscape_05', _l,
      'Se o chão não tiver nada interessante, mostre menos dele.'),
  PhotoTip('landscape_06', _l,
      'Inclua uma pessoa na paisagem para mostrar a dimensão do lugar.'),
  PhotoTip('landscape_07', _l,
      'Afaste-se um pouco para fotografar o monumento inteiro.'),
  PhotoTip('landscape_08', _l,
      'Procure reflexos na água para criar uma fotografia diferente.'),
  PhotoTip('landscape_09', _l,
      'Use elementos próximos para criar profundidade na paisagem.'),
  PhotoTip('landscape_10', _l,
      'Experimente fotografar na horizontal para mostrar mais da paisagem.'),
  PhotoTip(
      'composition_01', _c, 'Elimine as distrações visuais da sua fotografia.'),
  PhotoTip('composition_02', _c,
      'Mude de ângulo para encontrar um fundo mais limpo.'),
  PhotoTip('composition_03', _c,
      'Aproxime-se ou use o zoom para eliminar elementos desnecessários.'),
  PhotoTip('composition_04', _c,
      'Use a regra dos terços para posicionar o assunto principal.'),
  PhotoTip('composition_05', _c,
      'Aproveite a simetria para criar uma fotografia equilibrada.'),
  PhotoTip('composition_06', _c,
      'Use linhas naturais para conduzir o olhar na fotografia.'),
  PhotoTip('composition_07', _c,
      'Procure portas, janelas e galhos para criar molduras naturais.'),
  PhotoTip('composition_08', _c,
      'Escolha um elemento principal para destacar na fotografia.'),
  PhotoTip('composition_09', _c,
      'Vire o celular de cabeça para baixo e fotografe próximo ao chão.'),
  PhotoTip('composition_10', _c,
      'Posicione o celular próximo a uma poça de água para aproveitar o reflexo, sem molhá-lo.'),
  PhotoTip('composition_11', _c, 'Experimente fotografar de cima para baixo.'),
  PhotoTip('composition_12', _c,
      'Fotografe de baixo para cima para valorizar a altura do elemento.'),
  PhotoTip(
      'composition_13', _c, 'Observe os cantos da foto antes de fotografar.'),
  PhotoTip('composition_14', _c,
      'Experimente centralizar o assunto quando houver simetria.'),
  PhotoTip('framing_01', _f,
      'Plano geral: fotografe a pessoa inteira e mostre a paisagem ao redor.'),
  PhotoTip(
      'framing_02', _f, 'Meio corpo: enquadre a pessoa da cintura para cima.'),
  PhotoTip('framing_03', _f, 'Retrato: enquadre a pessoa do peito para cima.'),
  PhotoTip('framing_04', _f,
      'Afaste-se um pouco para não cortar o elemento principal.'),
  PhotoTip('framing_05', _f,
      'Aproxime-se para dar mais destaque ao assunto da foto.'),
  PhotoTip(
      'framing_06', _f, 'Experimente fotografar na vertical e na horizontal.'),
  PhotoTip('light_01', _li, 'Posicione a pessoa de frente para a luz.'),
  PhotoTip(
      'light_02', _li, 'Evite o sol forte diretamente no rosto da pessoa.'),
  PhotoTip('light_03', _li,
      'Procure uma sombra para conseguir uma iluminação mais suave.'),
  PhotoTip('light_04', _li, 'Aproveite a luz natural que entra pela janela.'),
  PhotoTip('light_05', _li,
      'Evite fotografar com uma luz muito forte atrás da pessoa, se quiser iluminar o rosto.'),
  PhotoTip('light_06', _li,
      'Experimente fotografar no início da manhã ou no final da tarde.'),
  PhotoTip('light_07', _li,
      'Reduza um pouco a luminosidade para valorizar as cores do pôr do sol.'),
  PhotoTip('light_08', _li,
      'Experimente usar a luz lateral para destacar texturas e detalhes.'),
  PhotoTip('sharp_01', _sh, 'Limpe a lente da câmera antes de fotografar.'),
  PhotoTip('sharp_02', _sh,
      'Segure o celular com as duas mãos para evitar fotos tremidas.'),
  PhotoTip('sharp_03', _sh,
      'Toque na tela sobre o elemento que deseja deixar em foco.'),
  PhotoTip('sharp_04', _sh,
      'Evite exagerar no zoom digital para não perder qualidade.'),
  PhotoTip('sharp_05', _sh,
      'Apoie o celular em uma superfície firme ao fotografar à noite.'),
  PhotoTip('sharp_06', _sh,
      'Mantenha o celular parado até finalizar a captura da foto noturna.'),
  PhotoTip('creative_01', _cr,
      'Está sem ideias? Busque inspirações de fotografias no Pinterest.'),
  PhotoTip(
      'creative_02', _cr, 'Não gostou da foto? Experimente mudar de ângulo.'),
  PhotoTip('creative_03', _cr,
      'Antes de fotografar, observe o que mais chama sua atenção na cena.'),
  PhotoTip('creative_04', _cr,
      'Não se contente com a primeira foto. Experimente novas possibilidades.'),
];

final Map<String, PhotoTip> _byId = {for (final t in photoTipLibrary) t.id: t};

PhotoTip photoTipById(String id) => _byId[id]!;

/// Dicas que a câmera pode falar quando reconhece cada cena. Só entram as
/// que fazem sentido naquele momento (ex.: nada de "0,5x" na câmera da frente).
/// A câmera vai alternando entre elas para não repetir sempre a mesma.
const Map<CameraTipTrigger, List<String>> liveLessonTips = {
  CameraTipTrigger.sceneSelfie: [
    'selfie_02',
    'selfie_05',
    'selfie_01',
    'selfie_04',
    'selfie_07',
    'selfie_08',
    'selfie_09',
  ],
  CameraTipTrigger.scenePortrait: [
    'people_04',
    'people_07',
    'people_03',
    'people_05',
    'people_06',
    'people_08',
    'people_01',
    'people_02',
    'framing_03',
    'framing_02',
  ],
  CameraTipTrigger.sceneGroup: ['people_09', 'people_10', 'people_08'],
  CameraTipTrigger.sceneChild: ['kids_01', 'kids_04', 'kids_06'],
  CameraTipTrigger.scenePet: ['kids_02', 'kids_05', 'kids_03', 'kids_06'],
  CameraTipTrigger.sceneFlower: [
    'nature_01',
    'nature_04',
    'nature_03',
    'nature_02',
    'nature_05',
    'nature_06',
    'nature_08',
  ],
  CameraTipTrigger.sceneLandscape: [
    'landscape_01',
    'landscape_03',
    'landscape_02',
    'landscape_04',
    'landscape_05',
    'landscape_06',
    'landscape_08',
    'landscape_09',
  ],
  CameraTipTrigger.sceneSunset: ['light_07', 'landscape_04'],
  CameraTipTrigger.sceneBuilding: [
    'landscape_07',
    'composition_05',
    'composition_12',
    'composition_14',
    'composition_06',
  ],
  CameraTipTrigger.manyAttempts: ['creative_04', 'creative_03', 'creative_02'],
  CameraTipTrigger.sceneMacro: ['sharp_03', 'sharp_02', 'nature_05'],
  CameraTipTrigger.visualClutter: [
    'composition_03',
    'composition_02',
    'composition_01',
  ],
};

/// Título do cartão para cenas que têm nome próprio (senão vale o assunto
/// da dica, ex.: "Dica de composição").
const Map<CameraTipTrigger, String> _lessonTitles = {
  CameraTipTrigger.visualClutter: 'Poluição visual',
  CameraTipTrigger.sceneMacro: 'Foto de pertinho',
};

/// Escolhe a próxima dica de cada cena, em rodízio: começa pela mais
/// importante (a primeira da lista) e vai alternando.
class LessonRotation {
  final Map<CameraTipTrigger, int> _next = {};

  /// Dica a mostrar agora para [t], ou null se a cena não tem dicas da
  /// biblioteca (aí vale o texto do Supabase).
  PhotoTip? next(CameraTipTrigger t) {
    final ids = liveLessonTips[t];
    if (ids == null || ids.isEmpty) return null;
    final i = _next[t] ?? 0;
    _next[t] = i + 1;
    return photoTipById(ids[i % ids.length]);
  }
}

/// Cartão de uma dica da biblioteca como dica da câmera.
CameraTip lessonCard(CameraTipTrigger trigger, PhotoTip tip) => CameraTip(
      trigger: trigger,
      title: _lessonTitles[trigger] ?? tip.category.cardTitle,
      message: tip.text,
      libraryId: tip.id,
    );
