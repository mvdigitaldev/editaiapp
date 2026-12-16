/// Edição pronta de IA (tabela `atalhos_ia`): card "Quero esse" e comando /natal.
///
/// O prompt fica só no servidor; aqui chega o que o app precisa para mostrar.
class AtalhoIa {
  const AtalhoIa({
    required this.slug,
    required this.title,
    required this.category,
    this.aliases = const [],
    this.subtitle,
    this.emoji,
    this.requestHint,
    this.minImages = 1,
    this.maxImages = 1,
    this.imagesHint,
    this.credits = 7,
    this.exampleImageUrl,
    this.exampleBeforeUrl,
    this.exampleAfterUrl,
    this.featured = false,
    this.sortOrder = 0,
  });

  final String slug;
  final String title;
  final String category;
  final List<String> aliases;
  final String? subtitle;
  final String? emoji;

  /// Dica do campo opcional "o que mais?" (nulo = atalho não pede texto).
  final String? requestHint;
  final int minImages;
  final int maxImages;
  final String? imagesHint;
  final int credits;
  final String? exampleImageUrl;
  final String? exampleBeforeUrl;
  final String? exampleAfterUrl;
  final bool featured;
  final int sortOrder;

  static const selectColumns =
      'slug, aliases, title, subtitle, category, emoji, request_hint, '
      'min_images, max_images, images_hint, credits, example_image_url, '
      'example_before_url, example_after_url, featured, sort_order';

  String get command => '/${slug.replaceAll('-', '')}';
  bool get isMultiImage => maxImages > 1;
  bool get acceptsRequest => requestHint != null && requestHint!.isNotEmpty;

  /// Créditos para [imageCount] fotos (mesma regra do servidor: +3 por foto extra).
  int creditsFor(int imageCount) =>
      credits + (imageCount > 1 ? (imageCount - 1) * 3 : 0);

  /// Todos os nomes que chamam este atalho, normalizados (sem acento, hífen, espaço).
  Iterable<String> get commandKeys sync* {
    yield normalizeCommand(slug);
    for (final a in aliases) {
      yield normalizeCommand(a);
    }
  }

  factory AtalhoIa.fromRow(Map<String, dynamic> r) {
    int asInt(Object? v, int fallback) =>
        v is int ? v : int.tryParse('${v ?? ''}') ?? fallback;
    String? asText(Object? v) {
      final s = v?.toString().trim();
      return s == null || s.isEmpty ? null : s;
    }

    return AtalhoIa(
      slug: r['slug'] as String,
      title: r['title'] as String,
      category: (r['category'] as String?) ?? 'essenciais',
      aliases: [
        for (final a in (r['aliases'] as List?) ?? const []) a.toString(),
      ],
      subtitle: asText(r['subtitle']),
      emoji: asText(r['emoji']),
      requestHint: asText(r['request_hint']),
      minImages: asInt(r['min_images'], 1),
      maxImages: asInt(r['max_images'], 1),
      imagesHint: asText(r['images_hint']),
      credits: asInt(r['credits'], 7),
      exampleImageUrl: asText(r['example_image_url']),
      exampleBeforeUrl: asText(r['example_before_url']),
      exampleAfterUrl: asText(r['example_after_url']),
      featured: r['featured'] == true,
      sortOrder: asInt(r['sort_order'], 0),
    );
  }

  Map<String, dynamic> toRow() => {
        'slug': slug,
        'aliases': aliases,
        'title': title,
        'subtitle': subtitle,
        'category': category,
        'emoji': emoji,
        'request_hint': requestHint,
        'min_images': minImages,
        'max_images': maxImages,
        'images_hint': imagesHint,
        'credits': credits,
        'example_image_url': exampleImageUrl,
        'example_before_url': exampleBeforeUrl,
        'example_after_url': exampleAfterUrl,
        'featured': featured,
        'sort_order': sortOrder,
      };
}

/// Nome das categorias na tela, na ordem em que aparecem.
const atalhoCategoryLabels = <String, String>{
  'essenciais': 'Essenciais',
  'natal': 'Natal e Réveillon',
  'retratos': 'Retratos',
  'camera': 'Ângulo e câmera',
  'produtos': 'Produtos e anúncios',
  'criativos': 'Criativos',
  'estilos': 'Estilos',
  'personagens': 'Personagens',
  'pets': 'Pets',
  'casa': 'Casa e lugares',
  'datas': 'Datas especiais',
};

/// Nome de uma categoria; as que não estão na lista viram "Primeira maiúscula".
String atalhoCategoryLabel(String category) {
  final known = atalhoCategoryLabels[category];
  if (known != null) return known;
  final t = category.replaceAll(RegExp(r'[-_]+'), ' ').trim();
  return t.isEmpty ? 'Outros' : t[0].toUpperCase() + t.substring(1);
}

/// "Papai-Noel" → "papainoel"; "/Réveillon" → "reveillon".
String normalizeCommand(String raw) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final buf = StringBuffer();
  for (final ch in raw.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    final c = i >= 0 ? to[i] : ch;
    if (RegExp(r'[a-z0-9]').hasMatch(c)) buf.write(c);
  }
  return buf.toString();
}

/// Pedido que começa com um comando: "/natal com neve" → (natal, "com neve").
class SlashCommand {
  const SlashCommand(this.key, this.rest);
  final String key;
  final String rest;

  static SlashCommand? parse(String text) {
    final m = RegExp(r'^\s*/(\S*)\s*([\s\S]*)$').firstMatch(text);
    if (m == null) return null;
    return SlashCommand(normalizeCommand(m.group(1)!), m.group(2)!.trim());
  }
}

/// Acha o atalho do comando exato (slug ou apelido).
AtalhoIa? findAtalhoByCommand(List<AtalhoIa> all, String key) {
  if (key.isEmpty) return null;
  for (final a in all) {
    if (a.commandKeys.contains(key)) return a;
  }
  return null;
}

/// Sugestões enquanto a pessoa digita "/na…": começa com, depois contém.
List<AtalhoIa> suggestAtalhos(List<AtalhoIa> all, String key, {int max = 8}) {
  if (key.isEmpty) return all.take(max).toList();
  final starts = <AtalhoIa>[];
  final contains = <AtalhoIa>[];
  final titleKey = key;
  for (final a in all) {
    final keys = a.commandKeys.toList();
    if (keys.any((k) => k.startsWith(key))) {
      starts.add(a);
    } else if (keys.any((k) => k.contains(key)) ||
        normalizeCommand(a.title).contains(titleKey)) {
      contains.add(a);
    }
  }
  return [...starts, ...contains].take(max).toList();
}
