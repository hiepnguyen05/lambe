import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/features/shared/chat/domain/entities/chat_peer_entity.dart';

import '../../../domain/entities/customer_order_entity.dart';

class CustomerOrderProviderCard extends StatelessWidget {
  final CustomerOrderEntity order;
  final void Function(String phone)? onCall;
  final bool showRating;

  const CustomerOrderProviderCard({
    super.key,
    required this.order,
    this.onCall,
    this.showRating = true,
  });

  @override
  Widget build(BuildContext context) {
    final prv = order.provider;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFF1F5F9),
            ),
            child: ClipOval(
              child: prv?.avatarUrl != null && prv!.avatarUrl!.startsWith('http')
                  ? CachedNetworkImage(
                      imageUrl: prv.avatarUrl!,
                      width: 44,
                      height: 44,
                      memCacheWidth: 132,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      errorWidget: (_, _, _) => const Icon(
                        Icons.person_rounded,
                        color: AppColors.textMuted,
                        size: 22,
                      ),
                    )
                  : const Icon(
                      Icons.person_rounded,
                      color: AppColors.textMuted,
                      size: 22,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  prv?.displayName ?? 'Chuyên viên Lambe',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                if (showRating && prv?.rating != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: AppColors.starAmber,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        prv!.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Flexible(
                        child: Text(
                          '• Đối tác phục vụ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  const Text(
                    'Chuyên viên phục vụ',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
              ],
            ),
          ),
          if (prv != null) ...[
            const SizedBox(width: 8),
            _CompactIconAction(
              icon: Icons.chat_bubble_outline_rounded,
              tooltip: 'Nhắn tin',
              onTap: () {
                context.push(
                  '/chat/room',
                  extra: {
                    'providerId': prv.id,
                    'peer': ChatPeerEntity(
                      id: prv.id,
                      displayName: prv.displayName,
                      avatarUrl: prv.avatarUrl,
                    ),
                  },
                );
              },
            ),
            if (prv.phone != null && prv.phone!.isNotEmpty && onCall != null) ...[
              const SizedBox(width: 8),
              _CompactIconAction(
                icon: Icons.phone_rounded,
                tooltip: 'Gọi điện',
                onTap: () => onCall!(prv.phone!),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CompactIconAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CompactIconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF0FDFA),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: const Color(0xFF0F766E), size: 18),
          ),
        ),
      ),
    );
  }
}
