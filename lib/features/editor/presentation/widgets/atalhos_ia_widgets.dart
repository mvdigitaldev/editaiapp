import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../data/atalhos_ia_datasource.dart';
import '../../domain/atalho_ia.dart';

/// Exemplo de antes/depois do card. Sem foto cadastrada: fundo azul com o emoji.
class AtalhoExampleImage extends StatelessWidget {
  const AtalhoExampleImage({super.key, required this.atalho, this.radius = 20});

  final AtalhoIa atalho;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Widget net(String url) => CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, __) => _placeholder(),
          errorWidget: (_, __, ___) => _placeholder(),
        );

    final Widget child;
    if (atalho.exampleImageUrl != null) {
      child = net(atalho.exampleImageUrl!);
    } else if (atalho.exampleBeforeUrl != null &&
        atalho.exampleAfterUrl != null) {
      Widget half(String url, String label) => Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                net(url),
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
      child = Row(
        children: [
          half(atalho.exampleBeforeUrl!, 'Antes'),
          Container(width: 2, color: Colors.white),
          half(atalho.exampleAfterUrl!, 'Depois'),
        ],
      );
    } else {
      child = _placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(aspectRatio: 4 / 3, child: child),
    );
  }

  Widget _placeholder() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C3D6E), Color(0xFF168BFF)],
        ),
      ),
      child: Center(
        child: Text(
          atalho.emoji ?? '✨',
          style: const TextStyle(fontSize: 44),
        ),
      ),
    );
  }
}

/// Galeria "Edições prontas" que fica embaixo do pedido por texto/voz.
class AtalhosGallery extends ConsumerStatefulWidget {
  const AtalhosGallery({
    super.key,
    required this.onChoose,
    required this.isDark,
  });

  final ValueChanged<AtalhoIa> onChoose;
  final bool isDark;

  @override
  ConsumerState<AtalhosGallery> createState() => _AtalhosGalleryState();
}

class _AtalhosGalleryState extends ConsumerState<AtalhosGallery> {
  static const _featuredKey = '_destaques';
  static const _allKey = '_todos';
  String _category = _allKey;

  @override
  Widget build(BuildContext context) {
    final onSurface = widget.isDark ? Colors.white : BrandVisual.navy;
    final async = ref.watch(atalhosIaProvider);
    final all = async.valueOrNull ?? const <AtalhoIa>[];

    if (all.isEmpty) {
      if (async.isLoading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return const SizedBox.shrink();
    }

    final categories = <String, String>{
      _allKey: 'Todos',
      if (all.any((a) => a.featured)) _featuredKey: 'Destaques',
      for (final e in atalhoCategoryLabels.entries)
        if (all.any((a) => a.category == e.key)) e.key: e.value,
      // Categoria nova criada só na tabela também aparece, sem atualizar o app.
      for (final c in all.map((a) => a.category))
        if (!atalhoCategoryLabels.containsKey(c)) c: atalhoCategoryLabel(c),
    };
    final selected = categories.containsKey(_category)
        ? _category
        : categories.keys.first;
    final items = switch (selected) {
      _featuredKey => all.where((a) => a.featured).toList(),
      _allKey => all,
      _ => all.where((a) => a.category == selected).toList(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ou escolha uma edição pronta:',
          style: BrandVisual.title(size: 18, color: onSurface),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final e in categories.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: e.key == selected,
                    onSelected: (_) => setState(() => _category = e.key),
                    showCheckmark: false,
                    selectedColor: BrandVisual.blue,
                    labelStyle: BrandVisual.text(
                      size: 13,
                      color: e.key == selected ? Colors.white : onSurface,
                    ),
                    backgroundColor: onSurface.withValues(alpha: 0.06),
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 14,
            mainAxisExtent: 214,
          ),
          itemBuilder: (context, i) => _AtalhoCard(
            atalho: items[i],
            onSurface: onSurface,
            onChoose: () => widget.onChoose(items[i]),
          ),
        ),
      ],
    );
  }
}

