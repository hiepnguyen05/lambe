import '../entities/topup_response_entity.dart';
import '../entities/wallet_entity.dart';
import '../entities/wallet_transaction_entity.dart';
import '../entities/wallet_incident_entity.dart';

abstract class ProviderWalletRepository {
  Future<WalletEntity> getWalletBalance();

  Future<List<WalletTransactionEntity>> getTransactions({int limit = 50});

  /// Tạo yêu cầu nạp tiền qua chuyển khoản VietQR
  Future<TopUpResponseEntity> createSepayTopUp(
    double amount, {
    String? idempotencyKey,
  });

  /// Kiểm tra trạng thái yêu cầu nạp tiền
  Future<TopUpResponseEntity> getTopUpDetail(String id);

  /// Hủy yêu cầu nạp tiền đang chờ thanh toán
  Future<TopUpResponseEntity> cancelTopUp(String id);
  Future<List<TopUpResponseEntity>> getTopUps({int limit = 50});
  Future<TopUpResponseEntity> requestReconcile(String id);
  Future<WalletIncidentEntity> reportIncident(String id, {String? note});
  Future<List<WalletIncidentEntity>> getIncidents({int page = 1});
}
