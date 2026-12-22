import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';
import 'package:mobile/features/provider/location/data/provider_location_device.dart';

import '../../di/provider_workspace_providers.dart';

class OnlineStatusCard extends ConsumerWidget {
  const OnlineStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isOnline = ref.watch(
      providerDashboardProvider.select(
        (state) => state.valueOrNull?.isOnline ?? false,
      ),
    );
    final verified = ref.watch(
      providerDashboardProvider.select(
        (s) => s.valueOrNull?.availabilityVerified == true,
      ),
    );
    final busy = ref.watch(
      providerDashboardProvider.select(
        (s) => s.valueOrNull?.isUpdating == true,
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface, // map to surface-container-lowest
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primaryContainer.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: isOnline && verified
                        ? Colors.green.shade500
                        : colorScheme.outline,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isOnline && verified
                          ? Colors.green.shade100
                          : Colors.grey.shade100,
                      width: 4,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        !verified
                            ? 'Chưa xác minh hoạt động'
                            : isOnline
                            ? 'Đang hoạt động'
                            : 'Đang tắt nhận khách',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        !verified
                            ? 'Tải lại để kiểm tra trạng thái server'
                            : isOnline
                            ? 'Đang nhận khách, kể cả khi chạy nền'
                            : 'Bật để nhận đơn và cập nhật GPS nền',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!verified)
            IconButton(
              tooltip: 'Kiểm tra trạng thái nhận đơn',
              icon: const Icon(Icons.refresh),
              onPressed: busy
                  ? null
                  : () => ref
                        .read(providerDashboardProvider.notifier)
                        .refreshAvailability(),
            ),
          GuidanceAnchor(
            id: 'provider_online',
            child: Switch(
              value: isOnline,
              onChanged: !verified || busy
                  ? null
                  : (value) async {
                      final error = await ref
                          .read(providerDashboardProvider.notifier)
                          .toggleOnlineStatus(
                            value,
                            confirmLocation: () async {
                              if (!context.mounted) return false;
                              var hasPermission = false;
                              try {
                                final permission =
                                    await Geolocator.checkPermission();
                                hasPermission =
                                    permission == LocationPermission.always ||
                                    permission == LocationPermission.whileInUse;
                              } catch (error) {
                                debugPrint(
                                  '[OnlineStatusCard] Location permission check failed: $error',
                                );
                              }
                              if (!hasPermission && context.mounted) {
                                final allowed = await showDialog<bool>(
                                  context: context,
                                  builder: (dialogContext) => AlertDialog(
                                    title: const Text('Bật nhận đơn gần bạn?'),
                                    content: const Text(
                                      'Lambe dùng vị trí để tìm khách gần bạn khi bạn bật nhận đơn. '
                                      'Vị trí tiếp tục được cập nhật khi bạn chuyển sang ứng dụng khác '
                                      'và hệ thống hiển thị thông báo hoặc chỉ báo vị trí. Bạn có thể tắt nhận đơn bất kỳ lúc nào. '
                                      'Nếu hệ điều hành buộc dừng Lambe hoặc GPS bị tắt, trạng thái online sẽ hết hạn khi không còn cập nhật vị trí.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, false),
                                        child: const Text('Để sau'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, true),
                                        child: const Text('Tiếp tục'),
                                      ),
                                    ],
                                  ),
                                );
                                if (allowed != true) return false;
                              }
                              return context.mounted;
                            },
                          );
                      if (error != null && context.mounted) {
                        AppDialog.error(context, message: error);
                      } else if (error == null &&
                          value &&
                          context.mounted &&
                          ref
                                  .read(providerDashboardProvider)
                                  .valueOrNull
                                  ?.isOnline ==
                              true) {
                        final issue = await providerOrderAlertIssue();
                        if (issue == null || !context.mounted) return;
                        final message = switch (issue) {
                          'notifications_disabled' => 'Thông báo Lambe đang bị tắt. Bạn có thể bỏ lỡ đơn mới khi không mở ứng dụng.',
                          'channel_silent' => 'Kênh thông báo đơn mới chưa bật đầy đủ âm thanh, rung hoặc mức ưu tiên cao.',
                          'ringer_silent' => 'Điện thoại đang để im lặng, chỉ rung hoặc âm lượng thông báo bằng 0. Đơn mới có thể không phát tiếng hoặc rung.',
                          _ => 'Chế độ Không làm phiền có thể chặn âm thanh và rung của đơn mới.',
                        };
                        final open = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Kiểm tra thông báo đơn hàng'),
                            content: Text(message),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Để sau'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Mở cài đặt'),
                              ),
                            ],
                          ),
                        );
                        if (open == true) {
                          await openProviderOrderAlertSettings(issue);
                        }
                      }
                    },
              activeThumbColor: colorScheme.onPrimary,
              activeTrackColor: colorScheme.primary,
              inactiveThumbColor: colorScheme.outline,
              inactiveTrackColor: colorScheme.outlineVariant,
            ),
          ),
        ],
      ),
    );
  }
}
