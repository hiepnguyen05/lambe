import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/core/routing/app_mode.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';

class _RaceMemoryStorage implements SecureStorageService {
  String? accessToken;
  String? refreshToken;

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<void> saveAccessToken(String token) async => accessToken = token;

  @override
  Future<void> saveRefreshToken(String token) async => refreshToken = token;

  @override
  Future<void> clearAll() async {
    accessToken = null;
    refreshToken = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FnAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _FnAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'in-flight token refresh does not write tokens back after user logs out',
    () async {
      final storage = _RaceMemoryStorage()
        ..accessToken = 'expired-token'
        ..refreshToken = 'old-refresh';
      final refreshGate = Completer<void>();
      final refreshStarted = Completer<void>();

      final refreshDio = Dio(BaseOptions(baseUrl: ApiEndpoints.baseUrl))
        ..httpClientAdapter = _FnAdapter((options) async {
          refreshStarted.complete();
          await refreshGate.future;
          return ResponseBody.fromString(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'zombie-access',
                'refreshToken': 'zombie-refresh',
              },
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          refreshDioProvider.overrideWithValue(refreshDio),
        ],
      );
      addTearDown(container.dispose);

      final dio = container.read(dioProvider);
      dio.httpClientAdapter = _FnAdapter(
        (_) async => ResponseBody.fromString(
          jsonEncode({'message': 'Unauthorized'}),
          401,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );

      final pendingRequest = dio.get('/orders').then<Object?>((r) => r).catchError((Object e) => e);
      await refreshStarted.future;

      // User logs out while refresh is in flight.
      await storage.clearAll();
      refreshGate.complete();
      await pendingRequest;

      expect(storage.accessToken, isNull);
      expect(storage.refreshToken, isNull);
    },
  );

  test(
    'signedInRedirect blocks non-provider users from /feed/compose and /feed/posts/:id/edit',
    () {
      const customer = UserEntity(
        id: 'cust-1',
        roles: ['CUSTOMER'],
        onboardingStatus: 'COMPLETED',
      );
      const provider = UserEntity(
        id: 'prov-1',
        roles: ['CUSTOMER', 'PROVIDER'],
        onboardingStatus: 'COMPLETED',
      );

      expect(
        signedInRedirect(customer, AppMode.customer, '/feed/compose'),
        '/home',
      );
      expect(
        signedInRedirect(customer, AppMode.customer, '/feed/posts/abc/edit'),
        '/home',
      );
      expect(
        signedInRedirect(provider, AppMode.provider, '/feed/compose'),
        isNull,
      );
      expect(
        signedInRedirect(provider, AppMode.provider, '/feed/posts/abc/edit'),
        isNull,
      );
    },
  );
}
