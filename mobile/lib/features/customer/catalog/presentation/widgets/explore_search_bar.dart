import 'package:flutter/material.dart';
import 'package:mobile/core/widgets/common/app_search_bar.dart';

class ExploreSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final VoidCallback? onFilterTap;
  final VoidCallback? onSubmitted;
  final bool hasActiveFilter;
  final String hintText;

  const ExploreSearchBar({
    super.key,
    required this.controller,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onClear,
    this.onFilterTap,
    this.onSubmitted,
    this.hasActiveFilter = false,
    this.hintText = 'Tìm dịch vụ, thợ tóc, spa gần bạn...',
  });

  @override
  Widget build(BuildContext context) {
    return AppSearchBar(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      onChanged: onChanged,
      onClear: onClear,
      onFilterTap: onFilterTap,
      onSubmitted: onSubmitted,
      hasActiveFilter: hasActiveFilter,
      hintText: hintText,
      margin: const EdgeInsets.symmetric(horizontal: 16),
    );
  }
}
