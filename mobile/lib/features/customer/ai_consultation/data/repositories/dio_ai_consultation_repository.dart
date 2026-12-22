import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/network_exceptions.dart';

import '../../domain/entities/ai_consultation_entities.dart';

import '../../domain/repositories/ai_consultation_repository.dart';

class DioAiConsultationRepository
    implements AiConsultationRepository, AiConsultationHistoryRepository {
  final Dio _dio;

  DioAiConsultationRepository(this._dio);

  @override
  Future<String?> latestConversationId() async {
    final response = await _dio.get(ApiEndpoints.aiConversations);
    final items = ApiResponseParser.dataList(response);
    final first = items.whereType<Map>().firstOrNull;
    return first?['id']?.toString();
  }

  @override
  Future<void> recordFeedback(
    String conversationId,
    String clientMessageId,
    bool helpful,
  ) async {
    final response = await _dio.post(
      '${ApiEndpoints.aiConversationMessages(conversationId)}/${Uri.encodeComponent(clientMessageId)}/feedback',
      data: {'helpful': helpful},
    );
    ApiResponseParser.ensureSuccess(response);
  }

  @override
  Future<AiConsultationReplyEntity> refreshRecommendations({
    required String conversationId,
    required String clientMessageId,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.aiMessageRecommendations(conversationId, clientMessageId),
      );
      return AiConsultationReplyEntity.fromJson(
        ApiResponseParser.dataMap(response),
      );
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<String> createConversation() async {
    try {
      final response = await _dio.post(ApiEndpoints.aiConversations);
      return ApiResponseParser.dataMap(response)['id']?.toString() ?? '';
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<List<AiConsultationMessageEntity>> getMessages(String id) async {
    try {
      final response = await _dio.get(ApiEndpoints.aiConversationMessages(id));
      return ApiResponseParser.dataList(response)
          .whereType<Map>()
          .map(
            (item) => AiConsultationMessageEntity.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList(growable: false);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<AiConsultationReplyEntity> sendMessage({
    required String conversationId,
    required String clientMessageId,
    required String text,
    double? latitude,
    double? longitude,
    String? bookingType,
    DateTime? scheduledAt,
    String? customerAddressId,
    String? sourceClientMessageId,
    String? selectedServiceId,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.aiConversationMessages(conversationId),
        data: {
          'clientMessageId': clientMessageId,
          'text': text.trim(),
          if (customerAddressId != null) 'customerAddressId': customerAddressId,
          if (sourceClientMessageId != null)
            'sourceClientMessageId': sourceClientMessageId,
          if (selectedServiceId != null) 'selectedServiceId': selectedServiceId,
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          if (bookingType != null) 'bookingType': bookingType,
          if (scheduledAt != null)
            'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        },
      );
      return AiConsultationReplyEntity.fromJson(
        ApiResponseParser.dataMap(response),
      );
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<void> deleteConversation(String id) async {
    try {
      final response = await _dio.delete(ApiEndpoints.aiConversation(id));
      ApiResponseParser.ensureSuccess(response);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }

  @override
  Future<void> recordAction({
    required String conversationId,
    required String clientMessageId,
    required String type,
    String? targetId,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.aiConversationActions(conversationId),
        data: {
          'clientMessageId': clientMessageId,
          'type': type,
          if (targetId != null) 'targetId': targetId,
        },
      );
      ApiResponseParser.ensureSuccess(response);
    } on DioException catch (error) {
      throw ExceptionHandler.handleDioError(error);
    }
  }
}
