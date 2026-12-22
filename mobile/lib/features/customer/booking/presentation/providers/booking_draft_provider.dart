import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';

import '../../domain/entities/booking_draft_entity.dart';
import '../../domain/entities/inline_order_address.dart';

class BookingDraftNotifier extends StateNotifier<BookingDraftEntity?> {
  BookingDraftNotifier() : super(null);

  void initialize({
    required ServiceItemEntity service,
    List<ServiceItemEntity> additionalServices = const [],
    AddressEntity? defaultAddress,
    String? defaultContactName,
    String? defaultContactPhone,
    bool forceReset = false,
    bool allowMixedCategories = false,
    AiBookingSource? aiBookingSource,
  }) {
    final seen = {service.id};
    final normalizedAdditional = additionalServices
        .where(
          (item) =>
              (allowMixedCategories ||
                  item.category.id == service.category.id) &&
              seen.add(item.id),
        )
        .take(9)
        .toList();
    final currentAdditionalIds =
        state?.additionalServices.map((s) => s.id).toList() ?? const <String>[];
    final nextAdditionalIds = normalizedAdditional.map((s) => s.id).toList();
    final additionalChanged =
        currentAdditionalIds.length != nextAdditionalIds.length ||
        !List<int>.generate(
          nextAdditionalIds.length,
          (i) => i,
        ).every((i) => currentAdditionalIds[i] == nextAdditionalIds[i]);

    // Nếu chuyển dịch vụ mới, đổi giỏ dịch vụ, hoặc chưa có state
    if (forceReset ||
        state == null ||
        state!.service.id != service.id ||
        additionalChanged ||
        state!.directProviderOnline != null ||
        state!.rematchSourceOrderId != null) {
      final initialAddress = aiBookingSource != null
          ? defaultAddress
          : state?.selectedAddress ?? defaultAddress;
      final contactName = (state?.contactName.isNotEmpty ?? false)
          ? state!.contactName
          : (initialAddress?.contactName?.isNotEmpty ?? false)
          ? initialAddress!.contactName!
          : (defaultContactName ?? '');
      final contactPhone = (state?.contactPhone.isNotEmpty ?? false)
          ? state!.contactPhone
          : (initialAddress?.contactPhone?.isNotEmpty ?? false)
          ? initialAddress!.contactPhone!
          : (defaultContactPhone ?? '');

      // Khung giờ mặc định cho SCHEDULED là 90 phút sau hiện tại (làm tròn lên 30 phút), hoặc sáng mai nếu đã tối muộn
      final now = DateTime.now();
      final defaultScheduled = _computeDefaultScheduledTime(now);

      state = BookingDraftEntity(
        service: service,
        additionalServices: normalizedAdditional,
        aiBookingSource: aiBookingSource,
        addressSource: 'SAVED',
        customerAddressId: initialAddress?.id,
        selectedAddress: initialAddress,
        contactName: contactName,
        contactPhone: contactPhone,
        bookingType: BookingType.asap,
        scheduledAt: defaultScheduled,
      );
    }
  }

  void initializeRematch({
    required String sourceOrderId,
    required ServiceItemEntity service,
    required Map<String, dynamic> orderDraft,
  }) {
    final address = Map<String, dynamic>.from(
      orderDraft['inlineAddress'] as Map,
    );
    state = BookingDraftEntity(
      service: service,
      rematchSourceOrderId: sourceOrderId,
      additionalServices:
          (orderDraft['additionalServices'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(ServiceItemEntity.fromJson)
              .toList(),
      addressSource: 'INLINE',
      inlineAddress: InlineOrderAddress.fromJson(address),
      contactName: orderDraft['contactName']?.toString() ?? '',
      contactPhone: orderDraft['contactPhone']?.toString() ?? '',
      customerNote: orderDraft['customerNote']?.toString() ?? '',
      bookingType: BookingType.fromApiValue(
        orderDraft['bookingType']?.toString(),
      ),
      scheduledAt: DateTime.tryParse(
        orderDraft['scheduledAt']?.toString() ?? '',
      )?.toLocal(),
    );
  }

  static DateTime _computeDefaultScheduledTime(DateTime now) {
    final minLeadTime = now.add(const Duration(minutes: 60));
    final todayEnd = DateTime(now.year, now.month, now.day, 22, 0);
    if (minLeadTime.isAfter(todayEnd)) {
      final tomorrow = now.add(const Duration(days: 1));
      return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7, 0);
    }
    final target = _nextHalfHour(now.add(const Duration(minutes: 90)));
    if (target.isAfter(todayEnd)) {
      final tomorrow = now.add(const Duration(days: 1));
      return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7, 0);
    }
    return target;
  }