class _AtalhoCard extends StatelessWidget {
  const _AtalhoCard({
    required this.atalho,
    required this.onSurface,
    required this.onChoose,
  });

  final AtalhoIa atalho;
  final Color onSurface;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onChoose,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          AtalhoExampleImage(atalho: atalho, radius: 18),
          const SizedBox(height: 8),
          Expanded(
            child: Center(
              child: Text(
                atalho.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BrandVisual.title(size: 15, color: onSurface),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            width: double.infinity,
            child: FilledButton(
              onPressed: onChoose,
              style: FilledButton.styleFrom(
                backgroundColor: BrandVisual.blue,
                padding: EdgeInsets.zero,
                shape: const StadiumBorder(),
              ),
              child: Text(
                'Quero esse',
                style: BrandVisual.title(size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sugestões de comandos enquanto a pessoa digita "/" no pedido.
class SlashSuggestions extends ConsumerWidget {
  const SlashSuggestions({
    super.key,
    required this.text,
    required this.onPick,
    required this.isDark,
  });

  final String text;
  final ValueChanged<AtalhoIa> onPick;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cmd = SlashCommand.parse(text);
    if (cmd == null) return const SizedBox.shrink();
    final all = ref.watch(atalhosIaProvider).valueOrNull ?? const <AtalhoIa>[];
    if (all.isEmpty) return const SizedBox.shrink();
    final onSurface = isDark ? Colors.white : BrandVisual.navy;

    final exact = findAtalhoByCommand(all, cmd.key);
    final typingCommand = !RegExp(r'^\s*/\S*\s').hasMatch(text);
    if (exact != null && !typingCommand) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: BrandVisual.blue.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Text(exact.emoji ?? '✨', style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  exact.acceptsRequest
                      ? 'Edição pronta: ${exact.title}. Se quiser, escreva depois do comando (${exact.requestHint!.replaceFirst('Opcional: ', '')}).'
                      : 'Edição pronta: ${exact.title}. É só tocar em Gerar.',
                  style: BrandVisual.text(size: 13, color: onSurface),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final list = suggestAtalhos(all, cmd.key, max: 24);
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Nenhuma edição pronta com esse nome.',
          style: BrandVisual.text(
              size: 13, color: onSurface.withValues(alpha: 0.65)),
        ),
      );
    }
    // Uma linha que rola para o lado: com muitas sugestões, não empurra o campo
    // para baixo do teclado.
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final a = list[i];
            return ActionChip(
              avatar: Text(a.emoji ?? '✨'),
              label: Text('${a.command}  ·  ${a.title}'),
              labelStyle: BrandVisual.text(size: 13, color: onSurface),
              backgroundColor: onSurface.withValues(alpha: 0.06),
              side: BorderSide.none,
              shape: const StadiumBorder(),
              onPressed: () => onPick(a),
            );
          },
        ),
      ),
    );
  }
}

/// O que a pessoa confirmou no painel do atalho.
class AtalhoRequest {
  const AtalhoRequest(this.imagePaths, this.notes);
  final List<String> imagePaths;
  final String notes;
}

/// Painel "Quero esse": mostra o exemplo, pega a(s) foto(s) e o detalhe opcional.
Future<AtalhoRequest?> showAtalhoSheet(
  BuildContext context, {
  required AtalhoIa atalho,
  String? currentImagePath,
  String initialNotes = '',
}) {
  return showModalBottomSheet<AtalhoRequest>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AtalhoSheet(
      atalho: atalho,
      currentImagePath: currentImagePath,
      initialNotes: initialNotes,
    ),
  );
}

class _AtalhoSheet extends ConsumerStatefulWidget {
  const _AtalhoSheet({
    required this.atalho,
    required this.currentImagePath,
    required this.initialNotes,
  });

  final AtalhoIa atalho;
  final String? currentImagePath;
  final String initialNotes;

  @override
  ConsumerState<_AtalhoSheet> createState() => _AtalhoSheetState();
}

