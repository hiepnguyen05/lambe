import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/feedback/app_dialog.dart';

abstract class PhoneLauncher {
  static Future<void> call(
    BuildContext context,
    String phone, {
    String? emptyMessage,
    String? failureMessage,
  }) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.isEmpty) {
      if (context.mounted) {
        await AppDialog.error(
          context,
          message: emptyMessage ?? 'Chưa có số điện thoại liên hệ.',
        );
      }
      return;
    }

    final uri = Uri(scheme: 'tel', path: cleanPhone);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await AppDialog.error(
          context,
          message:
              failureMessage ??
              'Không thể mở ứng dụng gọi điện trên thiết bị ($phone).',
        );
      }
    } catch (_) {
      if (context.mounted) {
        await AppDialog.error(
          context,
          message:
              failureMessage ??
              'Không thể mở ứng dụng gọi điện trên thiết bị ($phone).',
        );
      }
    }
  }
}
