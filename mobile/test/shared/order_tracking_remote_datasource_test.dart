import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/features/shared/tracking/data/order_tracking_remote_datasource.dart';

class _TrackingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.uri.path, '/api/me/orders/order-1/tracking/events');
    final event =
        'data: ${jsonEncode({
          'status': 'LIVE',
          'position': {'latitude': 21.02, 'longitude': 105.85, 'accuracyMeters': 10, 'capturedAt': DateTime.now().toUtc().toIso8601String()},
          'route': null,
        })}\n\n';
    final chunks = [event.substring(0, 7), event.substring(7)];
    return ResponseBody(
      Stream.fromIterable(chunks.map(utf8.encode)),
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _PositionAdapter implements HttpClientAdapter {
  final bool accepted;

  _PositionAdapter({this.accepted = true});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.method, 'PUT');
    expect(options.uri.path, '/api/me/provider/orders/order-1/location');
    expect(options.data, containsPair('latitude', 21.02));
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'accepted': accepted,
          if (accepted)
            'tracking': {
              'status': 'LIVE',
              'position': {
                'latitude': 21.02,
                'longitude': 105.85,
                'capturedAt': DateTime.now().toUtc().toIso8601String(),
              },
              'route': {
                'coordinates': [
                  [105.85, 21.02],
                  [105.86, 21.03],
                ],
                'distanceMeters': 1400,
                'durationSeconds': 600,
              },
            },
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'SSE ignores repeated and older GPS samples but still emits tracking end',
    () async {
      final now = DateTime.now();
      Map<String, dynamic> sample(double lat, DateTime at) => {
        'status': 'LIVE',
        'position': {
          'latitude': lat,
          'longitude': 105.85,
          'capturedAt': at.toUtc().toIso8601String(),
        },
      };
      final events = [
        sample(21.02, now.subtract(const Duration(seconds: 3))),
        sample(21.03, now),
        sample(21.01, now.subtract(const Duration(seconds: 5))),
        sample(21.03, now),
        {'status': 'INACTIVE', 'position': null},
      ];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'))
        ..httpClientAdapter = _SequenceTrackingAdapter(events);
      final token = CancelToken();
      final snapshots = await OrderTrackingRemoteDataSource(dio)
          .watch('order-1', token)
          .toList();
      token.cancel();
      expect(snapshots.map((s) => s.position?.latitude), [21.02, 21.03, null]);
      expect(snapshots.last.status, 'INACTIVE');
    },
  );

  test('reads a real provider position from split SSE chunks', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'));
    dio.httpClientAdapter = _TrackingAdapter();
    final token = CancelToken();
    final source = OrderTrackingRemoteDataSource(dio);

    final snapshot = await source.watch('order-1', token).first;
    token.cancel();

    expect(snapshot.status, 'LIVE');
    expect(snapshot.position!.latitude, 21.02);
    expect(snapshot.position!.longitude, 105.85);
  });

  test(
    'provider position upload receives the same route as the customer',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'));
      dio.httpClientAdapter = _PositionAdapter();
      final source = OrderTrackingRemoteDataSource(dio);
      final position = Position(
        latitude: 21.02,
        longitude: 105.85,
        timestamp: DateTime.now(),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );

      final snapshot = await source.sendProviderPosition('order-1', position);

      expect(snapshot!.status, 'LIVE');
      expect(snapshot.distanceMeters, 1400);
      expect(snapshot.durationSeconds, 600);
      expect(snapshot.routePoints.first.latitude, 21.02);
      expect(snapshot.routePoints.last.longitude, 105.86);
    },
  );

  test('rejected position upload does not return a stale route', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'));
    dio.httpClientAdapter = _PositionAdapter(accepted: false);
    final source = OrderTrackingRemoteDataSource(dio);
    final position = Position(
      latitude: 21.02,
      longitude: 105.85,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    expect(await source.sendProviderPosition('order-1', position), isNull);
  });

  test('watch uses exponential backoff and avoids repeated snapshot storms on connection outage', () {
    fakeAsync((async) {
      var eventAttempts = 0;
      var snapshotAttempts = 0;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'))
        ..httpClientAdapter = _OutageTrackingAdapter(
          onEvent: () => eventAttempts++,
          onSnapshot: () => snapshotAttempts++,
        );
      final source = OrderTrackingRemoteDataSource(dio);
      final token = CancelToken();

      final sub = source.watch('order-1', token).listen((_) {});
      async.elapse(const Duration(seconds: 10));
      token.cancel();
      unawaited(sub.cancel());
      async.flushMicrotasks();

      expect(eventAttempts, lessThanOrEqualTo(4));
      expect(snapshotAttempts, lessThanOrEqualTo(1));
    });
  });
}

class _SequenceTrackingAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> events;
  _SequenceTrackingAdapter(this.events);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody(
    Stream.fromIterable(
      events.map((event) => utf8.encode('data: ${jsonEncode(event)}\n\n')),
    ),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/event-stream'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _OutageTrackingAdapter implements HttpClientAdapter {
  final void Function() onEvent;
  final void Function() onSnapshot;

  _OutageTrackingAdapter({required this.onEvent, required this.onSnapshot});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path.endsWith('/events')) {
      onEvent();
    } else {
      onSnapshot();
    }
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'network down',
    );
  }

  @override
  void close({bool force = false}) {}
}
