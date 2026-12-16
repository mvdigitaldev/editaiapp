import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../beauty_engine/face_mesh/face_mesh_detector.dart';
import '../../beauty_engine/models/image_source.dart';

/// Recortes do rosto mandados junto com a foto para a FLUX manter a identidade
/// da pessoa nas edições prontas (o servidor diz à FLUX que são só referência).
///
/// Nos testes, só o prompt não bastava: a FLUX.2 redesenhava o rosto (mais fino,
/// pele mais clara). Com o rosto em close como segunda imagem, formato, nariz,
/// tom de pele e sardas ficaram iguais aos da foto.
class FaceRefCrops {
  static const maxFaces = 3;

  /// Rostos menores que isto (fração da área da foto) ficam de fora: são gente
  /// ao fundo, e o recorte sairia borrado.
  static const minFaceArea = 0.004;

  /// Recorta até [maxFaces] rostos de [jpegFile] (a foto já reduzida para envio).
  /// Devolve lista vazia se não houver rosto ou se a detecção falhar.
  static Future<List<Uint8List>> fromFile(
    File jpegFile,
    FaceMeshDetector detector, {
    required int width,
    required int height,
  }) async {
    try {
      final bytes = await jpegFile.readAsBytes();
      final faces = await detector
          .detectAll(ImageSource(bytes: bytes, width: width, height: height))
          .timeout(const Duration(seconds: 6));
      final boxes = faces
          .map((f) => f.boundingBox)
          .where((b) => b.width * b.height >= minFaceArea)
          .take(maxFaces)
          .map((b) => [b.left, b.top, b.right, b.bottom])
          .toList();
      if (boxes.isEmpty) return const [];
      return await compute(_cropAll, _CropJob(bytes, boxes));
    } catch (_) {
      return const [];
    }
  }
}

class _CropJob {
  const _CropJob(this.bytes, this.boxes);
  final Uint8List bytes;
  final List<List<double>> boxes;
}

List<Uint8List> _cropAll(_CropJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return const [];
  final image = img.bakeOrientation(decoded);
  final w = image.width.toDouble();
  final h = image.height.toDouble();
  final out = <Uint8List>[];
  for (final b in job.boxes) {
    // A caixa do MediaPipe vai da testa ao queixo: abre para pegar cabelo,
    // orelhas e pescoço, que também ajudam a reconhecer a pessoa.
    final bw = (b[2] - b[0]) * w;
    final bh = (b[3] - b[1]) * h;
    final cx = (b[0] + b[2]) / 2 * w;
    final cy = (b[1] + b[3]) / 2 * h;
    final side = math.max(bw, bh) * 1.7;
    final left = (cx - side / 2).clamp(0.0, w - 1);
    final top = (cy - side * 0.55).clamp(0.0, h - 1);
    final right = (cx + side / 2).clamp(left + 1, w);
    final bottom = (cy + side * 0.45).clamp(top + 1, h);
    var crop = img.copyCrop(
      image,
      x: left.round(),
      y: top.round(),
      width: (right - left).round(),
      height: (bottom - top).round(),
    );
    final longest = math.max(crop.width, crop.height);
    if (longest > 768) {
      final s = 768 / longest;
      crop = img.copyResize(
        crop,
        width: (crop.width * s).round(),
        height: (crop.height * s).round(),
        interpolation: img.Interpolation.cubic,
      );
    }
    // Rosto pequeno demais vira só borrão ampliado: não ajuda a FLUX.
    if (math.min(crop.width, crop.height) < 160) continue;
    out.add(Uint8List.fromList(img.encodeJpg(crop, quality: 90)));
  }
  return out;
}
