import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/app_cached_image.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../../domain/entities/customer_order_entity.dart';
import '../../providers/customer_orders_providers.dart';

class CustomerOrderEvidenceCard extends ConsumerStatefulWidget {
  final CustomerOrderEntity order;

  const CustomerOrderEvidenceCard({super.key, required this.order});

  @override
  ConsumerState<CustomerOrderEvidenceCard> createState() =>
      _CustomerOrderEvidenceCardState();
}

class _CustomerOrderEvidenceCardState
    extends ConsumerState<CustomerOrderEvidenceCard> {
  final Map<String, String> _urls = {};
  final Set<String> _loading = {};
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant CustomerOrderEvidenceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_expanded && oldWidget.order.evidence != widget.order.evidence) {
      _loadMissing();
    }
  }

  void _toggleExpanded() {
    final next = !_expanded;
    setState(() => _expanded = next);
    if (next) {
      _loadMissing();
    }
  }

  Future<void> _loadMissing() async {
    final repo = ref.read(customerOrdersRepositoryProvider);
    final items = widget.order.evidence.where(
      (e) =>
          (e.type == 'BEFORE_WORK' || e.type == 'AFTER_WORK') &&
          !_urls.containsKey(e.id) &&
          !_loading.contains(e.id),
    );
    for (final item in items.toList()) {
      _loading.add(item.id);
      try {
        final url = await repo.getEvidenceSignedUrl(widget.order.id, item.id);
        if (mounted && url != null && url.isNotEmpty) {
          setState(() => _urls[item.id] = url);
        }
      } catch (_) {
        // Retry on next tap/refresh.
      } finally {
        _loading.remove(item.id);
      }
    }
  }

  void _openPreview(BuildContext context, String url, String title) =>
      AppDialog.imagePreview(context, url: url, title: title);

  @override
  Widget build(BuildContext context) {
    final beforeList = widget.order.evidence
        .where((e) => e.type == 'BEFORE_WORK')
        .toList();
    final afterList = widget.order.evidence
        .where((e) => e.type == 'AFTER_WORK')
        .toList();
    final totalCount = beforeList.length + afterList.length;
    if (totalCount == 0) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.photo_library_outlined,
                size: 18,
                color: Color(0xFF0F766E),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hình ảnh thực hiện',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$totalCount ảnh',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _toggleExpanded,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.categoryIconFg,
                  backgroundColor: AppColors.categoryIconBg,
                  side: const BorderSide(color: AppColors.categoryIconBorder),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
                child: Text(
                  _expanded ? 'Ẩn' : 'Xem',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_expanded) ...[
            if (beforeList.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Trước khi làm (${beforeList.length})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: beforeList.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final url = _urls[beforeList[index].id];
                    return _EvidenceThumbTile(
                      url: url,
                      onTap: url != null
                          ? () => _openPreview(
                              context,
                              url,
                              'Trước khi làm (${index + 1})',
                            )
                          : null,
                    );
                  },
                ),
              ),
            ],
            if (afterList.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Kết quả sau khi làm (${afterList.length})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: afterList.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final url = _urls[afterList[index].id];
                    return _EvidenceThumbTile(
                      url: url,
                      onTap: url != null
                          ? () => _openPreview(
                              context,
                              url,
                              'Kết quả sau khi làm (${index + 1})',
                            )
                          : null,
                    );
                  },
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _EvidenceThumbTile extends StatelessWidget {
  final String? url;
  final VoidCallback? onTap;

  const _EvidenceThumbTile({required this.url, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: url == null
            ? Container(
                width: 84,
                height: 84,
                color: const Color(0xFFF1F5F9),
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : AppCachedImage(
                imageUrl: url!,
                width: 84,
                height: 84,
                fit: BoxFit.cover,
                memCacheWidth: 240,
              ),
      ),
    );
  }
}
