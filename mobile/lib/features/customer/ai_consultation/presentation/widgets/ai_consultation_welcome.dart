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
      padding: EdgeInsets.fromLTRB(padding, 20, padding, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.25),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.categoryIconBg,
                    border: Border.all(color: AppColors.categoryIconBorder),
                  ),
                  child: const LambeMascot(
                    size: 92,
                    showShadow: false,
                    showSparkles: true,
                    isPlaying: false,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.categoryIconBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.categoryIconBorder),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 13.5,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Trợ lý AI Lambe',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Bạn đang muốn thay đổi điều gì?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Chia sẻ dịp sắp tới, chất tóc hoặc tình trạng da của bạn. Lambe tư vấn chi tiết trước, rồi mới gợi ý dịch vụ thật sự phù hợp.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                const Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _TrustTag(
                      icon: Icons.tips_and_updates_outlined,
                      label: 'Tư vấn 1-1',
                    ),
                    _TrustTag(
                      icon: Icons.sell_outlined,
                      label: 'Giá minh bạch',
                    ),
                    _TrustTag(
                      icon: Icons.home_outlined,
                      label: 'Phục vụ tại nhà',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              'Gợi ý nhanh cho bạn',
              style: TextStyle(
                color: AppColors.onSurface,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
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
                        horizontal: 13,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.outlineVariant.withValues(
                            alpha: 0.28,
                          ),
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.categoryIconBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.categoryIconBorder,
                              ),
                            ),
                            child: Icon(
                              prompt.icon,
                              color: AppColors.primary,
                              size: 19,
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
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: AppColors.primary,
                            size: 14,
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

class _TrustTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TrustTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
