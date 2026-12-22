import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';

import 'booking_draft_entity.dart';

/// Typed navigation data for catalog bookings with one or more services in the same category.
class BookingConfigEntry {
  final List<ServiceItemEntity> services;

  const BookingConfigEntry({required this.services});

  ServiceItemEntity get primaryService => services.first;

  List<ServiceItemEntity> get additionalServices =>
      services.length > 1 ? services.sublist(1) : const [];
}

/// Typed navigation data for bookings started from a public provider profile.
class ProviderBookingEntry {
  final ServiceItemEntity service;
  final List<ServiceItemEntity> additionalServices;
  final String providerId;
  final String providerServiceId;
  final List<String> providerServiceIds;
  final String providerDisplayName;
  final String? providerAvatarUrl;
  final int priceAmount;
  final bool isOnline;
  final List<ServiceItemEntity> availableServices;
  final Map<String, String> offeringIdsByService;
  final Map<String, int> offeringPricesByService;
  final Map<String, int> offeringDurationsByService;
  final String? assignedMemberId;
  final String? assignedMemberName;
  final String? initialCustomerAddressId;
  final String? initialBookingType;
  final DateTime? initialScheduledAt;
  final AiBookingSource? aiBookingSource;

  const ProviderBookingEntry({
    required this.service,
    this.additionalServices = const [],
    required this.providerId,
    required this.providerServiceId,
    this.providerServiceIds = const [],
    required this.providerDisplayName,
    this.providerAvatarUrl,
    required this.priceAmount,
    this.isOnline = false,
    this.availableServices = const [],
    this.offeringIdsByService = const {},
    this.offeringPricesByService = const {},
    this.offeringDurationsByService = const {},
    this.assignedMemberId,
    this.assignedMemberName,
    this.initialCustomerAddressId,
    this.initialBookingType,
    this.initialScheduledAt,
    this.aiBookingSource,
  });

  List<String> get resolvedProviderServiceIds =>
      providerServiceIds.isNotEmpty ? providerServiceIds : [providerServiceId];
}
