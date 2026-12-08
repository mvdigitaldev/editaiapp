import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:saver_gallery/saver_gallery.dart';

Future<bool> saveLocalImageToGallery(String path) async {
  try {
    final file = File(path);
    if (!await file.exists()) {
      return false;
    }

    final ext = path.contains('.') ? path.split('.').last.toLowerCase() : 'jpg';
    final fileName = 'editai_${DateTime.now().millisecondsSinceEpoch}.$ext';

    // Salva o arquivo como está. (`saveImage` decodifica e recomprime a
    // foto: perde qualidade, os dados EXIF e o HDR.)
    final result = await SaverGallery.saveFile(
      filePath: path,
      fileName: fileName,
      skipIfExists: false,
    );

    return result.isSuccess;
  } catch (_) {
    return false;
  }
}

Future<bool> saveRemoteImageToGallery(String url) async {
  try {
    final dio = Dio();
    final response = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );

    final data = response.data;
    if (data == null) return false;

    final bytes = Uint8List.fromList(data);
    final fileName = 'editai_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final result = await SaverGallery.saveImage(
      bytes,
      fileName: fileName,
      skipIfExists: false,
    );

    return result.isSuccess;
  } catch (_) {
    return false;
  }
}

Future<bool> saveBytesToGallery(Uint8List bytes) async {
  try {
    final fileName = 'editai_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final result = await SaverGallery.saveImage(
      bytes,
      fileName: fileName,
      skipIfExists: false,
    );
    return result.isSuccess;
  } catch (_) {
    return false;
  }
}

