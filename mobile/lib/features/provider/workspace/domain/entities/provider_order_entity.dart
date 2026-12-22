import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:latlong2/latlong.dart';

class ProviderOrderEvidenceItem {
  final String? id;
  final String type;
  final String filePath;

  const ProviderOrderEvidenceItem({
    this.id,
    required this.type,
    required this.filePath,
  });

  factory ProviderOrderEvidenceItem.fromMap(Map<dynamic, dynamic> raw) {
    return ProviderOrderEvidenceItem(
      id: raw['id']?.toString(),
      type: raw['type']?.toString() ?? '',
      filePath: raw['filePath']?.toString() ?? '',
    );
  }
}

class ProviderOrderAcceptedAddOn {
  final String serviceName;
  final int priceAmount;
  final int durationMinutes;

  const ProviderOrderAcceptedAddOn({
    required this.serviceName,
    required this.priceAmount,
    required this.durationMinutes,
  });

  factory ProviderOrderAcceptedAddOn.fromMap(Map<dynamic, dynamic> raw) {
    final name = raw['serviceName']?.toString().trim() ?? '';
    return ProviderOrderAcceptedAddOn(
      serviceName: name.isNotEmpty ? name : 'Dịch vụ phát sinh',
      priceAmount: (raw['priceAmount'] as num?)?.round() ?? 0,
      durationMinutes: (raw['durationMinutes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Typed view over the provider order payload returned by `/me/provider/orders/:id`.
class ProviderOrderEntity {
  static const int maxArrivalDistanceMeters = 300;
  static const double maxArrivalGpsAccuracyMeters = 100;

  final Map<String, dynamic> raw;
  List<OrderServiceItem> get serviceItems =>
      parseOrderServiceItems(raw['items']);
  final String id;
  final String status;
  final String bookingType;
  final String serviceName;
  final int? durationMinutes;
  final String customerName;
  final String? contactPhone;
  final String customerNote;
  final String addressNote;
  final String addressStreetLine;
  final String addressLine;
  final LatLng? customerLatLng;
  final DateTime? startedAt;
  final DateTime? workPausedAt;
  final int totalPausedSeconds;
  final DateTime? scheduledAt;
  final DateTime? departureAvailableAt;
  final DateTime? updatedAt;
  final bool hasPaymentDisputeOpened;
  final Map<String, dynamic>? cancellationRequest;
  final List<dynamic> contactAttempts;
  final bool hasSafetyHoldHistory;
  final List<ProviderOrderEvidenceItem> evidence;
  final List<ProviderOrderAcceptedAddOn> acceptedAddOns;
  final int totalAmount;
  final int servicePriceAmount;
  final int travelFeeAmount;
  final int discountAmount;
  final int platformFundedAmount;
  final int commissionAmount;
  final int commissionRateBps;

  const ProviderOrderEntity({
    required this.raw,
    required this.id,
    required this.status,
    required this.bookingType,
    required this.serviceName,
    required this.durationMinutes,
    required this.customerName,
    required this.contactPhone,
    required this.customerNote,
    required this.addressNote,
    required this.addressStreetLine,
    required this.addressLine,
    required this.customerLatLng,
    required this.startedAt,
    required this.workPausedAt,
    required this.totalPausedSeconds,
    required this.scheduledAt,
    required this.departureAvailableAt,
    required this.updatedAt,
    required this.hasPaymentDisputeOpened,
    required this.cancellationRequest,
    required this.contactAttempts,
    required this.hasSafetyHoldHistory,
    required this.evidence,
    required this.acceptedAddOns,
    required this.totalAmount,
    required this.servicePriceAmount,
    required this.travelFeeAmount,
    required this.discountAmount,
    required this.platformFundedAmount,
    required this.commissionAmount,
    required this.commissionRateBps,
  });

  factory ProviderOrderEntity.fromJson(Map<String, dynamic> raw) {
    final customerRaw = raw['customer'];
    final customerMap = customerRaw is Map ? customerRaw : const {};
    final contactName = raw['contactName']?.toString().trim();
    final customerFullName = customerMap['fullName']?.toString().trim();
    final customerName = (contactName != null && contactName.isNotEmpty)
        ? contactName
        : (customerFullName != null && customerFullName.isNotEmpty)
        ? customerFullName
        : 'Khách hàng';

    final lat = (raw['addressLatitude'] as num?)?.toDouble();
    final lng = (raw['addressLongitude'] as num?)?.toDouble();
    final LatLng? customerLatLng =
        (lat != null &&
            lng != null &&
            lat >= -90 &&
            lat <= 90 &&
            lng >= -180 &&
            lng <= 180 &&
            (lat != 0 || lng != 0))
        ? LatLng(lat, lng)
        : null;

    final evidenceList = (raw['evidence'] as List? ?? const [])
        .whereType<Map>()
        .map(ProviderOrderEvidenceItem.fromMap)
        .toList(growable: false);

    final acceptedAddOns = (raw['addOns'] as List? ?? const [])
        .whereType<Map>()
        .where((row) => row['status'] == 'ACCEPTED')
        .map(ProviderOrderAcceptedAddOn.fromMap)
        .toList(growable: false);

    final cancellationRaw = raw['cancellationRequest'];
    final cancellationRequest = cancellationRaw is Map
        ? Map<String, dynamic>.from(cancellationRaw)
        : null;

    final hasSafetyHoldHistory = (raw['statusHistory'] as List? ?? const [])
        .whereType<Map>()
        .any((entry) => entry['toStatus'] == 'SAFETY_HOLD');

    final totalAmount = (raw['totalAmount'] as num?)?.round() ?? 0;
    final servicePriceAmount =
        (raw['servicePriceAmount'] as num?)?.round() ?? totalAmount;

    return ProviderOrderEntity(
      raw: raw,
      id: raw['id']?.toString() ?? '',
      status: raw['status']?.toString() ?? '',
      bookingType: raw['bookingType']?.toString() ?? 'ASAP',
      serviceName: raw['serviceName']?.toString() ?? 'Dịch vụ',
      durationMinutes: (raw['durationMinutes'] as num?)?.toInt(),
      customerName: customerName,
      contactPhone: raw['contactPhone']?.toString(),
      customerNote: raw['customerNote']?.toString().trim() ?? '',
      addressNote: raw['addressNote']?.toString().trim() ?? '',
      addressStreetLine: raw['addressStreetLine']?.toString() ?? '',
      addressLine: raw['addressLine']?.toString() ?? '',
      customerLatLng: customerLatLng,
      startedAt: _parseLocal(raw['startedAt']),
      workPausedAt: _parseLocal(raw['workPausedAt']),
      totalPausedSeconds: (raw['totalPausedSeconds'] as num?)?.toInt() ?? 0,
      scheduledAt: _parseRaw(raw['scheduledAt']),
      departureAvailableAt: _parseRaw(raw['departureAvailableAt']),
      updatedAt: _parseRaw(raw['updatedAt']),
      hasPaymentDisputeOpened: raw['paymentDisputeOpenedAt'] != null,
      cancellationRequest: cancellationRequest,
      contactAttempts: (raw['contactAttempts'] as List<dynamic>?) ?? const [],
      hasSafetyHoldHistory: hasSafetyHoldHistory,
      evidence: evidenceList,
      acceptedAddOns: acceptedAddOns,
      totalAmount: totalAmount,
      servicePriceAmount: servicePriceAmount,
      travelFeeAmount: (raw['travelFeeAmount'] as num?)?.round() ?? 0,
      discountAmount: (raw['discountAmount'] as num?)?.round() ?? 0,
      platformFundedAmount: (raw['platformFundedAmount'] as num?)?.round() ?? 0,
      commissionAmount: (raw['commissionAmount'] as num?)?.round() ?? 0,
      commissionRateBps: (raw['commissionRateBps'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime? _parseRaw(Object? value) {
    final text = value?.toString();
    if (text == null || text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  static DateTime? _parseLocal(Object? value) => _parseRaw(value)?.toLocal();

  bool get isScheduled => bookingType == 'SCHEDULED';
  bool get isInProgress => status == 'IN_PROGRESS';
  bool get isWorkPaused => workPausedAt != null;
  String? get cancellationStatus => cancellationRequest?['status']?.toString();

  int get netEarnings => totalAmount + platformFundedAmount - commissionAmount;

  String get commissionPercentLabel {
    final percent = commissionRateBps / 100;
    if (commissionRateBps % 100 == 0) {
      return '${percent.toInt()}%';
    }
    final formatted = percent
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '$formatted%';
  }

  List<ProviderOrderEvidenceItem> get beforeWorkEvidence =>
      evidence.where((e) => e.type == 'BEFORE_WORK').toList(growable: false);

  List<ProviderOrderEvidenceItem> get afterWorkEvidence =>
      evidence.where((e) => e.type == 'AFTER_WORK').toList(growable: false);

  List<String> get beforeWorkUrls => beforeWorkEvidence
      .map((e) => e.filePath)
      .where((url) => url.isNotEmpty)
      .toList(growable: false);

  List<String> get afterWorkUrls => afterWorkEvidence
      .map((e) => e.filePath)
      .where((url) => url.isNotEmpty)
      .toList(growable: false);

  bool get hasBeforeWorkEvidence => beforeWorkEvidence.isNotEmpty;
  bool get hasAfterWorkEvidence => afterWorkEvidence.isNotEmpty;
  int get beforeWorkCount => beforeWorkEvidence.length;
  int get afterWorkCount => afterWorkEvidence.length;

  String get destinationLabel {
    final source = addressStreetLine.isNotEmpty
        ? addressStreetLine
        : addressLine;
    final match = RegExp(
      r'(Căn|Phòng|Tầng)\s*[\w\.\-]+',
      caseSensitive: false,
    ).firstMatch(source);
    return match?.group(0) ?? 'Điểm hẹn';
  }

  int? distanceMetersFrom(LatLng? providerPos) {
    final target = customerLatLng;
    if (providerPos == null || target == null) return null;
    return const Distance().as(LengthUnit.Meter, providerPos, target).round();
  }

  static bool isWithinArrivalRange(int? distanceMeters) =>
      distanceMeters != null && distanceMeters <= maxArrivalDistanceMeters;

  static String mapCancellationReason(String? code) {
    switch (code) {
      case 'TRANSPORT_ISSUE':
        return 'Sự cố di chuyển';
      case 'CUSTOMER_UNREACHABLE':
        return 'Không liên hệ được khách';
      case 'LOCATION_INACCESSIBLE':
        return 'Không thể tiếp cận địa điểm';
      case 'UNSAFE_CONDITIONS':
        return 'Điều kiện không an toàn';
      case 'OTHER':
      default:
        return 'Lý do khác';
    }
  }
}
