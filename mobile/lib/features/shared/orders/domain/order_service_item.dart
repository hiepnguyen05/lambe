import 'package:equatable/equatable.dart';

class OrderServiceItem extends Equatable {
  final String serviceName;
  final int priceAmount;
  final int durationMinutes;
  const OrderServiceItem(
    this.serviceName,
    this.priceAmount,
    this.durationMinutes,
  );
  factory OrderServiceItem.fromJson(Map<String, dynamic> json) =>
      OrderServiceItem(
        json['serviceName']?.toString() ?? '',
        (json['priceAmount'] as num?)?.toInt() ?? 0,
        (json['durationMinutes'] as num?)?.toInt() ?? 0,
      );
  @override
  List<Object?> get props => [serviceName, priceAmount, durationMinutes];
}

List<OrderServiceItem> parseOrderServiceItems(Object? raw) =>
    (raw is List ? raw : const [])
        .whereType<Map<String, dynamic>>()
        .map(OrderServiceItem.fromJson)
        .toList(growable: false);

/// Trả về danh sách dịch vụ chuẩn hóa để luôn hiển thị dạng danh sách,
/// tránh hiển thị chuỗi nối `Dịch vụ A + Dịch vụ B`.
List<OrderServiceItem> resolveOrderServiceItems({
  List<OrderServiceItem> items = const [],
  required String fallbackServiceName,
  int fallbackDurationMinutes = 0,
  int fallbackPriceAmount = 0,
}) {
  final valid = items
      .where((item) => item.serviceName.trim().isNotEmpty)
      .toList(growable: false);
  if (valid.isNotEmpty) return valid;

  final trimmed = fallbackServiceName.trim();
  if (trimmed.isEmpty) return const [];

  if (trimmed.contains(' + ')) {
    final parts = trimmed
        .split(' + ')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length > 1) {
      return parts
          .map((name) => OrderServiceItem(name, 0, 0))
          .toList(growable: false);
    }
  }

  return [
    OrderServiceItem(trimmed, fallbackPriceAmount, fallbackDurationMinutes),
  ];
}
