import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/network_exceptions.dart';

import '../../domain/entities/topup_response_entity.dart';
import '../../domain/entities/wallet_entity.dart';
import '../../domain/entities/wallet_transaction_entity.dart';
import '../../domain/entities/wallet_incident_entity.dart';
import '../../domain/repositories/provider_wallet_repository.dart';

class DioProviderWalletRepository implements ProviderWalletRepository {
  final Dio _dio;

  DioProviderWalletRepository(this._dio);

  @override
  Future<List<TopUpResponseEntity>> getTopUps({int limit = 50}) async {
    final response = await _dio.get(
      '${ApiEndpoints.providerWallet}/top-ups',
      queryParameters: {'limit': limit},
    );
    return ApiResponseParser.dataList(response)
        .map(
          (json) => TopUpResponseEntity.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<TopUpResponseEntity> requestReconcile(String id) async {
    final response = await _dio.post(
      '${ApiEndpoints.providerTopUpDetail(id)}/reconcile',
    );
    return TopUpResponseEntity.fromJson(ApiResponseParser.dataMap(response));
  }

  @override
  Future<WalletIncidentEntity> reportIncident(String id, {String? note}) async {
    final response = await _dio.post(
      '${ApiEndpoints.providerTopUpDetail(id)}/incidents',
      data: {if (note != null) 'note': note},
    );
    return WalletIncidentEntity.fromJson(ApiResponseParser.dataMap(response));
  }

  @override
  Future<List<WalletIncidentEntity>> getIncidents({int page = 1}) async {
    final response = await _dio.get(
      '${ApiEndpoints.providerWallet}/incidents',
      queryParameters: {'page': page, 'limit': 50},
    );
    return ApiResponseParser.dataList(response)
        .map(
          (json) => WalletIncidentEntity.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<WalletEntity> getWalletBalance({CancelToken? cancelToken}) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.providerWallet,
        cancelToken: cancelToken,
      );
      return WalletEntity.fromJson(ApiResponseParser.dataMap(response));
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể tải thông tin ví.',
      );
    }
  }

  @override
  Future<List<WalletTransactionEntity>> getTransactions({
    int limit = 50,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.providerWalletTransactions,
        queryParameters: {'limit': limit},
        cancelToken: cancelToken,
      );
      return ApiResponseParser.dataList(response)
          .map(
            (json) =>
                WalletTransactionEntity.fromJson(json as Map<String, dynamic>),
          )
          .toList();
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể tải lịch sử giao dịch ví.',
      );
    }
  }

  @override
  Future<TopUpResponseEntity> createSepayTopUp(
    double amount, {
    String? idempotencyKey,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.providerSepayTopup,
        data: {
          'amount': amount,
          if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
        },
      );
      return TopUpResponseEntity.fromJson(ApiResponseParser.dataMap(response));
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể tạo giao dịch nạp tiền.',
      );
    }
  }

  @override
  Future<TopUpResponseEntity> getTopUpDetail(String id) async {
    try {
      final response = await _dio.get(ApiEndpoints.providerTopUpDetail(id));
      return TopUpResponseEntity.fromJson(ApiResponseParser.dataMap(response));
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể kiểm tra trạng thái nạp tiền.',
      );
    }
  }

  @override
  Future<TopUpResponseEntity> cancelTopUp(String id) async {
    try {
      final response = await _dio.post(ApiEndpoints.providerTopUpCancel(id));
      return TopUpResponseEntity.fromJson(ApiResponseParser.dataMap(response));
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể hủy giao dịch nạp tiền.',
      );
    }
  }
}
