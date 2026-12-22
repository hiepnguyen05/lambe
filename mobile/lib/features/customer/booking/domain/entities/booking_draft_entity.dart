import 'package:equatable/equatable.dart';

import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';

import './inline_order_address.dart';

enum BookingType {
  asap,
  scheduled;

  String toApiValue() => this == BookingType.asap ? 'ASAP' : 'SCHEDULED';

  static BookingType fromApiValue(String? value) {
    if (value == 'SCHEDULED') return BookingType.scheduled;
    return BookingType.asap;
  }
}

typedef AiBookingSource = ({String conversationId, String clientMessageId});

class BookingDraftEntity extends Equatable {
  final ServiceItemEntity service;
  final List<ServiceItemEntity> additionalServices;
  final List<String> providerServiceIds;

  List<ServiceItemEntity> get selectedServices => [
    service,
    ...additionalServices,
  ];
  String get serviceNames => selectedServices.map((s) => s.name).join(" + ");
  int get estimatedDuration =>
      selectedServices.fold(0, (sum, s) => sum + s.defaultDurationMinutes);
  int get estimatedPrice =>
      selectedServices.fold(0, (sum, s) => sum + s.minPriceAmount);
  final String? providerId;
  final bool? directProviderOnline;
  final String? providerServiceId;
  final String? providerDisplayName;
  final String? providerAvatarUrl;
  final int? providerPriceAmount;
  final double? providerDistanceKm;
  final String? assignedMemberId;
  final String? assignedMemberName;
  final List<String> rejectedProviderIds;
  final String? rematchSourceOrderId;
  final AiBookingSource? aiBookingSource;

  // Address
  final String addressSource; // 'SAVED' | 'INLINE'
  final String? customerAddressId;
  final AddressEntity? selectedAddress;
  final InlineOrderAddress? inlineAddress;

  // Contact
  final String contactName;
  final String contactPhone;

  // Timing
  final BookingType bookingType;
  final DateTime? scheduledAt;

  // Notes
  final String customerNote;

  const BookingDraftEntity({
    required this.service,
    this.additionalServices = const [],
    this.providerServiceIds = const [],
    this.providerId,
    this.directProviderOnline,
    this.providerServiceId,
    this.providerDisplayName,
    this.providerAvatarUrl,
    this.providerPriceAmount,
    this.providerDistanceKm,
    this.assignedMemberId,
    this.assignedMemberName,
    this.rejectedProviderIds = const [],
    this.rematchSourceOrderId,
    this.aiBookingSource,
    this.addressSource = 'SAVED',
    this.customerAddressId,
    this.selectedAddress,
    this.inlineAddress,
    this.contactName = '',
    this.contactPhone = '',
    this.bookingType = BookingType.asap,
    this.scheduledAt,
    this.customerNote = '',
  });

  bool get hasValidAddress {
    if (addressSource == 'SAVED') {
      return customerAddressId != null && customerAddressId!.isNotEmpty;
    }
    return inlineAddress != null &&
        inlineAddress!.addressLine.trim().length >= 5 &&
        inlineAddress!.latitude != 0.0 &&
        inlineAddress!.longitude != 0.0;
  }

  bool get hasValidContact {
    final name = contactName.trim();
    final phone = contactPhone.trim();
    final phoneRegex = RegExp(r'^(0|\+84)(3|5|7|8|9)[0-9]{8}$');
    return name.length >= 2 && name.length <= 100 && phoneRegex.hasMatch(phone);
  }

  bool get hasValidTime {
    if (bookingType == BookingType.asap) return directProviderOnline != false;
    if (scheduledAt == null) return false;
    final now = DateTime.now();
    final minLeadTime = now.add(const Duration(minutes: 60));
    final maxLeadTime = now.add(const Duration(days: 30));
    return scheduledAt!.isAfter(minLeadTime) &&
        scheduledAt!.isBefore(maxLeadTime);
  }

  bool get isConfigValid => hasValidAddress && hasValidContact && hasValidTime;

  BookingDraftEntity copyWith({
    ServiceItemEntity? service,
    List<ServiceItemEntity>? additionalServices,
    List<String>? providerServiceIds,
    String? providerId,
    bool? directProviderOnline,
    String? providerServiceId,
    String? providerDisplayName,
    String? providerAvatarUrl,
    int? providerPriceAmount,
    double? providerDistanceKm,
    String? assignedMemberId,
    String? assignedMemberName,
    bool clearAssignedMember = false,
    List<String>? rejectedProviderIds,
    String? rematchSourceOrderId,
    String? addressSource,
    String? customerAddressId,
    AddressEntity? selectedAddress,
    InlineOrderAddress? inlineAddress,
    String? contactName,
    String? contactPhone,
    BookingType? bookingType,
    DateTime? scheduledAt,
    String? customerNote,
    bool clearProvider = false,
    bool clearInlineAddress = false,
  }) {
    return BookingDraftEntity(
      service: service ?? this.service,
      additionalServices: additionalServices ?? this.additionalServices,
      providerServiceIds: clearProvider
          ? const []
          : (providerServiceIds ?? this.providerServiceIds),
      providerId: clearProvider ? null : (providerId ?? this.providerId),
      directProviderOnline: clearProvider
          ? null
          : (directProviderOnline ?? this.directProviderOnline),
      providerServiceId: clearProvider
          ? null
          : (providerServiceId ?? this.providerServiceId),
      providerDisplayName: clearProvider
          ? null
          : (providerDisplayName ?? this.providerDisplayName),
      providerAvatarUrl: clearProvider
          ? null
          : (providerAvatarUrl ?? this.providerAvatarUrl),
      providerPriceAmount: clearProvider
          ? null
          : (providerPriceAmount ?? this.providerPriceAmount),
      providerDistanceKm: clearProvider
          ? null
          : (providerDistanceKm ?? this.providerDistanceKm),
      assignedMemberId: (clearProvider || clearAssignedMember)
          ? null
          : (assignedMemberId ?? this.assignedMemberId),
      assignedMemberName: (clearProvider || clearAssignedMember)
          ? null
          : (assignedMemberName ?? this.assignedMemberName),
      rejectedProviderIds: rejectedProviderIds ?? this.rejectedProviderIds,
      rematchSourceOrderId: rematchSourceOrderId ?? this.rematchSourceOrderId,
      aiBookingSource: aiBookingSource,
      addressSource: addressSource ?? this.addressSource,
      customerAddressId: customerAddressId ?? this.customerAddressId,
      selectedAddress: selectedAddress ?? this.selectedAddress,
      inlineAddress: clearInlineAddress
          ? null
          : (inlineAddress ?? this.inlineAddress),
      contactName: contactName ?? this.contactName,
      contactPhone: contactPhone ?? this.contactPhone,
      bookingType: bookingType ?? this.bookingType,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      customerNote: customerNote ?? this.customerNote,
    );
  }

  @override
  List<Object?> get props => [
    service,
    additionalServices,
    providerServiceIds,
    providerId,
    directProviderOnline,
    providerServiceId,
    providerDisplayName,
    providerAvatarUrl,
    providerPriceAmount,
    providerDistanceKm,
    assignedMemberId,
    assignedMemberName,
    rejectedProviderIds,
    rematchSourceOrderId,
    aiBookingSource,
    addressSource,
    customerAddressId,
    selectedAddress,
    inlineAddress,
    contactName,
    contactPhone,
    bookingType,
    scheduledAt,
    customerNote,
  ];
}
