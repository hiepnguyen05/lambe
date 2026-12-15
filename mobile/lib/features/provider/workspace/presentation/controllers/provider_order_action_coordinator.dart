import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:mobile/core/utils/phone_launcher.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_reason_dialog.dart';

import '../../di/provider_workspace_providers.dart';
import '../../domain/entities/provider_order_entity.dart';
import '../widgets/execution/provider_cancellation_bottom_sheet.dart';
import '../widgets/execution/provider_order_action_dialogs.dart';

/// Điều phối các thao tác thiết bị & hành động bên ngoài cho màn thực thi đơn thợ
/// (camera/upload bằng chứng, GPS đến nơi, gọi điện, điều hướng Google Maps, dialog hủy/từ chối).
abstract class ProviderOrderActionCoordinator {
  static Future<void> callCustomer(BuildContext context, String phone) {
    return PhoneLauncher.call(
      context,
      phone,
      emptyMessage: 'Chưa có số điện thoại của khách hàng.',
      failureMessage: 'Không thể mở ứng dụng gọi điện trên thiết bị.',
    );
  }

  static Future<void> openExternalNavigation(
    BuildContext context,
    LatLng destination,
  ) async {
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${destination.latitude},${destination.longitude}',
      'travelmode': 'driving',
      'dir_action': 'navigate',
    });
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      await AppDialog.error(
        context,
        message: 'Không thể mở ứng dụng chỉ đường Google Maps.',
      );
    }
  }

  static Future<bool> pickAndUploadEvidence({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
    required String type,
  }) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 72,
      );
      if (picked == null) return false;

      double? lat;
      double? lng;

      if (type == 'ARRIVAL') {
        final coordinator = ref.read(providerLocationCoordinatorProvider);
        try {
          final pos = await coordinator.capture(requestPermission: true);
          lat = pos.latitude;
          lng = pos.longitude;
        } catch (_) {
          final fallback = coordinator.currentPosition;
          lat = fallback?.latitude;
          lng = fallback?.longitude;
        }
        if (lat == null || lng == null) {
          if (context.mounted) {
            await AppDialog.error(
              context,
              message: 'Cần bật vị trí thiết bị để chụp ảnh xác nhận đã đến.',
            );
          }
          return false;
        }
      }

      return await ref
          .read(providerOrderExecutionNotifierProvider(orderId).notifier)
          .uploadEvidence(type, picked.path, latitude: lat, longitude: lng);
    } catch (e) {
      if (context.mounted) {
        await AppDialog.error(
          context,
          message:
              'Không thể chụp/tải ảnh: ${e.toString().replaceFirst("Exception: ", "")}',
        );
      }
      return false;
    }
  }

  static Future<void> markArrived({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) async {
    try {
      final position = await ref
          .read(providerLocationCoordinatorProvider)
          .capture(requestPermission: true);
      if (position.accuracy > ProviderOrderEntity.maxArrivalGpsAccuracyMeters) {
        throw StateError(
          'GPS chưa đủ chính xác. Vui lòng ra nơi thoáng và thử lại.',
        );
      }
      await ref
          .read(providerOrderExecutionNotifierProvider(orderId).notifier)
          .markArrived(
            latitude: position.latitude,
            longitude: position.longitude,
            accuracyMeters: position.accuracy,
            capturedAt: position.timestamp,
          );
    } catch (error) {
      if (context.mounted) {
        await AppDialog.error(
          context,
          message: error is StateError
              ? error.message
              : 'Không lấy được GPS mới. Vui lòng thử lại.',
        );
      }
    }
  }

  static void showCancellationFlow({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
    required ProviderOrderEntity order,
  }) {
    if (order.status == 'ACCEPTED') {
      showAcceptedCancellation(context: context, ref: ref, orderId: orderId);
      return;
    }
    ProviderCancellationBottomSheet.show(
      context,
      status: order.status,
      evidenceList: (order.raw['evidence'] as List<dynamic>?) ?? const [],
      contactAttempts: order.contactAttempts,
      onPickIncident: () => pickAndUploadEvidence(
        context: context,
        ref: ref,
        orderId: orderId,
        type: 'INCIDENT',
      ),
      onSubmit: (reason, detail) => ref
          .read(providerOrderExecutionNotifierProvider(orderId).notifier)
          .requestCancellation(reason: reason, detail: detail),
    );
  }

  static Future<void> showAcceptedCancellation({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) {
    return ProviderOrderActionDialogs.showAcceptedCancellation(
      context,
      onSubmit: (reason) => ref
          .read(providerOrderExecutionNotifierProvider(orderId).notifier)
          .cancelOrder(reason: reason),
    );
  }

  static Future<void> showRejectOrder({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) {
    return ProviderOrderActionDialogs.showRejectOrder(
      context,
      onSubmit: (reason) => ref
          .read(providerOrderExecutionNotifierProvider(orderId).notifier)
          .rejectOrder(reason: reason),
    );
  }

  static Future<void> reportUnpaid({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) async {
    final reason = await showPaymentDisputeReasonDialog(context);
    if (!context.mounted || reason == null) return;
    final success = await ref
        .read(providerOrderExecutionNotifierProvider(orderId).notifier)
        .openPaymentDispute(reason);
    if (!context.mounted) return;
    ref.invalidate(providerOrdersListProvider);
    if (!success) {
      final error = ref
          .read(providerOrderExecutionNotifierProvider(orderId))
          .errorMessage;
      await AppDialog.error(
        context,
        message:
            error ?? 'Chưa gửi được báo cáo. Vui lòng tải lại trạng thái.',
      );
    }
  }
}
