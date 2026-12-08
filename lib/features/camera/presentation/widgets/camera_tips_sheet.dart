import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../domain/camera_tip.dart';
import '../../domain/fabiano_voice.dart';
import '../../domain/photo_tip_library.dart';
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
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: _CameraTipsSheet(
        entries: entries,
        title: title,
        emptyMessage: emptyMessage,
        showSettings: showSettings,
      ),
    ),
  );
}

class _CameraTipsSheet extends ConsumerStatefulWidget {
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
  ConsumerState<_CameraTipsSheet> createState() => _CameraTipsSheetState();
}

class _CameraTipsSheetState extends ConsumerState<_CameraTipsSheet> {
  final _player = AudioPlayer();
  final _tts = FlutterTts();

  /// Texto que está tocando agora (para o botão virar "parar").
  String? _playing;

  @override
  void initState() {
    super.initState();
    _tts.setLanguage('pt-BR').catchError((_) => null);
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = null);
    });
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _playing = null);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _tts.stop();
    super.dispose();
  }

  /// Toca a frase com a voz do Fabiano (ou a do celular, se não tiver).
  Future<void> _play(String text, String? asset) async {
    await _player.stop();
    await _tts.stop();
    if (_playing == text) {
      setState(() => _playing = null);
      return;
    }
    setState(() => _playing = text);
    try {
      if (asset == null) throw StateError('sem áudio');
      await _player.play(AssetSource(asset));
    } catch (_) {
      await _tts.speak(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final title = widget.title;
    final emptyMessage = widget.emptyMessage;
    final showSettings = widget.showSettings;
    final tips = ref.watch(cameraTipsProvider).valueOrNull ?? defaultCameraTips;
    final prefs = ref.watch(cameraPreferencesProvider);
    final notifier = ref.read(cameraPreferencesProvider.notifier);
    CameraTip tipFor(CameraTipTrigger t) => tips[t] ?? defaultCameraTips[t]!;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
      child: Column(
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
          const SizedBox(height: 12),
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
        ],
      ),
    );

    final sessionList = ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (showSettings) ...[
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
          const SizedBox(height: 12),
        ],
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
            Builder(builder: (_) {
              final tip = e.card ?? tipFor(e.trigger);
              final spoken = spokenTipText(tip);
              return _TipRow(
                tip: tip,
                status: e.status,
                playing: _playing == spoken,
                onPlay: () => _play(spoken, fabianoTipAsset(tip)),
              );
            }),
        if (!showSettings) ...[
          const SizedBox(height: 16),
          Text(
            'Na câmera, toque em "Dicas" › "Aprenda" para ver todas as lições.',
            style: BrandVisual.text(size: 15, color: Colors.white60),
          ),
        ],
      ],
    );

    if (!showSettings) {
      return Column(children: [header, Expanded(child: sessionList)]);
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          header,
          TabBar(
            labelColor: const Color(0xFFFFC83D),
            unselectedLabelColor: Colors.white70,
            indicatorColor: const Color(0xFFFFC83D),
            labelStyle: BrandVisual.text(size: 17, weight: FontWeight.w800),
            tabs: [
              Tab(
                  text:
                      entries.isEmpty ? 'Agora' : 'Agora (${entries.length})'),
              const Tab(text: 'Aprenda'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                sessionList,
                _LearnList(
                  playing: _playing,
                  onPlay: (t) => _play(t.text, fabianoLibraryAsset(t)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Todas as dicas do Fabiano por assunto + como usar os botões da câmera.
class _LearnList extends StatelessWidget {
  const _LearnList({required this.playing, required this.onPlay});

  final String? playing;
  final ValueChanged<PhotoTip> onPlay;

  static const _features = <(IconData, String, String)>[
    (
      Icons.auto_fix_high_rounded,
      'Nítido',
      'Deixa a foto mais nítida e com mais detalhe. Pode deixar sempre ligado.',
    ),
    (
      Icons.face_retouching_natural_rounded,
      'Beleza',
      'Deixa a pele lisa. A barrinha deixa mais leve ou mais forte.',
    ),
    (
      Icons.brush_rounded,
      'Maquiagem',
      'Coloca batom e um pouco de cor no rosto. Escolha a cor do batom nas '
          'bolinhas. Pode usar junto com a Beleza ou sozinha.',
    ),
    (
      Icons.portrait_rounded,
      'Retrato',
      'Desfoca o fundo e deixa a pessoa em destaque. Funciona melhor com '
          'a pessoa a uns 1 a 2 passos da câmera.',
    ),
    (
      Icons.timer_3_rounded,
      'Tempo',
      'Espera 3 ou 10 segundos antes de tirar. Ótimo para você aparecer '
          'na foto do grupo: apoie o celular e corra para o lugar.',
    ),
    (
      Icons.mic_rounded,
      'Voz',
      'Ligue e diga "XIS" para tirar a foto sem encostar no celular.',
    ),
    (
      Icons.flash_on_rounded,
      'Flash retrô',
      'Um dos filtros. Imita as câmeras antigas: o flash sempre dispara, '
          'o rosto fica bem iluminado e o fundo escurece. Fica lindo à '
          'noite e em festas. Na câmera da frente, a tela acende como flash.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Toque num assunto para ver as dicas. O botão ▶ lê a dica '
            'com a voz do Fabiano.',
            style: BrandVisual.text(size: 16, color: Colors.white70),
          ),
        ),
        for (final category in PhotoTipCategory.values)
          _CategoryTile(
            category: category,
            tips: [
              for (final t in photoTipLibrary)
                if (t.category == category) t,
            ],
            playing: playing,
            onPlay: onPlay,
          ),
        const SizedBox(height: 16),
        const _SectionTitle('Os botões da câmera'),
        for (final (icon, name, text) in _features)
          _FeatureRow(icon: icon, title: name, text: text),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.tips,
    required this.playing,
    required this.onPlay,
  });

  final PhotoTipCategory category;
  final List<PhotoTip> tips;
  final String? playing;
  final ValueChanged<PhotoTip> onPlay;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const RoundedRectangleBorder(),
          collapsedShape: const RoundedRectangleBorder(),
          iconColor: const Color(0xFFFFC83D),
          collapsedIconColor: Colors.white70,
          leading: Icon(
            _categoryIcon(category),
            color: const Color(0xFFFFC83D),
            size: 28,
          ),
          title: Text(
            category.label,
            style: BrandVisual.title(size: 19, color: Colors.white),
          ),
          subtitle: Text(
            '${tips.length} dicas',
            style: BrandVisual.text(size: 14, color: Colors.white60),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
          children: [
            for (final t in tips)
              _LibraryTipRow(
                tip: t,
                playing: playing == t.text,
                onPlay: () => onPlay(t),
              ),
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(PhotoTipCategory c) => switch (c) {
      PhotoTipCategory.selfie => Icons.camera_front_rounded,
      PhotoTipCategory.people => Icons.groups_rounded,
      PhotoTipCategory.kidsPets => Icons.child_care_rounded,
      PhotoTipCategory.nature => Icons.local_florist_rounded,
      PhotoTipCategory.landscape => Icons.landscape_rounded,
      PhotoTipCategory.composition => Icons.grid_on_rounded,
      PhotoTipCategory.framing => Icons.crop_rounded,
      PhotoTipCategory.light => Icons.wb_sunny_rounded,
      PhotoTipCategory.sharpness => Icons.center_focus_strong_rounded,
      PhotoTipCategory.creativity => Icons.lightbulb_rounded,
    };

class _LibraryTipRow extends StatelessWidget {
  const _LibraryTipRow({
    required this.tip,
    required this.playing,
    required this.onPlay,
  });

  final PhotoTip tip;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              tip.text,
              style: BrandVisual.text(size: 17, color: Colors.white),
            ),
          ),
          _PlayButton(playing: playing, onPressed: onPlay, text: tip.text),
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.playing,
    required this.onPressed,
    required this.text,
  });

  final bool playing;
  final VoidCallback onPressed;
  final String text;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: playing ? 'Parar' : 'Ouvir a dica',
      onPressed: onPressed,
      iconSize: 34,
      icon: Icon(
        playing ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
        color: const Color(0xFFFFC83D),
        semanticLabel: playing ? 'Parar' : 'Ouvir: $text',
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$title. $text',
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
              Icon(icon, color: const Color(0xFFFFC83D), size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: BrandVisual.title(size: 18, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      text,
                      style: BrandVisual.text(size: 16, color: Colors.white70),
                    ),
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
  const _TipRow({
    required this.tip,
    this.status,
    this.playing = false,
    this.onPlay,
  });

  final CameraTip tip;
  final TipLogStatus? status;
  final bool playing;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final (statusText, statusColor) = switch (status) {
      TipLogStatus.resolved => ('✓ Você acertou', const Color(0xFF22C55E)),
      TipLogStatus.showing => ('Na tela agora', const Color(0xFFFFC83D)),
      TipLogStatus.closed => ('Você fechou', Colors.white54),
      TipLogStatus.seen => ('Dica do fotógrafo', const Color(0xFF7DD3FC)),
      null => (null, Colors.white54),
    };

    return Container(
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
          if (onPlay != null)
            _PlayButton(
              playing: playing,
              onPressed: onPlay!,
              text: spokenTipText(tip),
            ),
        ],
      ),
    );
  }
}