  static DateTime _nextHalfHour(DateTime dt) {
    final minuteRemainder = dt.minute % 30;
    final minutesToAdd = minuteRemainder == 0 ? 0 : 30 - minuteRemainder;
    final rounded = dt.add(Duration(minutes: minutesToAdd));
    return DateTime(
      rounded.year,
      rounded.month,
      rounded.day,
      rounded.hour,
      rounded.minute,
    );
  }

  void selectSavedAddress(AddressEntity address) {
    if (state == null) return;
    state = state!.copyWith(
      addressSource: 'SAVED',
      customerAddressId: address.id,
      selectedAddress: address,
      clearInlineAddress: true,
      contactName: address.contactName?.isNotEmpty == true
          ? address.contactName!
          : state!.contactName,
      contactPhone: address.contactPhone?.isNotEmpty == true
          ? address.contactPhone!
          : state!.contactPhone,
    );
  }

  void setInlineAddress(InlineOrderAddress inlineAddress) {
    if (state == null) return;
    state = state!.copyWith(
      addressSource: 'INLINE',
      customerAddressId: null,
      selectedAddress: null,
      inlineAddress: inlineAddress,
    );
  }

  void setContactName(String name) {
    if (state == null) return;
    state = state!.copyWith(contactName: name);
  }

  void setContactPhone(String phone) {
    if (state == null) return;
    state = state!.copyWith(contactPhone: phone);
  }

  void setBookingType(BookingType type) {
    if (state == null) return;
    if (type == BookingType.asap && state!.directProviderOnline == false) {
      return;
    }
    if (type == BookingType.scheduled && state!.scheduledAt == null) {
      final now = DateTime.now();
      state = state!.copyWith(
        bookingType: type,
        scheduledAt: _computeDefaultScheduledTime(now),
      );
    } else {
      state = state!.copyWith(bookingType: type);
    }
  }

  void setScheduledAt(DateTime dateTime) {
    if (state == null) return;
    state = state!.copyWith(
      bookingType: BookingType.scheduled,
      scheduledAt: dateTime,
    );
  }

  void setCustomerNote(String note) {
    if (state == null) return;
    state = state!.copyWith(customerNote: note);
  }

  void setDirectProviderOnline(bool online, {bool initial = false}) {
    if (state == null) return;
    state = state!.copyWith(directProviderOnline: online);
    if (initial && !online) setBookingType(BookingType.scheduled);
  }

  void toggleAdditionalService(
    ServiceItemEntity service, {
    String? directOfferingId,
    Map<String, int> offeringPricesByService = const {},
  }) {
    final current = state;
    if (current == null || current.service.id == service.id) return;
    final direct =
        current.directProviderOnline != null &&
        current.providerId != null &&
        current.providerServiceId != null;
    if (direct
        ? directOfferingId == null
        : current.service.category.id != service.category.id) {
      return;
    }
    final items = [...current.additionalServices];
    final alreadySelected = items.any((item) => item.id == service.id);
    if (!alreadySelected && items.length >= 9) return;
    if (alreadySelected) {
      items.removeWhere((item) => item.id == service.id);
    } else {
      items.add(service);
    }
    if (current.directProviderOnline != null &&
        current.providerServiceId != null) {
      if (directOfferingId == null) return;
      final ids = <String>{
        current.providerServiceId!,
        ...current.providerServiceIds,
      };
      if (alreadySelected) {
        ids.remove(directOfferingId);
      } else {
        ids.add(directOfferingId);
      }
      final allServices = [current.service, ...items];
      final totalDirectPrice = allServices.fold<int>(
        0,
        (sum, item) =>
            sum + (offeringPricesByService[item.id] ?? item.minPriceAmount),
      );
      state = current.copyWith(
        additionalServices: items,
        providerServiceIds: ids.toList(),
        providerPriceAmount: totalDirectPrice,
      );
    } else {
      state = current.copyWith(additionalServices: items, clearProvider: true);
    }
  }

