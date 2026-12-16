class BankTransferInfo {
  final String bankCode;
  final String bankName;
  final String bankLogoUrl;
  final String accountNumber;
  final String accountName;
  final String transferContent;
  final String qrCodeUrl;

  const BankTransferInfo({
    required this.bankCode,
    required this.bankName,
    this.bankLogoUrl = '',
    required this.accountNumber,
    required this.accountName,
    required this.transferContent,
    required this.qrCodeUrl,
  });

  bool get hasQr => qrCodeUrl.trim().isNotEmpty;

  factory BankTransferInfo.fromJson(Map<String, dynamic> json) {
    return BankTransferInfo(
      bankCode: json['bankCode'] as String? ?? '',
      bankName: json['bankName'] as String? ?? '',
      bankLogoUrl: json['bankLogoUrl'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      accountName: json['accountName'] as String? ?? '',
      transferContent: json['transferContent'] as String? ?? '',
      qrCodeUrl: json['qrCodeUrl'] as String? ?? '',
    );
  }
}

class TopUpResponseEntity {
  final String id;
  final double amount;
  final String status;
  final String provider;
  final String orderId;
  final String? payUrl;
  final BankTransferInfo? bankTransfer;
  final String? sepayTransId;
  final DateTime? expiresAt;
  final DateTime? paidAt;
  final DateTime? createdAt;
  final String? resultMessage;
  final int? resultCode;

  const TopUpResponseEntity({
    required this.id,
    required this.amount,
    required this.status,
    required this.provider,
    required this.orderId,
    this.payUrl,
    this.bankTransfer,
    this.sepayTransId,
    this.expiresAt,
    this.paidAt,
    this.createdAt,
    this.resultMessage,
    this.resultCode,
  });

  bool get isPending => status == 'PENDING_PAYMENT';
  bool get isSucceeded => status == 'SUCCEEDED';
  bool get isFailed => status == 'FAILED';
  bool get needsReview => isFailed && resultCode == -2;
  bool get isExpired => status == 'EXPIRED';
  bool get isCancelled =>
      (isFailed || isExpired) &&
      (resultMessage?.toLowerCase().contains('hủy') == true ||
          resultMessage?.toLowerCase().contains('cancel') == true);

  factory TopUpResponseEntity.fromJson(Map<String, dynamic> json) {
    final rawBank = json['bankTransfer'];
    return TopUpResponseEntity(
      id: json['id'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String? ?? 'PENDING_PAYMENT',
      provider: json['provider'] as String? ?? '',
      orderId: json['orderId'] as String? ?? '',
      payUrl: json['payUrl'] as String?,
      bankTransfer: rawBank is Map<String, dynamic>
          ? BankTransferInfo.fromJson(rawBank)
          : null,
      sepayTransId: json['sepayTransId'] as String?,
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'] as String)
          : null,
      paidAt: json['paidAt'] != null
          ? DateTime.tryParse(json['paidAt'] as String)
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      resultMessage: json['resultMessage'] as String?,
      resultCode: (json['resultCode'] as num?)?.toInt(),
    );
  }
}
