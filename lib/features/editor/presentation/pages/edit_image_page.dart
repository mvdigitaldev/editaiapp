import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/image_resize_utils.dart';
import '../../../../core/theme/brand_visual.dart';
import '../../../../core/widgets/brand_blue_wash.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/prompt_input_field.dart';
import '../../../../core/widgets/upload_area.dart';
import '../../../subscription/presentation/pro_plan_invite.dart';
import '../../../subscription/presentation/providers/credits_usage_provider.dart';
import '../../data/atalhos_ia_datasource.dart';
import '../../domain/atalho_ia.dart';
import '../utils/atalho_submission.dart';
import '../utils/edit_submission_helpers.dart';
import '../widgets/atalhos_ia_widgets.dart';

class EditImagePage extends ConsumerStatefulWidget {
  const EditImagePage({super.key, this.initialImagePath});

  /// Foto já escolhida (ex.: vinda da câmera do Editaí).
  final String? initialImagePath;

  @override
  ConsumerState<EditImagePage> createState() => _EditImagePageState();
}

class _EditImagePageState extends ConsumerState<EditImagePage> {
  late String? _selectedImagePath = widget.initialImagePath;
  final _promptController = TextEditingController();
  bool _isLoading = false;

  /// Roda uma edição pronta (do card "Quero esse" ou do comando /natal).
  Future<void> _runAtalho(
    AtalhoIa atalho, {
    String notes = '',
    bool askFirst = true,
  }) async {
    if (_isLoading) return;
    _hideKeyboard();
    var paths = <String>[if (_selectedImagePath != null) _selectedImagePath!];
    if (askFirst || paths.length < atalho.minImages) {
      final req = await showAtalhoSheet(
        context,
        atalho: atalho,
        currentImagePath: _selectedImagePath,
        initialNotes: notes,
      );
      // Ao fechar o painel, o Flutter devolve o foco ao campo do pedido e o
      // teclado voltaria; fecha de novo.
      _hideKeyboard();
      if (req == null || !mounted) return;
      paths = req.imagePaths;
      notes = req.notes;
      if (!atalho.isMultiImage && paths.isNotEmpty) {
        setState(() => _selectedImagePath = paths.first);
      }
    }
    setState(() => _isLoading = true);
    final ok = await submitAtalhoEdit(
      context,
      ref,
      atalho: atalho,
      imagePaths: paths,
      notes: notes,
    );
    if (!ok && mounted) setState(() => _isLoading = false);
  }

  void _pickSlashSuggestion(AtalhoIa atalho) {
    final text = '${atalho.command} ';
    _promptController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _hideKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    // Pega também o foco que volta sozinho depois de fechar um painel.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }

  Future<void> _handleGenerate() async {
    final prompt = _promptController.text.trim();
    if (_isLoading) return;
    _hideKeyboard();

    // "/natal" ou "/trocarcenario na neve": edição pronta, sem reescrever o pedido.
    final slash = SlashCommand.parse(prompt);
    if (slash != null) {
      final List<AtalhoIa> all = ref.read(atalhosIaProvider).valueOrNull ??
          await ref.read(atalhosIaProvider.future);
      if (!mounted) return;
      final atalho = findAtalhoByCommand(all, slash.key);
      if (atalho == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Não existe a edição pronta /${slash.key}. Escolha uma da lista.'),
          ),
        );
        return;
      }
      await _runAtalho(
        atalho,
        notes: slash.rest,
        askFirst: atalho.isMultiImage || _selectedImagePath == null,
      );
      return;
    }

    if (_selectedImagePath == null || prompt.isEmpty) return;

    final plansOn = ref.read(enablePlansProvider).valueOrNull == true;
    final creditsAsync = ref.read(creditsUsageProvider);
    final balance = creditsAsync.valueOrNull?.balance ?? 0;
    if (plansOn && balance < 7) {
      await showOutOfAiCreditsOffer(context, ref);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        setState(() => _isLoading = false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Faça login para continuar.')),
        );
        return;
      }

      final result = await resizeAndCompressForEdit(
        inputPath: _selectedImagePath!,
        maxMegapixels: 1.5,
      );
      final storagePath = '${user.id}/inputs/${const Uuid().v4()}.jpg';
      await Supabase.instance.client.storage
          .from(AppConfig.editInputsBucket)
          .upload(storagePath, result.file,
              fileOptions: const FileOptions(upsert: false));
      try {
        await result.file.delete();
      } catch (_) {}

