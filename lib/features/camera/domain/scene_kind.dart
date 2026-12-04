/// O que está sendo fotografado, em categorias simples para as dicas.
enum SceneKind {
  document,
  child,
  pet,
  food,
  flower,
  sunset,
  landscape,
  portrait,
  selfie,
}

/// Rótulos do Vision (Apple) e do ML Kit (Google) que indicam cada cena.
/// Os dois usam nomes parecidos em inglês; tudo comparado em minúsculas.
const Map<SceneKind, Set<String>> _sceneLabels = {
  SceneKind.document: {
    'document',
    'receipt',
    'paper',
    'text',
    'handwriting',
    'menu',
    'poster',
  },
  SceneKind.child: {'child', 'baby', 'toddler', 'infant'},
  SceneKind.pet: {
    'dog',
    'cat',
    'adult_cat',
    'kitten',
    'puppy',
    'pet',
    'bird',
    'horse',
    'animal',
    'rabbit',
  },
  SceneKind.food: {
    'food',
    'dessert',
    'cake',
    'cake_regular',
    'pizza',
    'fruit',
    'seafood',
    'sandwich',
    'meal',
    'dish',
    'cuisine',
    'salad',
    'bread',
    'cookie',
    'vegetable',
    'pasta',
    'baked goods',
    'fast food',
    'coffee',
    'drink',
  },
  SceneKind.flower: {
    'flower',
    'flower_arrangement',
    'petal',
    'rose',
    'sunflower',
    'tulip',
    'orchid',
    'daisy',
  },
  SceneKind.sunset: {
    'sunset_sunrise',
    'sunset',
    'sunrise',
    'dusk',
    'afterglow'
  },
  SceneKind.landscape: {
    'mountain',
    'beach',
    'ocean',
    'lake',
    'sea',
    'waterfall',
    'forest',
    'sky',
    'cloud',
    'sand',
    'river',
    'field',
    'hill',
    'coast',
    'landscape',
    'snow',
    'shore',
    'canyon',
    'desert',
  },
};

/// Ordem de preferência quando mais de uma cena aparece.
const _priority = [
  SceneKind.document,
  SceneKind.child,
  SceneKind.pet,
  SceneKind.food,
  SceneKind.flower,
  SceneKind.sunset,
  SceneKind.landscape,
];

/// Decide a cena a partir dos rótulos da IA e dos rostos encontrados.
SceneKind? classifyScene({
  required List<({String id, double confidence})> labels,
  required int faces,
  double? faceArea,
  required bool isFrontCamera,
  double minConfidence = 0.3,
}) {
  final ids = {
    for (final l in labels)
      if (l.confidence >= minConfidence) l.id.toLowerCase(),
  };

  for (final kind in _priority) {
    if (ids.any(_sceneLabels[kind]!.contains)) return kind;
  }

  if (faces > 0) {
    if (isFrontCamera) return SceneKind.selfie;
    if ((faceArea ?? 0) > 0.015) return SceneKind.portrait;
  }
  return null;
}
