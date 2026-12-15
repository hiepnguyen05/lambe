import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/network_exceptions.dart';

import '../../domain/entities/customer_order_entity.dart';

import '../../domain/repositories/customer_orders_repository.dart';

class DioCustomerOrdersRepository implements CustomerOrdersRepository {
  final Dio _dio;

  DioCustomerOrdersRepository(this._dio);

  @override
  Future<List<CustomerOrderEntity>> getMyOrders({
    String? status,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.meOrders,
        queryParameters: status != null ? {'status': status} : null,
        cancelToken: cancelToken,
      );

      final list = ApiResponseParser.dataList(response);
      return list
          .whereType<Map<String, dynamic>>()
          .map((json) => CustomerOrderEntity.fromJson(json))
          .toList();
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể tải danh sách đơn hàng.',
      );
    }
  }

  @override
  Future<CustomerOrderEntity> getMyOrderById(
    String orderId, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.meOrder(orderId),
        cancelToken: cancelToken,
      );
      final data = ApiResponseParser.dataMap(response);
      return CustomerOrderEntity.fromJson(data);
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể xem thông tin đơn hàng.',
      );
    }
  }

  @override
  Future<CustomerOrderEntity> cancelOrder(
    String orderId, {
    required String reason,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.cancelMeOrder(orderId),
        data: {'reason': reason.trim()},
      );
      final data = ApiResponseParser.dataMap(response);
      return CustomerOrderEntity.fromJson(data);
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể hủy đơn hàng, vui lòng thử lại.',
      );
    }
  }

  @override
  Future<CustomerOrderEntity> decideCancellation(
    String orderId, {
    required bool approve,
    String? note,
  }) async {
    try {
      final body = <String, dynamic>{'approve': approve};
      if (note != null && note.trim().isNotEmpty) {
        body['note'] = note.trim();
      }
      final response = await _dio.post(
        ApiEndpoints.decideOrderCancellation(orderId),
        data: body,
      );
      return CustomerOrderEntity.fromJson(ApiResponseParser.dataMap(response));
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể xử lý quyết định hủy đơn.',
      );
    }
  }

  @override
  Future<void> submitReview(
    String orderId, {
    required int rating,
    String? comment,
  }) async {
    try {
      final body = <String, dynamic>{'rating': rating};
      if (comment != null && comment.trim().isNotEmpty) {
        body['comment'] = comment.trim();
      }
      await _dio.post(ApiEndpoints.orderReview(orderId), data: body);
    } on DioException catch (e) {
      throw ExceptionHandler.extractFailure(
        e,
        fallback: 'Không thể gửi đánh giá dịch vụ.',
      );
    }
  }

  @override
  Future<String?> getEvidenceSignedUrl(
    String orderId,
    String evidenceId,
  ) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.orderEvidence(orderId, evidenceId),
      );
      final data = ApiResponseParser.dataMap(response);
      return data['url']?.toString();
    } catch (_) {
      return null;
    }
  }
}
