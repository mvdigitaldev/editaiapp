import 'dart:io';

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

/// Uma foto tirada na câmera do Editaí, com a nota e as dicas da hora.
class CameraShot {
  const CameraShot({
    required this.path,
    this.aestheticsScore,
    this.tips = const [],
  });

  final String path;

  /// Nota da IA da Apple para a foto (-1 a 1). Null quando indisponível.
  final double? aestheticsScore;

  /// Dicas que apareceram enquanto a pessoa preparava esta foto.
  final List<TipLogEntry> tips;
}

/// Fotos tiradas + o que fazer com elas, em botões grandes.
///
/// [shots] vem da mais nova para a mais antiga; arrastar para a direita
/// mostra as anteriores, como no app Fotos do iPhone.
///
/// Devolve `true` no pop quando a pessoa escolhe "Usar esta foto"
/// (modo [useMode], quando a câmera foi aberta por outra tela).
class CameraResultPage extends ConsumerStatefulWidget {
  const CameraResultPage({
    super.key,
    required this.shots,
    this.useMode = false,
    this.alreadySaved = false,
  });

  final List<CameraShot> shots;
  final bool useMode;

  /// A câmera já salvou as fotos na galeria.
  final bool alreadySaved;

  @override
  ConsumerState<CameraResultPage> createState() => _CameraResultPageState();
}

class _CameraResultPageState extends ConsumerState<CameraResultPage> {
  late final PageController _pages = PageController();
  int _index = 0;
  bool _saving = false;

  /// Foto ampliada: arrastar move a foto, não troca de página.
  bool _zoomed = false;
  late final Set<String> _saved = {
    if (widget.alreadySaved) ...widget.shots.map((s) => s.path),
  };

  CameraShot get _shot => widget.shots[_index];
  String get _path => _shot.path;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final path = _path;
    if (_saving || _saved.contains(path)) return;
    setState(() => _saving = true);
    final ok = await saveLocalImageToGallery(path);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _saved.add(path);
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
    final path = _path;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ManualEditorPage(
          imagePath: path,
          originalBytes: bytes,
        ),
      ),
    );
  }

  void _improveWithAi() {
    final path = _path;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditImagePage(initialImagePath: path),
      ),
    );
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(_path)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plansOn = ref.watch(enablePlansProvider).valueOrNull == true;
    final shot = _shot;
    final total = widget.shots.length;
    final saved = _saved.contains(shot.path);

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
                      widget.alreadySaved ? 'Voltar à câmera' : 'Tirar outra',
                      style: BrandVisual.text(
                        size: 17,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (total > 1)
                    Padding(
                      padding: const EdgeInsets.only(right: 18),
                      child: Text(
                        '${_index + 1} de $total',
                        style: BrandVisual.text(
                          size: 16,
                          weight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                // A mais nova fica na ponta; arrastar para a direita
                // mostra as anteriores.
                reverse: true,
                physics: _zoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: total,
                onPageChanged: (i) => setState(() {
                  _index = i;
                  _zoomed = false;
                }),
                itemBuilder: (context, i) {
                  final s = widget.shots[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: _ZoomablePhoto(
                              path: s.path,
                              semanticLabel: i == 0
                                  ? 'Foto que você acabou de tirar'
                                  : 'Foto ${i + 1} de $total',
                              onZoomChanged: (z) {
                                if (z != _zoomed) setState(() => _zoomed = z);
                              },
                            ),
                          ),
                        ),
                        if (s.aestheticsScore != null && !_zoomed)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: _ScoreCard(score: s.aestheticsScore!),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _zoomed
                    ? 'Toque duas vezes para voltar ao tamanho normal'
                    : total > 1
                        ? 'Arraste para o lado para ver as outras fotos. '
                            'Use dois dedos para ampliar.'
                        : 'Use dois dedos ou toque duas vezes para ampliar.',
                textAlign: TextAlign.center,
                style: BrandVisual.text(size: 14, color: Colors.white54),
              ),
            ),
            if (shot.tips.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  onPressed: () => showCameraTipsSheet(
                    context,
                    entries: shot.tips,
                    title: 'Dicas desta foto',
                    showSettings: false,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFFC83D),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.lightbulb_rounded),
                  label: Text(
                    'Ver as dicas desta foto (${shot.tips.length})',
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
                                icon: saved
                                    ? Icons.check_circle_rounded
                                    : Icons.download_rounded,
                                label: saved ? 'Salva!' : 'Salvar',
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

/// Foto com zoom: pinça com dois dedos ou toque duplo (amplia onde tocou).
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.path,
    required this.semanticLabel,
    required this.onZoomChanged,
  });

  final String path;
  final String semanticLabel;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  final _controller = TransformationController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _tween;
  Offset _tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) _controller.value = t.value;
    });
    _controller.addListener(_report);
  }

  bool _last = false;
  void _report() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.02;
    if (zoomed != _last) {
      _last = zoomed;
      widget.onZoomChanged(zoomed);
    }
  }

  void _animateTo(Matrix4 target) {
    _tween = Matrix4Tween(begin: _controller.value, end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));
    _anim.forward(from: 0);
  }

  void _onDoubleTap() {
    if (_controller.value.getMaxScaleOnAxis() > 1.02) {
      _animateTo(Matrix4.identity());
      return;
    }
    const scale = 2.5;
    final p = _tapAt;
    _animateTo(
      Matrix4.identity()
        ..translateByDouble(-p.dx * (scale - 1), -p.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_report);
    _controller.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tapAt = d.localPosition,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 6,
        clipBehavior: Clip.none,
        child: SizedBox.expand(
          child: Image.file(
            File(widget.path),
            fit: BoxFit.contain,
            semanticLabel: widget.semanticLabel,
          ),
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
