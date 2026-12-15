import 'package:flutter/material.dart';

import 'package:mobile/core/widgets/common/app_specialist_card.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_provider_candidate_entity.dart';
import 'package:mobile/features/customer/catalog/domain/entities/nearby_technician_entity.dart';
import 'package:mobile/features/customer/home/domain/entities/specialist_item.dart';

/// Feature-layer adapters that map customer domain entities onto the pure
/// `core/widgets/common/app_specialist_card.dart` widget.
abstract class CustomerSpecialistCards {
  static AppSpecialistCard fromSpecialistItem({
    Key? key,
    required SpecialistItem specialist,
    String actionText = 'Đặt lịch',
    VoidCallback? onBookTap,
    VoidCallback? onCardTap,
    EdgeInsetsGeometry? margin,
  }) => AppSpecialistCard(
    key: key,
    id: specialist.id,
    name: specialist.name,
    specialty: specialist.specialty,
    avatarUrl: specialist.avatarUrl,
    rating: specialist.rating,
    distance: specialist.distance,
    startingPrice: specialist.startingPrice,
    isOnline: specialist.isOnline,
    actionText: actionText,
    onBookTap: onBookTap,
    onCardTap: onCardTap,
    margin: margin,
  );

  static AppSpecialistCard fromNearbyTechnician({
    Key? key,
    required NearbyTechnicianEntity technician,
    String actionText = 'Chọn thợ',
    VoidCallback? onBookTap,
    VoidCallback? onCardTap,
    EdgeInsetsGeometry? margin,
  }) => AppSpecialistCard(
    key: key,
    id: technician.id,
    name: technician.displayName,
    specialty: AppSpecialistCard.formatSpecialty(
      technician.badge,
      technician.experienceYears,
      'năm kn',
    ),
    avatarUrl: technician.avatarUrl ?? '',
    rating: technician.rating,
    distance: technician.distanceKm > 0
        ? '${technician.distanceKm.toStringAsFixed(1)} km'
        : '',
    startingPrice: technician.priceAmount ?? 0,
    isOnline: technician.isOnline,
    actionText: actionText,
    onBookTap: onBookTap,
    onCardTap: onCardTap,
    margin: margin,
  );

  static AppSpecialistCard fromBookingCandidate({
    Key? key,
    required BookingProviderCandidateEntity candidate,
    bool isSelected = false,
    VoidCallback? onSelect,
    VoidCallback? onCardTap,
    VoidCallback? onChat,
    void Function(DateTime slot)? onSelectSlot,
    EdgeInsetsGeometry? margin,
  }) {
    final distance =
        candidate.estimatedTravelDistanceKm ?? candidate.distanceKm;
    final disabledText = switch (candidate.reason) {
      'OUTSIDE_WORKING_HOURS' => 'Ngoài giờ làm',
      'PROVIDER_TIME_CONFLICT' => 'Trùng lịch',
      _ => 'Bận lịch',
    };

    return AppSpecialistCard(
      key: key,
      id: candidate.id,
      name: candidate.displayName,
      specialty: AppSpecialistCard.formatSpecialty(
        candidate.badge,
        candidate.experienceYears,
        'năm KN',
      ),
      avatarUrl: candidate.avatarUrl ?? '',
      rating: candidate.rating,
      distance: '~${distance.toStringAsFixed(1)} km',
      startingPrice: candidate.priceAmount,
      priceSuffix: candidate.durationMinutes > 0
          ? '/ ${candidate.durationMinutes}p'
          : null,
      isOnline: candidate.available,
      isSelected: isSelected,
      actionText: isSelected ? 'Đã chọn' : 'Chọn thợ',
      isActionSelected: isSelected,
      isActionDisabled: !candidate.available,
      disabledActionText: disabledText,
      onBookTap: candidate.available ? onSelect : null,
      onCardTap: onCardTap ?? (candidate.available ? onSelect : null),
      onChatTap: onChat,
      bottomContent:
          !candidate.available &&
              candidate.suggestedSlots.isNotEmpty &&
              onSelectSlot != null
          ? SpecialistSuggestedSlots(
              slots: candidate.suggestedSlots,
              onSelect: onSelectSlot,
            )
          : null,
      margin: margin ?? EdgeInsets.zero,
    );
  }
}