      final dio = DioClient();
      final clientRequestId = const Uuid().v4();
      final response = await dio.instance.post<Map<String, dynamic>>(
        '/functions/v1/editar-imagem-flux',
        data: {
          'client_request_id': clientRequestId,
          'user_prompt': prompt,
          'storage_path': storagePath,
          'width': result.width,
          'height': result.height,
        },
      );

      if (!mounted) return;

      final data = response.data;
      final editId = readAcceptedEditId(data);
      final acceptedStatus = readAcceptedStatus(data);
      final acceptedAt = readAcceptedAt(data);

      if (editId == null) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Não foi possível iniciar a edição. Tente novamente.'),
          ),
        );
        return;
      }

      await trackAcceptedEdit(
        ref,
        editId: editId,
        operationType: 'edit_image',
        status: acceptedStatus,
        acceptedAt: acceptedAt,
      );
      if (!mounted) return;
      openProcessingPage(
        context,
        editId: editId,
        beforePath: _selectedImagePath,
        status: acceptedStatus,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (showStorageLimitFeedback(context, e)) {
        return;
      }
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        if (statusCode == 402) {
          await showOutOfAiCreditsOffer(context, ref);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Erro ao comunicar com o servidor. Verifique sua conexão e tente novamente.'),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Erro ao comunicar com o servidor. Verifique sua conexão e tente novamente.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : BrandVisual.navy;

    return PopScope(
      canPop: !_isLoading,
      child: Scaffold(
        backgroundColor: isDark ? BrandVisual.navy : Colors.white,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          forceMaterialTransparency: true,
          foregroundColor: onSurface,
          title: Text(
            'Editar imagem',
            style: BrandVisual.title(size: 18, color: onSurface),
          ),
        ),
        body: Stack(
          children: [
            Positioned.fill(child: BrandBlueWash(isDark: isDark)),
            // Com extendBodyBehindAppBar, o SafeArea já desconta a barra do
            // título: somar kToolbarHeight de novo deixava um vão grande em cima.
            SafeArea(
              child: Padding(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UploadArea(
                              imagePath: _selectedImagePath,
                              onImageSelected: (File file) {
                                setState(() => _selectedImagePath = file.path);
                              },
                              title: 'Selecione uma imagem',
                              subtitle: 'Toque para carregar',
                              // Baixo, para as edições prontas começarem na
                              // metade da tela.
                              compact: true,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Descreva o que gostaria de fazer:',
                              style:
                                  BrandVisual.title(size: 18, color: onSurface),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Ou digite / para ver as edições prontas.',
                              style: BrandVisual.text(
                                size: 13,
                                color: onSurface.withValues(alpha: 0.65),
                              ),
                            ),
                            // As sugestões ficam acima do campo: embaixo, o
                            // teclado cobre e a pessoa não vê nada.
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _promptController,
                              builder: (context, value, _) => SlashSuggestions(
                                text: value.text,
                                isDark: isDark,
                                onPick: _pickSlashSuggestion,
                              ),
                            ),
                            const SizedBox(height: 8),
                            PromptInputField(
                              controller: _promptController,
                              maxLines: 2,
                              hintText:
                                  'Por exemplo: troque o fundo da foto por uma paisagem com pôr do sol',
                              micCaption: 'se preferir, peça por áudio',
                            ),
                            const SizedBox(height: 18),
                            AtalhosGallery(
                              isDark: isDark,
                              onChoose: (a) => _runAtalho(a),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
                      child: Consumer(
                        builder: (context, ref, _) {
                          final plansOn =
                              ref.watch(enablePlansProvider).valueOrNull ==
                                  true;
                          final creditsAsync = ref.watch(creditsUsageProvider);
                          final balance =
                              creditsAsync.valueOrNull?.balance ?? 0;
                          final isLoadingCredits = creditsAsync.isLoading;
                          final hasEnoughCredits = !plansOn ||
                              isLoadingCredits ||
                              balance >= 7;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () async {
                                  if (!hasEnoughCredits && !_isLoading) {
                                    await showOutOfAiCreditsOffer(context, ref);
                                  }
                                },
                                behavior: HitTestBehavior.opaque,
                                child: AbsorbPointer(
                                  absorbing: !hasEnoughCredits,
                                  child: AppButton(
                                    text: 'Gerar',
                                    onPressed: hasEnoughCredits
                                        ? _handleGenerate
                                        : null,
                                    icon: Icons.auto_awesome,
                                    width: double.infinity,
                                    isLoading: _isLoading,
                                  ),
                                ),
                              ),
                              if (plansOn && !isLoadingCredits && balance < 7) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Você precisa de 7 créditos. Toque no botão para comprar.',
                                  style: BrandVisual.text(
                                    size: 13,
                                    color: onSurface.withValues(alpha: 0.62),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
