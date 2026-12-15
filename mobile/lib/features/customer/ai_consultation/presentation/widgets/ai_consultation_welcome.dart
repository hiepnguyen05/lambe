import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';
import 'package:mobile/core/widgets/mascot/lambe_mascot.dart';

class AiConsultationWelcome extends StatelessWidget {
  final ValueChanged<String> onPromptSelected;

  const AiConsultationWelcome({super.key, required this.onPromptSelected});

  static const _prompts = <({IconData icon, String label, String subtitle})>[
    (
      icon: Icons.content_cut_rounded,
      label: 'Gợi ý kiểu tóc đi hẹn hò',
      subtitle: 'Tư vấn kiểu tóc hợp gương mặt & dịp đặc biệt',
    ),
    (
      icon: Icons.face_retouching_natural_rounded,
      label: 'Trang điểm nhẹ cho buổi gặp đầu tiên',
      subtitle: 'Tông makeup tự nhiên, tươi tắn & bền màu',
    ),
    (
      icon: Icons.spa_outlined,
      label: 'Chăm sóc nào hợp với da dầu?',
      subtitle: 'Gợi ý liệu trình chăm sóc da & làm sạch sâu',
    ),
    (
      icon: Icons.location_on_outlined,
      label: 'Tìm chuyên viên phù hợp gần tôi',
      subtitle: 'Kết nối thợ làm đẹp uy tín quanh vị trí của bạn',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final padding = AppBreakpoints.horizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 24, padding, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: const LambeMascot(
              size: 112,
              showShadow: true,
              showSparkles: true,
              isPlaying: false,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primaryFixed.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'Trợ lý AI Lambe',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Bạn đang muốn thay đổi điều gì?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.onSurface,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Hãy kể về dịp sắp tới, phong cách hoặc điều bạn đang băn khoăn. Lambe sẽ tư vấn trước, rồi mới gợi ý dịch vụ khi thật sự phù hợp.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Gợi ý nhanh cho bạn',
            style: TextStyle(
              color: AppColors.onSurface,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ..._prompts.map(
            (prompt) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppPressScale(
                child: Material(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () => onPromptSelected(prompt.label),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.outlineVariant.withValues(
                            alpha: 0.25,
                          ),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.025),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppColors.primaryFixed.withValues(
                                alpha: 0.32,
                              ),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              prompt.icon,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  prompt.label,
                                  style: const TextStyle(
                                    color: AppColors.onSurface,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  prompt.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: AppColors.primary,
                              size: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
