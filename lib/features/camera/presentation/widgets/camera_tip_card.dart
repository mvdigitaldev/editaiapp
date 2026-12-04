import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../domain/camera_tip.dart';

/// Card de dica: grande, legível sobre qualquer foto e fácil de fechar.
///
/// Fundo escuro com desfoque (não totalmente transparente) para o texto ser
/// lido no sol e por quem enxerga menos. X com área de toque de 56pt.
class CameraTipCard extends StatelessWidget {
  const CameraTipCard({
    super.key,
    required this.tip,
    required this.onClose,
  });

  final CameraTip tip;
  final VoidCallback onClose;

  IconData get _icon => switch (tip.trigger) {
        CameraTipTrigger.tilted => Icons.straighten_rounded,
        CameraTipTrigger.tooDark => Icons.wb_sunny_outlined,
        CameraTipTrigger.faceDark => Icons.face_retouching_natural,
        CameraTipTrigger.backlit => Icons.flare_rounded,
        CameraTipTrigger.shaky => Icons.back_hand_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: 'Dica: ${tip.title}. ${tip.message}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFC83D),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, color: BrandVisual.navy, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tip.title,
                          style: BrandVisual.title(
                            size: 21,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tip.message,
                          style: BrandVisual.text(
                            size: 17,
                            color: Colors.white.withValues(alpha: 0.9),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Fechar dica',
                  child: IconButton(
                    onPressed: onClose,
                    iconSize: 28,
                    constraints:
                        const BoxConstraints(minWidth: 56, minHeight: 56),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
