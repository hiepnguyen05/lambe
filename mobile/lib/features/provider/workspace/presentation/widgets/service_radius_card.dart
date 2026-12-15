import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';

import '../../di/provider_workspace_providers.dart';

class ServiceRadiusCard extends ConsumerWidget {
  const ServiceRadiusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final currentRadius = ref.watch(
      providerDashboardProvider.select(
        (state) => state.value?.serviceRadius ?? 5,
      ),
    );
    const List<int> radiusOptions = [3, 5, 8, 12];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.near_me_outlined,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Bán kính nhận đơn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$currentRadius km quanh bạn',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GuidanceAnchor(
            id: 'provider_radius',
            child: Row(
              children: radiusOptions.map((radius) {
                final isSelected = radius == currentRadius;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: radius == radiusOptions.last ? 0 : 8,
                    ),
                    child: InkWell(
                      onTap: () async {
                        final error = await ref
                            .read(providerDashboardProvider.notifier)
                            .setRadius(radius);
                        if (error != null && context.mounted) {
                          AppDialog.error(context, message: error);
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colorScheme.primaryContainer
                              : colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: colorScheme.primaryContainer
                                        .withValues(alpha: 0.2),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          '$radius km',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: isSelected
                                ? colorScheme.onPrimary
                                : colorScheme.onSurfaceVariant,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Đặt trước tính quanh tâm khu vực đã lưu. Đặt ngay tính quanh GPS hiện tại.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: GuidanceAnchor(
              id: 'provider_service_area',
              child: TextButton.icon(
                onPressed: () async {
                  final saved = await context.push<bool>(
                    '/provider/service-area',
                  );
                  if (saved == true && context.mounted) {
                    AppDialog.success(
                      context,
                      message: 'Đã lưu khu vực phục vụ.',
                    );
                  }
                },
                icon: const Icon(Icons.edit_location_alt_outlined),
                label: const Text('Chỉnh khu vực phục vụ'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
