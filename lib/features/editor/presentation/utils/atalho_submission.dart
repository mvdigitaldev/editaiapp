import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/enable_plans_provider.dart';
import '../../../../core/utils/image_resize_utils.dart';
import '../../../subscription/presentation/pro_plan_invite.dart';
import '../../../subscription/presentation/providers/credits_usage_provider.dart';
import '../../beauty_engine/di/beauty_engine_providers.dart';
import '../../domain/atalho_ia.dart';
import 'edit_submission_helpers.dart';
import 'face_ref_crops.dart';

/// Roda uma edição pronta (atalho) nas fotos escolhidas e abre o processamento.
///
/// Devolve true quando a edição foi aceita (a tela já navegou).
Future<bool> submitAtalhoEdit(
  BuildContext context,
  WidgetRef ref, {
  required AtalhoIa atalho,
  required List<String> imagePaths,
  String notes = '',
}) async {
  void say(String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  if (imagePaths.length < atalho.minImages) {
    say(atalho.minImages == 1
        ? 'Escolha uma foto primeiro.'
        : 'Escolha pelo menos ${atalho.minImages} fotos.');
    return false;
  }
  final paths = imagePaths.take(atalho.maxImages).toList();

  final plansOn = ref.read(enablePlansProvider).valueOrNull == true;
  final balance = ref.read(creditsUsageProvider).valueOrNull?.balance ?? 0;
  if (plansOn && balance < atalho.creditsFor(paths.length)) {
    await showOutOfAiCreditsOffer(context, ref);
    return false;
  }

  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) {
    say('Faça login para continuar.');
    return false;
  }

  try {
    // Mesmo tamanho das outras edições: 1,5 MP com uma foto, 1 MP com várias.
    final maxMp = paths.length > 1 ? 1.0 : 1.5;
    final storagePaths = <String>[];
    final faceRefPaths = <String>[];
    int? width;
    int? height;
    for (final local in paths) {
      final resized =
          await resizeAndCompressForEdit(inputPath: local, maxMegapixels: maxMp);
      final storagePath = '${user.id}/inputs/${const Uuid().v4()}.jpg';
      await Supabase.instance.client.storage
          .from(AppConfig.editInputsBucket)
          .upload(storagePath, resized.file,
              fileOptions: const FileOptions(upsert: false));
      storagePaths.add(storagePath);
      width ??= resized.width;
      height ??= resized.height;
      // Com uma foto só, manda também o rosto em close (o servidor usa nos
      // atalhos realistas para a FLUX não trocar o rosto da pessoa).
      if (paths.length == 1) {
        final crops = await FaceRefCrops.fromFile(
          resized.file,
          ref.read(faceMeshDetectorProvider),
          width: resized.width,
          height: resized.height,
        );
        for (final crop in crops) {
          final facePath = '${user.id}/inputs/${const Uuid().v4()}-rosto.jpg';
          try {
            await Supabase.instance.client.storage
                .from(AppConfig.editInputsBucket)
                .uploadBinary(facePath, crop,
                    fileOptions: const FileOptions(
                        upsert: false, contentType: 'image/jpeg'));
            faceRefPaths.add(facePath);
          } catch (_) {}
        }
      }
      try {
        await resized.file.delete();
      } catch (_) {}
    }

    final response = await DioClient().instance.post<Map<String, dynamic>>(
      '/functions/v1/editar-imagem-atalho',
      data: {
        'client_request_id': const Uuid().v4(),
        'slug': atalho.slug,
        'storage_paths': storagePaths,
        'width': width,
        'height': height,
        if (notes.trim().isNotEmpty) 'user_notes': notes.trim(),
        if (faceRefPaths.isNotEmpty) 'face_ref_paths': faceRefPaths,
      },
    );

    final data = response.data;
    final editId = readAcceptedEditId(data);
    if (editId == null) {
      say('Não foi possível iniciar a edição. Tente novamente.');
      return false;
    }
    final status = readAcceptedStatus(data);
    await trackAcceptedEdit(
      ref,
      editId: editId,
      operationType: 'edit_model',
      status: status,
      acceptedAt: readAcceptedAt(data),
    );
    if (!context.mounted) return true;
    openProcessingPage(
      context,
      editId: editId,
      beforePath: paths.first,
      status: status,
    );
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    if (showStorageLimitFeedback(context, e)) return false;
    if (e is DioException) {
      final code = e.response?.statusCode;
      final serverMsg = e.response?.data is Map
          ? (e.response!.data as Map)['error']?.toString()
          : null;
      if (code == 402) {
        await showOutOfAiCreditsOffer(context, ref);
        return false;
      }
      if ((code == 422 || code == 429 || code == 404) &&
          serverMsg != null &&
          serverMsg.isNotEmpty) {
        say(serverMsg);
        return false;
      }
    }
    say('Erro ao comunicar com o servidor. Verifique sua conexão e tente novamente.');
    return false;
  }
}
