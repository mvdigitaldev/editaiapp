import 'package:flutter/material.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../../editor/filter_presets/filter_grade_engine.dart';
import '../../../editor/filter_presets/filter_preset.dart';

/// Faixa de filtros com miniatura real do efeito (mesma foto de exemplo,
/// com o filtro aplicado) e nome grande embaixo.
class CameraFilterCarousel extends StatefulWidget {
  const CameraFilterCarousel({
    super.key,
    required this.filters,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<FilterPreset> filters;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<CameraFilterCarousel> createState() => _CameraFilterCarouselState();
}

class _CameraFilterCarouselState extends State<CameraFilterCarousel> {
  static const _itemWidth = 84.0;
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant CameraFilterCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) _scrollToSelected();
  }

  void _scrollToSelected() {
    if (!_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (widget.selectedIndex * (_itemWidth + 10)) -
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
      height: 122,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: widget.filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final filter = widget.filters[i];
          final selected = i == widget.selectedIndex;
          return Semantics(
            button: true,
            selected: selected,
            label: 'Filtro ${filter.name}',
            child: GestureDetector(
              onTap: () => widget.onSelected(i),
              child: SizedBox(
                width: _itemWidth,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: _itemWidth,
                      height: 76,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFFFFC83D)
                              : Colors.white.withValues(alpha: 0.2),
                          width: selected ? 3 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.matrix(
                            filterTuneToMergedColorMatrix(filter.tune),
                          ),
                          child: Image.asset(
                            'assets/home/home_preview_edit.png',
                            fit: BoxFit.cover,
                            cacheWidth: 200,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExcludeSemantics(
                      child: Text(
                        filter.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BrandVisual.text(
                          size: 15,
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
