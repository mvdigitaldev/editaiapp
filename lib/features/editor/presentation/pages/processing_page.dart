import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../../../core/widgets/app_bottom_nav.dart';
import '../../../../core/widgets/brand_blue_wash.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../gallery/presentation/providers/gallery_provider.dart';
import '../../../subscription/presentation/providers/credits_usage_provider.dart';
import '../../../subscription/presentation/providers/plan_limits_provider.dart';
import '../providers/active_edits_provider.dart';

class ProcessingPage extends ConsumerStatefulWidget {
  const ProcessingPage({super.key});

  @override
  ConsumerState<ProcessingPage> createState() => _ProcessingPageState();
}

class _ProcessingPageState extends ConsumerState<ProcessingPage>
    with WidgetsBindingObserver {
  bool _hasError = false;
  bool _hasFinished = false;
  bool _isLongRunning = false;
  String? _errorMessage;
  String? _beforePathFromArgs;
  String? _editId;
  Timer? _pollTimer;
  Timer? _longWaitTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initProcessing());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasFinished) {
      unawaited(ref.read(activeEditsProvider.notifier).syncNow());
      unawaited(_recheckStatus());
    }
  }

  Future<void> _initProcessing() async {
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _beforePathFromArgs = args?['beforePath'] as String?;
    _editId = args?['editId'] as String?;

    if ((_editId == null || _editId!.isEmpty) &&
        args?['taskId'] is String &&
        (args?['taskId'] as String).isNotEmpty) {
      _editId = await _resolveEditIdFromTask(args?['taskId'] as String);
    }

    if (!mounted) return;

    if (_editId == null || _editId!.isEmpty) {
      setState(() {
        _hasError = true;
        _errorMessage = 'Não foi possível localizar esta edição.';
      });
      return;
    }

    _scheduleLongWaitNotice();
    _startPolling();
    await _recheckStatus();
  }

  Future<String?> _resolveEditIdFromTask(String taskId) async {
    try {
      final response = await Supabase.instance.client
          .from('flux_tasks')
          .select('edit_id')
          .eq('task_id', taskId)
          .maybeSingle();
      final editId = response?['edit_id'];
      if (editId is String && editId.isNotEmpty) {
        return editId;
      }
    } catch (_) {}
    return null;
  }

  void _scheduleLongWaitNotice() {
    _longWaitTimer?.cancel();
    _longWaitTimer = Timer(const Duration(seconds: 80), () {
      if (!mounted || _hasFinished) return;
      setState(() => _isLongRunning = true);
    });
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || _hasFinished) return;
      unawaited(_recheckStatus());
    });
  }

  Future<void> _recheckStatus() async {
    final editId = _editId;
    if (!mounted || _hasFinished || editId == null || editId.isEmpty) {
      return;
    }

    try {
      final response = await Supabase.instance.client
          .from('edits')
          .select('id, status')
          .eq('id', editId)
          .maybeSingle();

      if (response == null || !mounted) return;
      final record = Map<String, dynamic>.from(response as Map);
      await _handleEditRecord(record);
    } catch (_) {}
  }

  Future<void> _handleEditRecord(Map<String, dynamic> record) async {
    if (!mounted) return;

    final status = record['status'] as String?;
    if (status == null || status.isEmpty) return;

    if (status == 'completed') {
      _hasFinished = true;
      _cleanupTimers();
      ref.invalidate(recentEditsProvider);
      Navigator.of(context).pushReplacementNamed(
        '/comparison',
        arguments: <String, dynamic>{
          'editId': record['id'],
          if (_beforePathFromArgs != null && _beforePathFromArgs!.isNotEmpty)
            'before': _beforePathFromArgs,
        },
      );
      return;
    }

    if (status == 'failed') {
      _cleanupTimers();
      setState(() {
        _hasError = true;
        _errorMessage =
            'Não foi possível concluir esta edição. Você pode acompanhar os detalhes no histórico.';
      });
    }
  }

  void _cleanupTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _longWaitTimer?.cancel();
    _longWaitTimer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cleanupTimers();
    super.dispose();
  }

  void _openEditDetail() {
    final editId = _editId;
    if (editId == null || editId.isEmpty) return;
    Navigator.of(context).pushReplacementNamed(
      '/edit-detail',
      arguments: editId,
    );
  }

  /// Volta ao shell principal na aba Galeria, sem repor o formulário de edição.
  void _goBackToHome() {
    ref.invalidate(recentEditsProvider);
    ref.invalidate(creditsUsageProvider);
    ref.invalidate(planLimitsProvider);
    ref.invalidate(currentMonthUsageTotalProvider);
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/home',
      (route) => route.isFirst,
      arguments: AppBottomNav.indexGallery,
    );
  }

  @override
  Widget build(BuildContext context) {
    // A tela de espera é sempre azul-marinho, como o resto do app.
    const onSurface = Colors.white;
    final working = !_hasError && !_hasFinished;

    return Scaffold(
      backgroundColor: BrandVisual.navy,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        forceMaterialTransparency: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: onSurface,
          ),
          onPressed: _goBackToHome,
        ),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: BrandBlueWash(isDark: true)),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, kToolbarHeight, 28, 24),
              child: Column(
                children: [
                  const Spacer(),
                  if (_hasError)
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.error_outline_rounded,
                        size: 60,
                        color: AppColors.error,
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth.clamp(0.0, 380.0);
                        return SizedBox(
                          width: width,
                          height: width * 420 / 480,
                          child: Lottie.asset(
                            'assets/animations/editai_fabiano_ia.json',
                            fit: BoxFit.contain,
                            repeat: true,
                            // Para assim que a edição termina.
                            animate: working,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.auto_awesome,
                              size: 80,
                              color: BrandVisual.blue,
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 24),
                  Text(
                    _hasError
                        ? 'Não foi possível concluir'
                        : 'Sua foto está ganhando vida! ✨',
                    style: BrandVisual.title(size: 26, color: onSurface),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _hasError
                        ? (_errorMessage ??
                            'Não foi possível concluir esta edição.')
                        : 'Nossa inteligência artificial está preparando sua '
                            'foto. Em alguns instantes, ela estará pronta!',
                    style: BrandVisual.text(
                      size: 15,
                      color: _hasError
                          ? AppColors.error
                          : onSurface.withValues(alpha: 0.75),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (working) ...[
                    const SizedBox(height: 22),
                    _RotatingStatus(isLongRunning: _isLongRunning),
                  ],
                  const Spacer(),
                  if (_hasError) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton(
                        onPressed: _openEditDetail,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: onSurface,
                          side: BorderSide(
                            color: onSurface.withValues(alpha: 0.4),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        child: const Text('Ver detalhes da edição'),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _goBackToHome,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: BrandVisual.blue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: Text(
                        _hasError ? 'Voltar' : 'Continuar usando o app',
                        style: BrandVisual.title(size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mensagens que se revezam enquanto a edição roda. Sem porcentagem: o
/// servidor não informa progresso, então não inventamos números.
class _RotatingStatus extends StatefulWidget {
  const _RotatingStatus({required this.isLongRunning});

  final bool isLongRunning;

  @override
  State<_RotatingStatus> createState() => _RotatingStatusState();
}

class _RotatingStatusState extends State<_RotatingStatus> {
  static const _messages = [
    'Analisando sua foto…',
    'Trabalhando na sua edição…',
    'Preparando o resultado…',
  ];
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 3200), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _messages.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.isLongRunning
        ? 'Está levando um pouco mais que o normal, mas já já fica pronta…'
        : _messages[_index];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.25),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        text,
        key: ValueKey(text),
        style: BrandVisual.text(
          size: 15,
          weight: FontWeight.w700,
          color: BrandVisual.blue,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
