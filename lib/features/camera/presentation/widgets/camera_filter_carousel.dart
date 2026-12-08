import 'package:flutter/material.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../../editor/filter_presets/filter_grade_engine.dart';
import '../../../editor/filter_presets/filter_preset.dart';

/// Faixa baixa de filtros: miniatura real do efeito (mesma foto de exemplo,
/// com o filtro aplicado) e o nome embaixo. Segurar marca como favorito.
class CameraFilterCarousel extends StatefulWidget {
  const CameraFilterCarousel({
    super.key,
    required this.filters,
    required this.selectedIndex,
    required this.onSelected,
    this.favoriteIds = const {},
    this.onLongPress,
  });

  final List<FilterPreset> filters;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Set<String> favoriteIds;
  final ValueChanged<int>? onLongPress;

  @override
  State<CameraFilterCarousel> createState() => _CameraFilterCarouselState();
}

class _CameraFilterCarouselState extends State<CameraFilterCarousel> {
  static const _itemWidth = 66.0;
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant CameraFilterCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) _scrollToSelected();
  }

  void _scrollToSelected() {
    if (!_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (widget.selectedIndex * (_itemWidth + 8)) -
        (viewport / 2) +
        (_itemWidth / 2) +
        16;
    _scroll.animateTo(
      target.clamp(0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 66,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: widget.filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final filter = widget.filters[i];
          final selected = i == widget.selectedIndex;
          final favorite = widget.favoriteIds.contains(filter.id);
          return Semantics(
            button: true,
            selected: selected,
            label: favorite
                ? 'Filtro ${filter.name}, favorito'
                : 'Filtro ${filter.name}',
            onLongPressHint:
                favorite ? 'tirar dos favoritos' : 'marcar como favorito',
            child: GestureDetector(
              onTap: () => widget.onSelected(i),
              onLongPress: widget.onLongPress == null
                  ? null
                  : () => widget.onLongPress!(i),
              child: SizedBox(
                width: _itemWidth,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: _itemWidth,
                      height: 42,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFFFFC83D)
                              : Colors.white.withValues(alpha: 0.2),
                          width: selected ? 2.5 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.matrix(
                            filterTuneToMergedColorMatrix(filter.tune),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/home/home_preview_edit.png',
                                fit: BoxFit.cover,
                                cacheWidth: 160,
                              ),
                              if (favorite)
                                const Align(
                                  alignment: Alignment.topRight,
                                  child: Padding(
                                    padding: EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.favorite_rounded,
                                      size: 14,
                                      color: Color(0xFFFF4D6D),
                                      shadows: [
                                        Shadow(
                                          color: Colors.black54,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    ExcludeSemantics(
                      child: Text(
                        filter.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BrandVisual.text(
                          size: 13,
                          weight: selected ? FontWeight.w800 : FontWeight.w600,
                          color:
                              selected ? const Color(0xFFFFC83D) : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
