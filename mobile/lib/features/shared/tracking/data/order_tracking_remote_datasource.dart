import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/reconnect_backoff.dart';

import '../domain/order_tracking_snapshot.dart';

class OrderTrackingRemoteDataSource {
  final Dio _dio;

  OrderTrackingRemoteDataSource(this._dio);

  Future<OrderTrackingSnapshot?> sendProviderPosition(
    String orderId,
    Position position, {
    CancelToken? cancelToken,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.providerOrderLocation(orderId),
      cancelToken: cancelToken,
      data: {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'accuracyMeters': position.accuracy,
        'capturedAt': position.timestamp.toUtc().toIso8601String(),
        if (position.heading >= 0 && position.heading <= 360)
          'headingDegrees': position.heading,
      },
    );
    final data = response.data?['data'];
    if (data is! Map<String, dynamic> || data['accepted'] != true) {
      return null;
    }
    final tracking = data['tracking'];
    return tracking is Map<String, dynamic>
        ? OrderTrackingSnapshot.fromJson(tracking)
        : null;
  }

  Future<OrderTrackingSnapshot> getSnapshot(String orderId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.orderTracking(orderId),
    );
    final data = response.data?['data'];
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid tracking response');
    }
    return OrderTrackingSnapshot.fromJson(data);
  }

  Future<Map<String, dynamic>> getProviderOrder(
    String orderId,
    CancelToken cancelToken,
  ) async => ApiResponseParser.dataMap(
    await _dio.get(
      ApiEndpoints.meProviderOrder(orderId),
      cancelToken: cancelToken,
    ),
  );

  Stream<OrderTrackingSnapshot> watch(
    String orderId,
    CancelToken cancelToken,
  ) async* {
    final backoff = ReconnectBackoff(
      initialDelay: const Duration(seconds: 2),
      maxDelay: const Duration(seconds: 30),
    );
    var snapshotAttemptedInOutage = false;
    DateTime? newestCapturedAt;

    bool shouldEmit(OrderTrackingSnapshot snapshot) {
      if (snapshot.status == 'INACTIVE' || snapshot.position == null) {
        return true;
      }
      final capturedAt = snapshot.capturedAt;
      if (capturedAt == null || !snapshot.hasFreshPosition) return false;
      if (newestCapturedAt != null && !capturedAt.isAfter(newestCapturedAt!)) {
        return false;
      }
      newestCapturedAt = capturedAt;
      return true;
    }

    bool isTerminalStatus(int? status) =>
        status == 401 || status == 403 || status == 404;

    bool isConnectionFailure(DioException error) =>
        error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout;

    while (!cancelToken.isCancelled) {
      try {
        final response = await _dio.get<ResponseBody>(
          ApiEndpoints.orderTrackingEvents(orderId),
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: Duration.zero,
            headers: {'Accept': 'text/event-stream'},
          ),
          cancelToken: cancelToken,
        );
        final body = response.data;
        if (body != null) {
          await for (final line
              in utf8.decoder
                  .bind(body.stream)
                  .transform(const LineSplitter())) {
            if (!line.startsWith('data: ')) continue;
            try {
              final data = jsonDecode(line.substring(6));
              if (data is Map<String, dynamic>) {
                final snapshot = OrderTrackingSnapshot.fromJson(data);
                backoff.reset();
                snapshotAttemptedInOutage = false;
                if (shouldEmit(snapshot)) yield snapshot;
                if (snapshot.status == 'INACTIVE') return;
              }
            } catch (formatError) {
              debugPrint(
                '[OrderTracking] Malformed SSE event data: $formatError',
              );
            }
          }
        }
      } on DioException catch (error) {
        if (cancelToken.isCancelled) return;
        if (isTerminalStatus(error.response?.statusCode)) {
          rethrow;
        }
        if (!snapshotAttemptedInOutage && !isConnectionFailure(error)) {
          snapshotAttemptedInOutage = true;
          try {
            final snapshot = await getSnapshot(orderId);
            if (shouldEmit(snapshot)) yield snapshot;
            if (snapshot.status == 'INACTIVE') return;
          } on DioException catch (fallbackError) {
            if (isTerminalStatus(fallbackError.response?.statusCode)) {
              rethrow;
            }
          } catch (fallbackError) {
            debugPrint(
              '[OrderTracking] Fallback snapshot after DioException failed: $fallbackError',
            );
          }
        }
      } catch (error) {
        if (cancelToken.isCancelled) return;
        debugPrint('[OrderTracking] Unexpected stream error: $error');
        if (!snapshotAttemptedInOutage) {
          snapshotAttemptedInOutage = true;
          try {
            final snapshot = await getSnapshot(orderId);
            if (shouldEmit(snapshot)) yield snapshot;
            if (snapshot.status == 'INACTIVE') return;
          } catch (fallbackError) {
            debugPrint(
              '[OrderTracking] Fallback snapshot after error failed: $fallbackError',
            );
          }
        }
      }
      if (!cancelToken.isCancelled) {
        await Future.any<void>([
          Future<void>.delayed(backoff.nextDelay()),
          cancelToken.whenCancel.then<void>((_) {}, onError: (_) {}),
        ]);
      }
    }
  }
}
