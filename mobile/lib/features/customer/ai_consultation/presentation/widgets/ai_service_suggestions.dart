import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';

import '../../domain/entities/ai_consultation_entities.dart';

sealed class AiConsultationContentBlock {
  const AiConsultationContentBlock();
}

class AiTextContentBlock extends AiConsultationContentBlock {
  final String text;

  const AiTextContentBlock(this.text);
}

class AiServiceContentBlock extends AiConsultationContentBlock {
  final AiSuggestedServiceEntity service;
  final int order;

  const AiServiceContentBlock(this.service, {required this.order});
}

/// Builds interleaved advice text + service card blocks when multiple services
/// are recommended alongside multi-sentence/paragraph advice.
/// Returns `null` when interleaving does not apply (e.g. < 2 services or 1
/// short sentence), so callers can fall back to the standard grouped section.
List<AiConsultationContentBlock>? buildInterleavedConsultationBlocks(
  String reply,
  List<AiSuggestedServiceEntity> services,
) {
  final trimmed = reply.trim();
  final activeServices = services.take(3).toList(growable: false);
  if (trimmed.isEmpty || activeServices.length < 2) return null;

  final paragraphs = trimmed
      .split(RegExp(r'\n+'))
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
  final useParagraphJoin = paragraphs.length >= 2;
  final segments = useParagraphJoin
      ? paragraphs
      : trimmed
            .split(RegExp(r'(?<=[.!?])\s+'))
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false);

  if (segments.length < 2) return null;

  final normalizedSegments = segments.map(_normalizeVietnamese).toList();
  final segmentTokenSets = normalizedSegments
      .map((text) => text.split(' ').where((w) => w.isNotEmpty).toSet())
      .toList();

  final placedAfter = List.generate(
    segments.length,
    (_) => <AiSuggestedServiceEntity>[],
  );
  final matchedIndices = <int>{};
  final unplaced = <AiSuggestedServiceEntity>[];

  for (final service in activeServices) {
    final normalizedName = _normalizeVietnamese(service.name);
    final tokens = _serviceKeywords(normalizedName);
    final domainHints = _serviceDomainHints(normalizedName);

    var bestIndex = -1;
    var bestScore = 0;

    for (var i = 0; i < segments.length; i++) {
      var score = 0;
      if (normalizedName.isNotEmpty &&
          (' ${normalizedSegments[i]} ').contains(' $normalizedName ')) {
        score += 100;
      }
      if (tokens.isNotEmpty) {
        final overlap = tokens
            .where((token) => segmentTokenSets[i].contains(token))
            .length;
        score += overlap * 12;
      }
      if (domainHints.isNotEmpty) {
        final hintHits = domainHints
            .where((hint) => (' ${normalizedSegments[i]} ').contains(' $hint '))
            .length;
        score += hintHits * 10;
      }
      if (score > 0 && placedAfter[i].isEmpty) {
        // Prefer spreading cards onto distinct segments when scores are close.
        score += 4;
      }
      if (score > bestScore) {
        bestScore = score;
        bestIndex = i;
      }
    }

    if (bestIndex >= 0) {
      placedAfter[bestIndex].add(service);
      matchedIndices.add(bestIndex);
    } else {
      unplaced.add(service);
    }
  }

  // Never wedge unrelated service cards under paragraphs talking about another topic.
  // Only interleave when at least two distinct paragraphs match suggested services.
  if (matchedIndices.length < 2) return null;

  if (unplaced.isNotEmpty) {
    placedAfter[segments.length - 1].addAll(unplaced);
  }

  final blocks = <AiConsultationContentBlock>[];
  final textBuffer = <String>[];
  final joiner = useParagraphJoin ? '\n\n' : ' ';
  var order = 0;

  for (var i = 0; i < segments.length; i++) {
    textBuffer.add(segments[i]);
    if (placedAfter[i].isNotEmpty) {
      blocks.add(AiTextContentBlock(textBuffer.join(joiner)));
      textBuffer.clear();
      for (final service in placedAfter[i]) {
        order++;
        blocks.add(AiServiceContentBlock(service, order: order));
      }
    }
  }
  if (textBuffer.isNotEmpty) {
    blocks.add(AiTextContentBlock(textBuffer.join(joiner)));
  }

  return blocks;
}

class AiServiceSuggestions extends StatelessWidget {
  final List<AiSuggestedServiceEntity> services;
  final ValueChanged<AiSuggestedServiceEntity> onServiceSelected;
  final ValueChanged<AiSuggestedServiceEntity>? onFindProvider;
  final Set<String> actionableIds;

