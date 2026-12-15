import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/error/app_failure.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../di/partner_providers.dart';
import '../../domain/entities/provider_application_entity.dart';

String partnerRouteForStep(PartnerApplicationStep step) {
  return switch (step) {
    PartnerApplicationStep.info => '/partner/info',
    PartnerApplicationStep.services => '/partner/services',
    PartnerApplicationStep.identity => '/partner/identity',
    PartnerApplicationStep.expertise => '/partner/expertise',
    PartnerApplicationStep.submit => '/partner/submit',
  };
}

Future<void> startIndividualPartnerRegistration(
  BuildContext context,
  WidgetRef ref,
) async {
  final notifier = ref.read(partnerNotifierProvider.notifier);
  final success = await notifier.createApplication('INDIVIDUAL');
  if (success && context.mounted) {
    context.push('/partner/info');
    return;
  }
  if (!context.mounted) return;

  final error = ref.read(partnerNotifierProvider).error;
  if (error is AppFailure && error.statusCode == 409) {
    final application = await notifier.loadLatestApplication();
    if (!context.mounted) return;
    if (application != null && application.isEditable) {
      final shouldResume = await showPartnerResumeDialog(context);
      if (shouldResume && context.mounted) {
        context.push(partnerRouteForStep(application.resumeStep));
      }
      return;
    }
    if (application != null && !application.isEditable) {
      context.push('/partner/status');
      return;
    }
  }

  if (context.mounted) {
    AppDialog.showErrorDialog(
      context,
      message: error?.toString() ?? 'Không thể tạo hồ sơ đăng ký.',
    );
  }
}

Future<bool> showPartnerResumeDialog(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Tiếp tục hồ sơ?',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF0B1C30),
            ),
          ),
          content: const Text(
            'Bạn còn một hồ sơ đăng ký đối tác chưa hoàn tất. Bạn có muốn tiếp tục từ bước đang dở không?',
            style: TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Để sau'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
              ),
              child: const Text('Tiếp tục'),
            ),
          ],
        ),
      ) ??
      false;
}
