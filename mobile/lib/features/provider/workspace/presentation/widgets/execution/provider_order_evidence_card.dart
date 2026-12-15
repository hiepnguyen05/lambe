import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/app_cached_image.dart';

import '../../../di/provider_workspace_providers.dart';

/// Displays before/after work evidence photos for a provider order, fetching
/// short-lived signed URLs strictly on demand when the user taps "Xem".
class ProviderOrderEvidenceCard extends ConsumerStatefulWidget {
  final Map<String, dynamic> order;

  const ProviderOrderEvidenceCard({super.key, required this.order});

  @override
  ConsumerState<ProviderOrderEvidenceCard> createState() =>
      _ProviderOrderEvidenceCardState();
}

class _ProviderOrderEvidenceCardState
    extends ConsumerState<ProviderOrderEvidenceCard> {
  final Map<String, String> _urls = {};
  final Set<String> _loading = {};
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant ProviderOrderEvidenceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_expanded && oldWidget.order['evidence'] != widget.order['evidence']) {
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
    final orderId = widget.order['id']?.toString() ?? '';
    if (orderId.isEmpty) return;

    final items = ((widget.order['evidence'] as List?) ?? [])
        .whereType<Map>()
        .where((e) {
          final type = e['type']?.toString();
          final id = e['id']?.toString() ?? '';
          return id.isNotEmpty &&
              (type == 'BEFORE_WORK' || type == 'AFTER_WORK') &&
              !_urls.containsKey(id) &&
              !_loading.contains(id);
        })
        .toList();

    if (items.isEmpty) return;
    final repo = ref.read(providerOrdersRemoteDataSourceProvider);

    for (final item in items) {
      final evidenceId = item['id']!.toString();
      final rawPath = item['filePath']?.toString();
      _loading.add(evidenceId);
      try {
        final signedUrl = await repo.getEvidenceSignedUrl(orderId, evidenceId);
        final resolved = (signedUrl != null && signedUrl.isNotEmpty)
            ? signedUrl
            : (rawPath != null && rawPath.startsWith('http') ? rawPath : null);
        if (mounted && resolved != null && resolved.isNotEmpty) {
          setState(() => _urls[evidenceId] = resolved);
        }
      } catch (_) {
        if (mounted && rawPath != null && rawPath.startsWith('http')) {
          setState(() => _urls[evidenceId] = rawPath);
        }
      } finally {
        if (mounted) {
          setState(() => _loading.remove(evidenceId));
        } else {
          _loading.remove(evidenceId);
        }
      }
    }
  }

  void _openPreview(BuildContext context, String url, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ],
            ),
            Flexible(
              child: AppCachedImage(
                imageUrl: url,
                fit: BoxFit.contain,
                memCacheWidth: 1200,
                errorWidget: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Không tải được ảnh',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final evidenceList = ((widget.order['evidence'] as List?) ?? [])
        .whereType<Map>()
        .toList();
    final beforeList = evidenceList
        .where((e) => e['type'] == 'BEFORE_WORK')
        .toList();
    final afterList = evidenceList
        .where((e) => e['type'] == 'AFTER_WORK')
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
              _buildThumbStrip(context, beforeList, 'Trước khi làm'),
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
              _buildThumbStrip(context, afterList, 'Kết quả sau khi làm'),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildThumbStrip(
    BuildContext context,
    List<Map> items,
    String labelPrefix,
  ) {
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final id = items[index]['id']?.toString() ?? '';
          final url = _urls[id];
          return GestureDetector(
            onTap: url != null
                ? () => _openPreview(context, url, '$labelPrefix (${index + 1})')
                : null,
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
                      imageUrl: url,
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      memCacheWidth: 240,
                    ),
            ),
          );
        },
      ),
    );
  }
}
