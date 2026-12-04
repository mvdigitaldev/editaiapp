import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../../../core/utils/image_save_utils.dart';
import '../../../editor/manual_editor/presentation/pages/manual_editor_page.dart';
import '../../../editor/presentation/pages/edit_image_page.dart';
import '../../domain/tip_log.dart';
import '../widgets/camera_tips_sheet.dart';

/// Foto recém-tirada + o que fazer com ela, em botões grandes.
///
/// Devolve `true` no pop quando a pessoa escolhe "Usar esta foto"
/// (modo [useMode], quando a câmera foi aberta por outra tela).
class CameraResultPage extends ConsumerStatefulWidget {
  const CameraResultPage({
    super.key,
    required this.imagePath,
    this.useMode = false,
    this.aestheticsScore,
    this.tips = const [],
  });

  /// Dicas que apareceram enquanto a pessoa preparava esta foto.
  final List<TipLogEntry> tips;

  final String imagePath;
  final bool useMode;

  /// Nota da IA da Apple para a foto (-1 a 1). Null quando indisponível.
  final double? aestheticsScore;

  @override
  ConsumerState<CameraResultPage> createState() => _CameraResultPageState();
}

class _CameraResultPageState extends ConsumerState<CameraResultPage> {
  bool _saving = false;
  bool _saved = false;
  String? _qualityLabel;

  @override
  void initState() {
    super.initState();
    _readQuality();
  }

  /// Lê só o cabeçalho da imagem (sem decodificar) para mostrar os megapixels.
  Future<void> _readQuality() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final mp = descriptor.width * descriptor.height / 1e6;
      descriptor.dispose();
      buffer.dispose();
      if (!mounted) return;
      setState(() {
        _qualityLabel = mp >= 8
            ? 'Alta qualidade · ${mp.round()} MP'
            : '${mp.toStringAsFixed(1)} MP';
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    final ok = await saveLocalImageToGallery(widget.imagePath);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Foto salva na galeria do celular.'
              : 'Não foi possível salvar. Verifique a permissão de Fotos.',
          style: const TextStyle(fontSize: 17),
        ),
      ),
    );
  }

  Future<void> _edit() async {
    final bytes = await File(widget.imagePath).readAsBytes();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ManualEditorPage(
          imagePath: widget.imagePath,
          originalBytes: bytes,
        ),
      ),
    );
  }

  void _improveWithAi() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditImagePage(initialImagePath: widget.imagePath),
      ),
    );
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(widget.imagePath)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plansOn = ref.watch(enablePlansProvider).valueOrNull == true;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 60,
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 26),
                    label: Text(
                      'Tirar outra',
                      style: BrandVisual.text(
                        size: 17,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.file(
                          File(widget.imagePath),
                          fit: BoxFit.contain,
                          semanticLabel: 'Foto que você acabou de tirar',
                        ),
                      ),
                    ),
                    if (widget.aestheticsScore != null)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: _ScoreCard(score: widget.aestheticsScore!),
                      ),
                    if (_qualityLabel != null)
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.hd_rounded,
                                color: Color(0xFFFFC83D),
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _qualityLabel!,
                                style: BrandVisual.text(
                                  size: 15,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.tips.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton.icon(
                  onPressed: () => showCameraTipsSheet(
                    context,
                    entries: widget.tips,
                    title: 'Dicas desta foto',
                    showSettings: false,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFFC83D),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.lightbulb_rounded),
                  label: Text(
                    'Ver as dicas desta foto (${widget.tips.length})',
                    style: BrandVisual.text(
                      size: 17,
                      weight: FontWeight.w700,
                      color: const Color(0xFFFFC83D),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: widget.useMode
                  ? _BigButton(
                      icon: Icons.check_rounded,
                      label: 'Usar esta foto',
                      color: BrandVisual.blue,
                      onTap: () => Navigator.of(context).pop(true),
                    )
                  : Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _BigButton(
                                icon: _saved
                                    ? Icons.check_circle_rounded
                                    : Icons.download_rounded,
                                label: _saved ? 'Salva!' : 'Salvar',
                                color: const Color(0xFF22C55E),
                                loading: _saving,
                                onTap: _save,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _BigButton(
                                icon: Icons.tune_rounded,
                                label: 'Editar',
                                color: BrandVisual.blue,
                                onTap: _edit,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (plansOn) ...[
                              Expanded(
                                child: _BigButton(
                                  icon: Icons.auto_awesome,
                                  label: 'Melhorar com IA',
                                  color: const Color(0xFF8B5CF6),
                                  onTap: _improveWithAi,
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: _BigButton(
                                icon: Icons.ios_share_rounded,
                                label: 'Enviar',
                                color: Colors.white24,
                                onTap: _share,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: FilledButton.icon(
        onPressed: loading ? null : onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Icon(icon, size: 26),
        label: Text(
          label,
          style: BrandVisual.text(
            size: 18,
            weight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Avaliação simples da foto, em linguagem de gente.
class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.score});

  final double score;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, message) = score >= 0.35
        ? (
            Icons.star_rounded,
            const Color(0xFF22C55E),
            'Ótima foto!',
            'Luz, foco e enquadramento estão muito bons.',
          )
        : score >= -0.05
            ? (
                Icons.thumb_up_alt_rounded,
                const Color(0xFF0EA5E9),
                'Boa foto',
                'Dá para salvar. Com mais luz, fica ainda melhor.',
              )
            : (
                Icons.lightbulb_rounded,
                const Color(0xFFFFC83D),
                'Dá para melhorar',
                'Tente de novo com mais luz e o celular firme.',
              );

    return Semantics(
      liveRegion: true,
      label: '$title $message',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(16),
        ),
        child: ExcludeSemantics(
          child: Row(
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: BrandVisual.title(size: 19, color: color),
                    ),
                    Text(
                      message,
                      style: BrandVisual.text(size: 15, color: Colors.white),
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
