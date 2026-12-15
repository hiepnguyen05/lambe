import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/app_search_bar.dart';

class HomePersonalizationSection extends StatelessWidget {
  final String userName;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onFilterTap;
  final VoidCallback? onSearchTap;

  const HomePersonalizationSection({
    super.key,
    required this.userName,
    this.onSearchChanged,
    this.onFilterTap,
    this.onSearchTap,
  });

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 11) return 'Chào buổi sáng';
    if (hour >= 11 && hour < 14) return 'Chào buổi trưa';
    if (hour >= 14 && hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Greeting & Subtitle
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_getGreeting()}, $userName 👋',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: AppColors.onSurface,
                letterSpacing: -0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            const Text(
              'Hôm nay bạn muốn đặt dịch vụ làm đẹp nào?',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textMuted,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Pill-shaped Search Bar with embedded Tune Filter Button
        AppSearchBar(
          readOnly: onSearchTap != null && onSearchChanged == null,
          onChanged: onSearchChanged,
          onTap: onSearchTap,
          onFilterTap: onFilterTap,
          hintText: 'Tìm dịch vụ, chuyên gia làm đẹp gần bạn...',
        ),
      ],
    );
  }
}
