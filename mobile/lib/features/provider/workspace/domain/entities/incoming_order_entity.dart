import 'package:mobile/core/utils/address_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';

class IncomingOrderEntity {
  final String id;
  final bool isAsap;
  final String serviceName;
  final List<OrderServiceItem> serviceItems;
  final String serviceDescription;
  final int earningsAmount;
  final int platformFundedAmount;
  final int durationMinutes;
  final int arrivalMinutes;
  final String timeWindow;
  final DateTime? scheduledStartAt;
  final DateTime? scheduledEndAt;
  final String customerName;
  final String? customerAvatarUrl;
  final bool isVip;
  final double? rating;
  final int bookingCount;
  final String address;
  final bool isApproximateAddress;
  final double? distanceKm;
  final String? customerNote;
  final int _initialSeconds;
  final DateTime? deadline;

  int get countdownSeconds {
    final remaining = deadline?.difference(DateTime.now()).inSeconds;
    return remaining == null
        ? _initialSeconds
        : (remaining < 0 ? 0 : remaining);
  }

  bool get isExpired => countdownSeconds <= 0;

  String? get scheduledDateLabel {
    final start = scheduledStartAt;
    if (start == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(start.year, start.month, start.day);
    final dayDiff = targetDay.difference(today).inDays;
    if (dayDiff == 0) {
      return 'Hôm nay, ${AppDateFormats.dmy.format(start)}';
    }
    if (dayDiff == 1) {
      return 'Ngày mai, ${AppDateFormats.dmy.format(start)}';
    }
    return AppDateFormats.weekdayDmyVi.format(start);
  }

  const IncomingOrderEntity({
    required this.id,
    this.isAsap = true,
    required this.serviceName,
    this.serviceItems = const [],
    required this.serviceDescription,
    required this.earningsAmount,
    this.platformFundedAmount = 0,
    this.durationMinutes = 60,
    this.arrivalMinutes = 20,
    required this.timeWindow,
    this.scheduledStartAt,
    this.scheduledEndAt,
    required this.customerName,
    this.customerAvatarUrl,
    this.isVip = false,
    this.rating,
    this.bookingCount = 1,
    required this.address,
    this.isApproximateAddress = false,
    required this.distanceKm,
    this.customerNote,
    int countdownSeconds = 30,
    this.deadline,
  }) : _initialSeconds = countdownSeconds;

  static DateTime? _parseLocalDate(Object? raw) {
    final text = raw?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return DateTime.tryParse(text)?.toLocal();
  }

  static String? _cleanAddressPart(Object? raw) {
    final text = raw?.toString().trim();
    if (text == null || text.isEmpty) return null;
    if (text.toLowerCase() == 'chưa xác định') return null;
    return text;
  }

  /// Parse dữ liệu thật từ Backend API (GET /api/me/provider/orders/incoming hoặc /api/me/provider/orders)
  factory IncomingOrderEntity.fromJson(Map<String, dynamic> json) {
    final isAsap =
        (json['bookingType']?.toString().toUpperCase() ?? 'ASAP') == 'ASAP';
    final serviceName = json['serviceName']?.toString() ?? 'Dịch vụ làm đẹp';
    final serviceItems = parseOrderServiceItems(json['items']);

    // Thu nhập thực nhận = Tiền khách trả + Trợ giá sàn - Hoa hồng nền tảng
    final totalAmount = (json['totalAmount'] as num?)?.toInt() ?? 0;
    final platformFundedAmount =
        (json['platformFundedAmount'] as num?)?.toInt() ?? 0;
    final commission = (json['commissionAmount'] as num?)?.toInt() ?? 0;
    final grossEarnings = totalAmount + platformFundedAmount;
    final earningsAmount = (grossEarnings - commission).clamp(0, grossEarnings);

    final durationMinutes = (json['durationMinutes'] as num?)?.toInt() ?? 60;

    // Thời gian phục vụ dự kiến (ưu tiên scheduledAt cho đơn đặt trước)
    final startAt =
        _parseLocalDate(json['scheduledAt']) ??
        _parseLocalDate(json['expectedStartAt']);
    final endAt =
        _parseLocalDate(json['expectedEndAt']) ??
        startAt?.add(Duration(minutes: durationMinutes));

    final timeWindow = (startAt != null && endAt != null)
        ? '${AppDateFormats.hm.format(startAt)} – ${AppDateFormats.hm.format(endAt)}'
        : (startAt != null
              ? (isAsap
                    ? AppDateFormats.hmDashDm.format(startAt)
                    : AppDateFormats.hm.format(startAt))
              : (isAsap ? 'Làm ngay khi đến' : 'Theo lịch hẹn'));

    int arrivalMinutes = 20;
    if (startAt != null) {
      final diff = startAt.difference(DateTime.now()).inMinutes;
      arrivalMinutes = diff > 0 ? diff : 15;
    }

    // Thông tin khách hàng thực tế từ đơn
    final customerMap = json['customer'] as Map<String, dynamic>?;
    final customerName =
        customerMap?['fullName']?.toString() ??
        json['contactName']?.toString() ??
        'Khách hàng';
    final customerAvatarUrl = customerMap?['avatarUrl']?.toString();

    // Địa chỉ phục vụ: hiển thị khu vực (Phường/Quận/Tỉnh) khi chưa mở địa chỉ chi tiết
    final exactLine = _cleanAddressPart(json['addressLine']);
    final streetLine = _cleanAddressPart(json['addressStreetLine']);
    final areaParts = [
      _cleanAddressPart(json['addressWardName']),
      _cleanAddressPart(json['addressDistrictName']),
      _cleanAddressPart(json['addressProvinceName']),
    ].whereType<String>();

    late final String address;
    late final bool isApproximateAddress;
    if (exactLine != null) {
      address = AddressUtils.deduplicate(exactLine);
      isApproximateAddress = false;
    } else if (streetLine != null) {
      address = AddressUtils.joinUnique([streetLine, ...areaParts]);
      isApproximateAddress = false;
    } else {
      final area = AddressUtils.joinUnique(areaParts);
      address = area.isNotEmpty ? area : 'Tại địa chỉ khách hàng';
      isApproximateAddress = true;
    }

    final distanceKm = (json['travelDistanceKm'] as num?)?.toDouble();

    // Thời gian đếm ngược thực tế dựa trên providerResponseDeadlineAt của Backend
    final deadline = DateTime.tryParse(
      json['providerResponseDeadlineAt']?.toString() ?? '',
    );

    final rawCount = (json['customerOrderCount'] as num?)?.toInt() ?? 1;
    final rawRating = (json['customerRating'] as num?)?.toDouble();

    return IncomingOrderEntity(
      id: json['id']?.toString() ?? '',
      isAsap: isAsap,
      serviceName: serviceName,
      serviceItems: serviceItems,
      serviceDescription:
          json['serviceDescription']?.toString() ??
          'Thời lượng $durationMinutes phút • Thực hiện tại địa chỉ khách hàng',
      earningsAmount: earningsAmount,
      platformFundedAmount: platformFundedAmount,
      durationMinutes: durationMinutes,
      arrivalMinutes: arrivalMinutes,
      timeWindow: timeWindow,
      scheduledStartAt: startAt,
      scheduledEndAt: endAt,
      customerName: customerName,
      customerAvatarUrl: customerAvatarUrl,
      isVip: json['isVip'] == true || rawCount >= 5,
      rating: rawRating,
      bookingCount: rawCount,
      address: address,
      isApproximateAddress: isApproximateAddress,
      distanceKm: distanceKm,
      customerNote: json['customerNote']?.toString(),
      deadline: deadline,
    );
  }
}
