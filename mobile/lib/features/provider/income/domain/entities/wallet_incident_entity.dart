class WalletIncidentEntity {
  const WalletIncidentEntity({
    required this.id,
    required this.status,
    required this.invoiceNumber,
    this.resolutionCode,
  });
  final String id;
  final String status;
  final String invoiceNumber;
  final String? resolutionCode;

  factory WalletIncidentEntity.fromJson(Map<String, dynamic> json) =>
      WalletIncidentEntity(
        id: json['id'] as String,
        status: json['status'] as String,
        invoiceNumber: json['invoiceNumber'] as String? ?? '',
        resolutionCode: json['resolutionCode'] as String?,
      );

  String get label => switch (status) {
    'OPEN' => 'Đã tiếp nhận',
    'IN_REVIEW' => 'Đang xử lý',
    'RESOLVED' => resolutionCode == 'CREDITED' ? 'Đã cộng tiền' : 'Đã xử lý',
    'REJECTED' => 'Chưa xác minh được',
    _ => status,
  };
}
