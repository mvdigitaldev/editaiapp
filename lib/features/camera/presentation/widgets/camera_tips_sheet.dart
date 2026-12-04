import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../domain/camera_tip.dart';
import '../../domain/tip_log.dart';
import '../providers/camera_providers.dart';
import 'camera_tip_card.dart';

/// Abre a aba "Dicas": as dicas que apareceram (para reler com calma) e
/// todas as dicas do fotógrafo.
///
/// [showSettings]: mostra os interruptores (dicas na tela / voz).
Future<void> showCameraTipsSheet(
  BuildContext context, {
  required List<TipLogEntry> entries,
  String title = 'Dicas',
  String emptyMessage =
      'Nenhuma dica apareceu ainda. Aponte a câmera para alguma coisa.',
  bool showSettings = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF111827),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CameraTipsSheet(
      entries: entries,
      title: title,
      emptyMessage: emptyMessage,
      showSettings: showSettings,
    ),
  );
}

class _CameraTipsSheet extends ConsumerWidget {
  const _CameraTipsSheet({
    required this.entries,
    required this.title,
    required this.emptyMessage,
    required this.showSettings,
  });

  final List<TipLogEntry> entries;
  final String title;
  final String emptyMessage;
  final bool showSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tips = ref.watch(cameraTipsProvider).valueOrNull ?? defaultCameraTips;
    final prefs = ref.watch(cameraPreferencesProvider);
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    CameraTip tipFor(CameraTipTrigger t) => tips[t] ?? defaultCameraTips[t]!;
    final lessons =
        CameraTipTrigger.values.where((t) => t.isLesson).map(tipFor).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) {
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: BrandVisual.title(size: 26, color: Colors.white),
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar',
                  onPressed: () => Navigator.of(context).pop(),
                  iconSize: 30,
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
            if (showSettings) ...[
              const SizedBox(height: 8),
              _Toggle(
                icon: Icons.lightbulb_rounded,
                label: 'Mostrar dicas na tela',
                value: prefs.tipsEnabled,
                onChanged: (_) => notifier.toggleTips(),
              ),
              _Toggle(
                icon: Icons.volume_up_rounded,
                label: 'Ler as dicas em voz alta',
                value: prefs.voiceEnabled,
                onChanged: (_) => notifier.toggleVoice(),
              ),
            ],
            const SizedBox(height: 20),
            _SectionTitle(
              showSettings ? 'Dicas que apareceram' : 'Dicas desta foto',
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  emptyMessage,
                  style: BrandVisual.text(size: 17, color: Colors.white70),
                ),
              )
            else
              for (final e in entries)
                _TipRow(tip: tipFor(e.trigger), status: e.status),
            const SizedBox(height: 24),
            const _SectionTitle('Dicas do fotógrafo'),
            Text(
              'Aparecem quando a câmera reconhece o que você está fotografando.',
              style: BrandVisual.text(size: 15, color: Colors.white60),
            ),
            const SizedBox(height: 8),
            for (final tip in lessons) _TipRow(tip: tip),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: BrandVisual.title(size: 20, color: const Color(0xFFFFC83D)),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: Icon(icon, color: Colors.white, size: 28),
      title: Text(
        label,
        style: BrandVisual.text(
          size: 18,
          weight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
      value: value,
      activeThumbColor: const Color(0xFFFFC83D),
      onChanged: onChanged,
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.tip, this.status});

  final CameraTip tip;
  final TipLogStatus? status;

  @override
  Widget build(BuildContext context) {
    final (statusText, statusColor) = switch (status) {
      TipLogStatus.resolved => ('✓ Você acertou', const Color(0xFF22C55E)),
      TipLogStatus.showing => ('Na tela agora', const Color(0xFFFFC83D)),
      TipLogStatus.closed => ('Você fechou', Colors.white54),
      TipLogStatus.seen => ('Dica do fotógrafo', const Color(0xFF7DD3FC)),
      null => (null, Colors.white54),
    };

    return Semantics(
      container: true,
      label: [tip.title, tip.message, if (statusText != null) statusText]
          .join('. '),
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFC83D),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  cameraTipIcon(tip.trigger),
                  color: BrandVisual.navy,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tip.title,
                      style: BrandVisual.title(size: 18, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tip.message,
                      style: BrandVisual.text(size: 16, color: Colors.white70),
                    ),
                    if (tip.detail != null && tip.detail!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tip.detail!,
                        style: BrandVisual.text(
                          size: 15,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                    if (statusText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        statusText,
                        style: BrandVisual.text(
                          size: 14,
                          weight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
