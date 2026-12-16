import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

enum QrSaveOutcome { savedToGallery, shared, failed }

class QrImageSaver {
  static const _channel = MethodChannel('com.lambe.mobile/media_store');

  static Future<QrSaveOutcome> downloadAndSave(
    String imageUrl, {
    required String fileName,
  }) async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          responseType: ResponseType.bytes,
        ),
      );
      final response = await dio.get<List<int>>(imageUrl);
      final rawBytes = response.data;
      if (rawBytes == null || rawBytes.isEmpty) {
        return QrSaveOutcome.failed;
      }
      final bytes = Uint8List.fromList(rawBytes);

      if (Platform.isAndroid) {
        try {
          final saved = await _channel.invokeMethod<bool>(
            'saveImageToGallery',
            {'bytes': bytes, 'fileName': fileName},
          );
          if (saved == true) {
            return QrSaveOutcome.savedToGallery;
          }
        } on MissingPluginException {
          // Fall back to system share/save sheet if native channel isn't mounted.
        } on PlatformException {
          // Fall back to system share/save sheet.
        }
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: fileName,
            ),
          ],
          text: 'Mã VietQR nạp ví Lambe',
        ),
      );
      return QrSaveOutcome.shared;
    } catch (_) {
      return QrSaveOutcome.failed;
    }
  }
}
