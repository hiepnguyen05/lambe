import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/partner_services_validator.dart';
import '../../di/partner_providers.dart';

import 'package:mobile/core/utils/vietnamese_search_utils.dart';
import 'package:mobile/core/widgets/common/app_search_bar.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../models/partner_service_form_model.dart';
import '../widgets/services/partner_compact_service_card.dart';
import '../widgets/form/partner_registration_progress.dart';
import '../widgets/services/partner_service_card.dart';
import '../widgets/services/partner_service_instruction_dialog.dart';
import '../widgets/services/partner_suggest_service_modal.dart';

class PartnerServicesScreen extends ConsumerStatefulWidget {
  const PartnerServicesScreen({super.key});

  @override
  ConsumerState<PartnerServicesScreen> createState() =>
      _PartnerServicesScreenState();
}

class _PartnerServicesScreenState extends ConsumerState<PartnerServicesScreen> {
  List<PartnerServiceFormModel> _masterServices = [];
  bool _isLoadingData = true;
  String _searchQuery = '';
  String? _selectedCategory;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadServices();

    // Tự động hiển thị hướng dẫn khi mới vào màn hình
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showInstructionDialog();
    });
  }

  void _showInstructionDialog() {
    PartnerServiceInstructionDialog.show(context);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    for (final service in _masterServices) {
      service.dispose();
    }
    super.dispose();
  }

  Future<void> _loadServices() async {
    try {
      final services = await ref.read(masterServicesProvider.future);
      if (mounted) {
        setState(() {
          _masterServices = services
              .map(PartnerServiceFormModel.fromCatalog)
              .toList();
          _isLoadingData = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingData = false;
        });
        AppDialog.showErrorDialog(
          context,
          message: 'Lỗi khi tải danh sách dịch vụ: $e',
        );
      }
    }
  }

  Future<void> _submit() async {
    final result = PartnerServicesValidator.validate(_masterServices);
    if (!result.isValid) {
      AppDialog.showErrorDialog(context, message: result.errorMessage!);
      return;
    }

    final success = await ref
        .read(partnerNotifierProvider.notifier)
        .addServicesAndSuggestions(result.services, result.suggestions);

    if (success && mounted) {
      context.push('/partner/identity');
    }
  }

  void _showSuggestServiceModal() async {
    // Collect unique categories for dropdown
    final categories = <String, String>{};
    for (final service in _masterServices) {
      if (service.categoryId != null) {
        categories[service.categoryId!] = service.category;
      }
    }

    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PartnerSuggestServiceModal(categories: categories),
    );

    if (!mounted) return;
    if (result is PartnerServiceFormModel) {
      setState(() {
        _masterServices.insert(0, result);
        _searchQuery = '';
        _searchCtrl.clear();
        _selectedCategory = null;
      });
      AppDialog.showMessageDialog(
        context,
        title: 'Thành công',
        message: 'Đã thêm dịch vụ đề xuất vào danh sách của bạn. Vui lòng bấm "Tiếp tục" để gửi hồ sơ.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(partnerNotifierProvider);

    // Split services into selected (isSaved) and unselected
    final selectedServices = _masterServices.where((s) => s.isSaved).toList();
    var unselectedServices = _masterServices.where((s) => !s.isSaved).toList();

    // Filter logic ONLY applies to unselected services
    if (_searchQuery.isNotEmpty) {
      final normalizedQuery = VietnameseSearchUtils.removeDiacritics(
        _searchQuery,
      ).toLowerCase();
      unselectedServices = unselectedServices.where((s) {
        final normalizedName = VietnameseSearchUtils.removeDiacritics(
          s.name,
        ).toLowerCase();
        return normalizedName.contains(normalizedQuery);
      }).toList();
    }
    if (_selectedCategory != null) {
      unselectedServices = unselectedServices
          .where((s) => s.category == _selectedCategory)
          .toList();
    }

    // Extract categories from ALL services
    final availableCategories = _masterServices
        .map((s) => s.category)
        .toSet()
        .toList();
    availableCategories.sort();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Dịch vụ cung cấp',
          style: TextStyle(
            color: Color(0xFF0B1C30),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0B1C30)),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline, color: Color(0xFF0F766E)),
            onPressed: _showInstructionDialog,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const PartnerRegistrationProgress(
              currentStep: PartnerRegistrationStep.services,
            ),
            // Header Search & Filter section
            Container(
              color: Colors.white,
              padding: const EdgeInsets.only(
                left: 20,
                right: 20,
                top: 8,
                bottom: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn dịch vụ bạn chuyên môn',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0B1C30),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Search Bar
                  AppSearchBar(
                    controller: _searchCtrl,
                    hintText: 'Tìm kiếm dịch vụ...',
                    onChanged: (val) {
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(
                        const Duration(milliseconds: 120),
                        () {
                          if (mounted && _searchQuery != val) {
                            setState(() => _searchQuery = val);
                          }
                        },
                      );
                    },
                    onClear: () {
                      _searchDebounce?.cancel();
                      _searchCtrl.clear();
                      if (_searchQuery.isNotEmpty) {
                        setState(() => _searchQuery = '');
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  // Categories Filter Row
                  if (availableCategories.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildFilterChip(
                            'Tất cả',
                            _selectedCategory == null,
                            () => setState(() => _selectedCategory = null),
                          ),
                          ...availableCategories.map(
                            (cat) => _buildFilterChip(
                              cat,
                              _selectedCategory == cat,
                              () => setState(() => _selectedCategory = cat),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // List Services (virtualized via CustomScrollView + SliverList.builder)
            Expanded(
              child: _isLoadingData
                  ? const Center(child: CircularProgressIndicator())
                  : CustomScrollView(
                      slivers: [
                        if (unselectedServices.isNotEmpty) ...[
                          const SliverPadding(
                            padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                            sliver: SliverToBoxAdapter(
                              child: Text(
                                'TẤT CẢ DỊCH VỤ',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6B7280),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            sliver: SliverList.builder(
                              itemCount: unselectedServices.length,
                              itemBuilder: (context, index) {
                                final s = unselectedServices[index];
                                return PartnerServiceCard(
                                  key: ValueKey('unselected_${s.id}'),
                                  service: s,
                                  onToggleExpand: () => setState(
                                    () => s.isExpanded = !s.isExpanded,
                                  ),
                                  onSave: () => setState(() {
                                    s.isSaved = true;
                                    s.isExpanded = false;
                                  }),
                                );
                              },
                            ),
                          ),
                        ] else if (selectedServices.isEmpty) ...[
                          const SliverPadding(
                            padding: EdgeInsets.all(52),
                            sliver: SliverToBoxAdapter(
                              child: Center(
                                child: Text(
                                  'Không tìm thấy dịch vụ phù hợp',
                                  style: TextStyle(color: Color(0xFF6B7280)),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (selectedServices.isNotEmpty) ...[
                          const SliverPadding(
                            padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
                            sliver: SliverToBoxAdapter(
                              child: Text(
                                'DỊCH VỤ ĐÃ CHỌN',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F766E),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            sliver: SliverList.builder(
                              itemCount: selectedServices.length,
                              itemBuilder: (context, index) {
                                final s = selectedServices[index];
                                return PartnerCompactSelectedCard(
                                  key: ValueKey('selected_${s.id}'),
                                  service: s,
                                  onEdit: () => setState(() {
                                    s.isSaved = false;
                                    s.isExpanded = true;
                                  }),
                                  onRemove: () => setState(s.reset),
                                );
                              },
                            ),
                          ),
                        ] else
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 20),
                          ),
                      ],
                    ),
            ),

            // Suggest button if not found
            if (!_isLoadingData)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextButton.icon(
                  onPressed: _showSuggestServiceModal,
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: Color(0xFF0F766E),
                  ),
                  label: const Text(
                    'Đề xuất dịch vụ mới',
                    style: TextStyle(
                      color: Color(0xFF0F766E),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

            // Bottom Submit Button
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: state.isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  elevation: 0,
                ),
                child: state.isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Tiếp tục',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0B1C30) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF4B5563),
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