  const AiServiceSuggestions({
    super.key,
    required this.services,
    required this.onServiceSelected,
    this.onFindProvider,
    this.actionableIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) return const SizedBox.shrink();

    final visible = services.take(3).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                size: 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              const Text(
                'Dịch vụ phù hợp',
                style: TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < visible.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i < visible.length - 1 ? 8 : 0),
              child: AiServiceCard(
                service: visible[i],
                onTap: () => onServiceSelected(visible[i]),
                onFindProvider:
                    actionableIds.contains(visible[i].id) &&
                        onFindProvider != null
                    ? () => onFindProvider!(visible[i])
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class AiServiceCard extends StatelessWidget {
  final AiSuggestedServiceEntity service;
  final VoidCallback onTap;
  final int? orderBadge;
  final VoidCallback? onFindProvider;

  const AiServiceCard({
    super.key,
    required this.service,
    required this.onTap,
    this.orderBadge,
    this.onFindProvider,
  });

  @override
  Widget build(BuildContext context) {
    final reason = service.fitReason?.trim() ?? '';
    final tradeoff = service.tradeoff?.trim() ?? '';
    final relationship = switch (service.relationship) {
      'ALTERNATIVE' => 'Phương án thay thế',
      'RELATED' => 'Dịch vụ bổ trợ',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reason.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              reason,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.onSurface,
              ),
            ),
          ),
        if (tradeoff.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tradeoff,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
        AppPressScale(
          child: Material(
            color: AppColors.categoryIconBg,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.categoryIconBorder),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 3.5, color: AppColors.primary),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(11, 10, 10, 10),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: AppColors.categoryIconBorder,
                                  ),
                                ),
                                child: service.coverImageUrl?.isNotEmpty == true
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: CachedNetworkImage(
                                          imageUrl: service.coverImageUrl!,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, __, ___) => Icon(
                                            _serviceIcon(service.name),
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        _serviceIcon(service.name),
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (relationship != null ||
                                        orderBadge != null) ...[
                                      Text(
                                        relationship ??
                                            'Gợi ý #$orderBadge · Dịch vụ phù hợp',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.primaryContainer,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.1,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                    ],
                                    Text(
                                      service.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.onSurface,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 2,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors
                                                .surfaceContainerLowest,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              _priceRange(service),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: const TextStyle(
                                                color: AppColors.primary,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (orderBadge == null)
                                          const Text(
                                            'Khung giá tham khảo',
                                            style: TextStyle(
                                              color: AppColors.textMuted,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        if (service.durationMinutes != null)
                                          Text(
                                            '${service.durationMinutes} phút',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.18,
                                    ),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Xem',
                                      style: TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 1),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 15,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (onFindProvider != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onFindProvider,
              icon: const Icon(Icons.person_search_rounded, size: 17),
              label: const Text('Tìm chuyên viên'),
            ),
          ),
      ],
    );
  }

  String _priceRange(AiSuggestedServiceEntity service) {
    final formatter = CurrencyUtils.vndDecimal;
    if (service.minPriceAmount <= 0 && service.maxPriceAmount <= 0) {
      return 'Xem giá từ chuyên viên';
    }
    if (service.maxPriceAmount <= service.minPriceAmount) {
      return '${formatter.format(service.minPriceAmount)}\u00A0đ';
    }
    return '${formatter.format(service.minPriceAmount)} - '
        '${formatter.format(service.maxPriceAmount)}\u00A0đ';
  }

  IconData _serviceIcon(String name) {
    final n = _normalizeVietnamese(name);
    if (n.contains('goi dau') || n.contains('goi')) {
      return Icons.water_drop_outlined;
    }
    if (n.contains('toc') ||
        n.contains('cat') && !n.contains('cat da') ||
        n.contains('uon') ||
        n.contains('nhuom')) {
      return Icons.content_cut_rounded;
    }
    if (n.contains('nail') || n.contains('mong') || n.contains('gel')) {
      return Icons.brush_outlined;
    }
    if (n.contains('trang diem') || n.contains('makeup')) {
      return Icons.face_retouching_natural_rounded;
    }
    if (n.contains('massage') ||
        n.contains('vai gay') ||
        n.contains('tri lieu')) {
      return Icons.self_improvement_rounded;
    }
    if (n.contains('mi') || n.contains('may')) {
      return Icons.visibility_outlined;
    }
    return Icons.spa_outlined;
  }
}

const _genericServiceTokens = {
  'dich',
  'vu',
  'co',
  'ban',
  'chuyen',
  'sau',
  'cao',
  'cap',
  'nam',
  'nu',
  'cho',
  'va',
  'tai',
  'nha',
  'lam',
  'dep',
  'thiet',
  'ke',
  'combo',
  'tu',
  'nhien',
  'thoi',
  'trang',
};

List<String> _serviceKeywords(String normalizedName) {
  return normalizedName
      .split(' ')
      .where(
        (token) => token.length >= 2 && !_genericServiceTokens.contains(token),
      )
      .toSet()
      .toList(growable: false);
}

List<String> _serviceDomainHints(String normalizedName) {
  if (normalizedName.contains('trang diem') ||
      normalizedName.contains('makeup')) {
    return const ['trang diem', 'makeup', 'son', 'tone', 'phan', 'glass skin'];
  }
  if (normalizedName.contains('nail') ||
      normalizedName.contains('mong') ||
      normalizedName.contains('gel')) {
    return const ['nail', 'mong', 'gel', 'dinh da', 'nude'];
  }
  if (normalizedName.contains('goi dau') || normalizedName.contains('goi')) {
    return const ['goi dau', 'duong sinh', 'thao duoc', 'da dau'];
  }
  if (normalizedName.contains('toc') ||
      normalizedName.contains('uon') ||
      normalizedName.contains('nhuom') ||
      (normalizedName.contains('cat') && !normalizedName.contains('cat da'))) {
    return const ['toc', 'layer', 'xoan', 'uon', 'nhuom', 'side part', 'cat'];
  }
  if (normalizedName.contains('massage') ||
      normalizedName.contains('vai gay')) {
    return const ['massage', 'vai gay', 'thu gian', 'bam huyet'];
  }
  if (normalizedName.contains('cham soc da') ||
      normalizedName.contains('da mat')) {
    return const ['da mat', 'cham soc da', 'mun', 'skincare', 'facial'];
  }
  if (normalizedName.contains('mi') || normalizedName.contains('may')) {
    return const ['noi mi', 'uon mi', 'chan may', 'long may'];
  }
  return const [];
}

String _normalizeVietnamese(String input) {
  const map = <String, String>{
    'à': 'a',
    'á': 'a',
    'ạ': 'a',
    'ả': 'a',
    'ã': 'a',
    'â': 'a',
    'ầ': 'a',
    'ấ': 'a',
    'ậ': 'a',
    'ẩ': 'a',
    'ẫ': 'a',
    'ă': 'a',
    'ằ': 'a',
    'ắ': 'a',
    'ặ': 'a',
    'ẳ': 'a',
    'ẵ': 'a',
    'è': 'e',
    'é': 'e',
    'ẹ': 'e',
    'ẻ': 'e',
    'ẽ': 'e',
    'ê': 'e',
    'ề': 'e',
    'ế': 'e',
    'ệ': 'e',
    'ể': 'e',
    'ễ': 'e',
    'ì': 'i',
    'í': 'i',
    'ị': 'i',
    'ỉ': 'i',
    'ĩ': 'i',
    'ò': 'o',
    'ó': 'o',
    'ọ': 'o',
    'ỏ': 'o',
    'õ': 'o',
    'ô': 'o',
    'ồ': 'o',
    'ố': 'o',
    'ộ': 'o',
    'ổ': 'o',
    'ỗ': 'o',
    'ơ': 'o',
    'ờ': 'o',
    'ớ': 'o',
    'ợ': 'o',
    'ở': 'o',
    'ỡ': 'o',
    'ù': 'u',
    'ú': 'u',
    'ụ': 'u',
    'ủ': 'u',
    'ũ': 'u',
    'ư': 'u',
    'ừ': 'u',
    'ứ': 'u',
    'ự': 'u',
    'ử': 'u',
    'ữ': 'u',
    'ỳ': 'y',
    'ý': 'y',
    'ỵ': 'y',
    'ỷ': 'y',
    'ỹ': 'y',
    'đ': 'd',
  };
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final mapped = map[ch] ?? ch;
    final code = mapped.codeUnitAt(0);
    final isAlnum = (code >= 97 && code <= 122) || (code >= 48 && code <= 57);
    buffer.write(isAlnum ? mapped : ' ');
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