class _AtalhoSheetState extends ConsumerState<_AtalhoSheet> {
  late final List<String> _paths = [
    if (widget.currentImagePath != null) widget.currentImagePath!,
  ];
  late final _notes = TextEditingController(text: widget.initialNotes);

  AtalhoIa get a => widget.atalho;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickSingle() async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (x == null) return;
    setState(() => _paths
      ..clear()
      ..add(x.path));
  }

  Future<void> _pickMore() async {
    final room = a.maxImages - _paths.length;
    if (room <= 0) return;
    final xs = await ImagePicker().pickMultiImage(
      imageQuality: 90,
      limit: room >= 2 ? room : null,
    );
    if (xs.isEmpty) return;
    setState(() => _paths.addAll(xs.map((x) => x.path).take(room)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? BrandVisual.navy : Colors.white;
    final onSurface = isDark ? Colors.white : BrandVisual.navy;
    final plansOn = ref.watch(enablePlansProvider).valueOrNull == true;
    final ready = _paths.length >= a.minImages;
    final credits = a.creditsFor(_paths.isEmpty ? a.minImages : _paths.length);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AtalhoExampleImage(atalho: a),
              const SizedBox(height: 14),
              Text(a.title, style: BrandVisual.title(size: 20, color: onSurface)),
              if (a.subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  a.subtitle!,
                  style: BrandVisual.text(
                      size: 14, color: onSurface.withValues(alpha: 0.7)),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                a.isMultiImage ? 'Suas fotos' : 'Sua foto',
                style: BrandVisual.title(size: 16, color: onSurface),
              ),
              if (a.imagesHint != null) ...[
                const SizedBox(height: 2),
                Text(
                  a.imagesHint!,
                  style: BrandVisual.text(
                      size: 13, color: onSurface.withValues(alpha: 0.65)),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                height: 96,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < _paths.length; i++)
                      _Thumb(
                        path: _paths[i],
                        onTap: a.isMultiImage ? null : _pickSingle,
                        onRemove: a.isMultiImage
                            ? () => setState(() => _paths.removeAt(i))
                            : null,
                      ),
                    if (a.isMultiImage
                        ? _paths.length < a.maxImages
                        : _paths.isEmpty)
                      _AddTile(
                        onTap: a.isMultiImage ? _pickMore : _pickSingle,
                        label: _paths.isEmpty ? 'Escolher' : 'Mais uma',
                      ),
                  ],
                ),
              ),
              if (!a.isMultiImage && _paths.isNotEmpty)
                TextButton(
                  onPressed: _pickSingle,
                  child: const Text('Trocar foto'),
                ),
              if (a.acceptsRequest) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  minLines: 1,
                  maxLength: 200,
                  style: BrandVisual.text(size: 15, color: onSurface),
                  decoration: InputDecoration(
                    hintText: a.requestHint,
                    hintStyle: BrandVisual.text(
                        size: 14, color: onSurface.withValues(alpha: 0.5)),
                    filled: true,
                    fillColor: onSurface.withValues(alpha: 0.05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: ready
                      ? () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          Navigator.of(context)
                              .pop(AtalhoRequest(List.of(_paths), _notes.text));
                        }
                      : null,
                  icon: const Icon(Icons.auto_awesome),
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandVisual.blue,
                    shape: const StadiumBorder(),
                  ),
                  label: Text(
                    plansOn ? 'Gerar · $credits créditos' : 'Gerar',
                    style: BrandVisual.title(size: 16, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.path, this.onTap, this.onRemove});
  final String path;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Stack(
        children: [
          GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(File(path),
                  width: 96, height: 96, fit: BoxFit.cover, cacheWidth: 300),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(3),
                  child: const Icon(Icons.close, size: 16, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          color: BrandVisual.blue.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: BrandVisual.blue.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_photo_alternate_outlined,
                color: BrandVisual.blue),
            const SizedBox(height: 4),
            Text(label,
                style: BrandVisual.text(size: 12, color: BrandVisual.blue)),
          ],
        ),
      ),
    );
  }
}