  /// Xóa bất kỳ dịch vụ nào khỏi giỏ (kể cả dịch vụ đầu tiên) miễn là còn ít nhất 1 dịch vụ.
  void removeSelectedService(
    String serviceId, {
    Map<String, String> offeringIdsByService = const {},
    Map<String, int> offeringPricesByService = const {},
  }) {
    final current = state;
    if (current == null || current.selectedServices.length <= 1) return;
    final remaining = current.selectedServices
        .where((s) => s.id != serviceId)
        .toList();
    if (remaining.isEmpty) return;

    final nextPrimary = remaining.first;
    final nextAdditional = remaining.sublist(1);

    if (current.directProviderOnline != null &&
        current.providerServiceId != null) {
      final nextOfferingIds = remaining
          .map((s) => offeringIdsByService[s.id])
          .whereType<String>()
          .toList();
      if (nextOfferingIds.length != remaining.length) return;
      final nextPrimaryOfferingId = nextOfferingIds.first;
      final totalDirectPrice = remaining.fold<int>(
        0,
        (sum, item) =>
            sum + (offeringPricesByService[item.id] ?? item.minPriceAmount),
      );
      state = current.copyWith(
        service: nextPrimary,
        additionalServices: nextAdditional,
        providerServiceId: nextPrimaryOfferingId,
        providerServiceIds: nextOfferingIds,
        providerPriceAmount: totalDirectPrice,
      );
    } else {
      state = current.copyWith(
        service: nextPrimary,
        additionalServices: nextAdditional,
        clearProvider: true,
      );
    }
  }

  void selectProvider({
    required String providerId,
    required String providerServiceId,
    List<String> providerServiceIds = const [],
    required String providerDisplayName,
    String? providerAvatarUrl,
    int? providerPriceAmount,
    double? providerDistanceKm,
    String? assignedMemberId,
    String? assignedMemberName,
  }) {
    if (state == null) return;
    state = state!.copyWith(
      providerId: providerId,
      providerServiceId: providerServiceId,
      providerServiceIds: providerServiceIds,
      providerDisplayName: providerDisplayName,
      providerAvatarUrl: providerAvatarUrl,
      providerPriceAmount: providerPriceAmount,
      providerDistanceKm: providerDistanceKm,
      assignedMemberId: assignedMemberId,
      assignedMemberName: assignedMemberName,
    );
  }

  void selectSpecialist({String? memberId, String? memberName}) {
    if (state == null) return;
    if (memberId == null) {
      state = state!.copyWith(clearAssignedMember: true);
    } else {
      state = state!.copyWith(
        assignedMemberId: memberId,
        assignedMemberName: memberName,
      );
    }
  }

  void clearProvider() {
    if (state == null) return;
    state = state!.copyWith(clearProvider: true);
  }

  void markProviderRejected() {
    final current = state;
    if (current == null) return;
    final rejected = current.providerId;
    state = current.copyWith(
      clearProvider: true,
      rejectedProviderIds: rejected == null
          ? current.rejectedProviderIds
          : [...current.rejectedProviderIds, rejected],
    );
  }

  void reset() {
    state = null;
  }
}

final bookingDraftProvider =
    StateNotifierProvider<BookingDraftNotifier, BookingDraftEntity?>((ref) {
      ref.watch(authNotifierProvider.select((s) => s.valueOrNull?.id));
      return BookingDraftNotifier();
    });
