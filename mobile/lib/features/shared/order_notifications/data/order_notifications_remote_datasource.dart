import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/api_response_parser.dart';
import 'package:mobile/core/network/reconnect_backoff.dart';

import '../domain/order_notification.dart';

class OrderNotificationsRemoteDataSource {
  final Dio _dio;
  Future<List<OrderNotification>>? _inFlightList;
  List<OrderNotification>? _cachedList;
  DateTime? _cachedAt;

  OrderNotificationsRemoteDataSource(this._dio);

  Future<List<OrderNotification>> list() async {
    final now = DateTime.now();
    if (_cachedList != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!).inMilliseconds < 1500) {
      return _cachedList!;
    }
    if (_inFlightList != null) return _inFlightList!;

    final request = _fetchList().then((items) {
      _cachedList = items;
      _cachedAt = DateTime.now();
      return items;
    }).whenComplete(() {
      _inFlightList = null;
    });
    _inFlightList = request;
    return request;
  }

  Future<List<OrderNotification>> _fetchList() async {
    final response = await _dio.get(ApiEndpoints.meNotifications);
    return ApiResponseParser.dataList(response)
        .whereType<Map<String, dynamic>>()
        .map(OrderNotification.fromJson)
        .toList();
  }

  Future<void> markRead(String id) async {
    _cachedAt = null;
    final response = await _dio.patch(ApiEndpoints.markNotificationRead(id));
    ApiResponseParser.ensureSuccess(response);
  }

  Stream<OrderNotification> watch({
    CancelToken? cancelToken,
    void Function(bool connected)? onConnectionChanged,
  }) async* {
    String? after;
    final backoff = ReconnectBackoff();
    void reportConnected(bool connected) {
      onConnectionChanged?.call(connected);
    }

    while (!(cancelToken?.isCancelled ?? false)) {
      var connected = false;
      try {
        final response = await _dio.get<ResponseBody>(
          ApiEndpoints.notificationEvents,
          queryParameters: after == null ? null : {'after': after},
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: Duration.zero,
            headers: {'Accept': 'text/event-stream'},
          ),
        );
        final body = response.data;
        if (body != null) {
          connected = true;
          reportConnected(true);
          await for (final line
              in utf8.decoder.bind(body.stream).transform(const LineSplitter())) {
            if (cancelToken?.isCancelled ?? false) break;
            if (line.startsWith(':')) backoff.reset();
            if (!line.startsWith('data: ')) continue;
            try {
              final value = jsonDecode(line.substring(6));
              if (value is! Map<String, dynamic>) continue;
              backoff.reset();
              after = value['id']?.toString();
              yield OrderNotification.fromJson(value);
            } catch (_) {
              // Bỏ qua dòng SSE lỗi định dạng để giữ kết nối
            }
          }
        }
      } on DioException catch (error) {
        if (cancelToken?.isCancelled ?? false) break;
        final status = error.response?.statusCode;
        if (status == 401 || status == 403) rethrow;
      } catch (_) {
        if (cancelToken?.isCancelled ?? false) break;
        // Tự phục hồi với backoff khi kết nối bị ngắt hoặc lỗi định dạng
      } finally {
        if (connected) {
          reportConnected(false);
        }
      }
      if (cancelToken?.isCancelled ?? false) break;
      final delay = backoff.nextDelay();
      if (cancelToken != null) {
        await Future.any<void>([
          Future<void>.delayed(delay),
          cancelToken.whenCancel.then<void>((_) {}, onError: (_) {}),
        ]);
      } else {
        await Future<void>.delayed(delay);
      }
    }
  }
}
