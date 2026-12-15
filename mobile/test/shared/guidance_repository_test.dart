import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/shared/guidance/data/guidance_repository.dart';
import 'package:mobile/features/shared/guidance/domain/guidance_progress.dart';

class _Dio extends DioMixin implements Dio {
  bool offline = false;
  List<Map<String, dynamic>> records = [];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (offline) throw DioException(requestOptions: RequestOptions(path: path));
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'success': true, 'data': records} as T,
    );
  }

  @override
  Future<Response<T>> put<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
    ProgressCallback? onSendProgress,
  }) async {
    if (offline) throw DioException(requestOptions: RequestOptions(path: path));
    final row = {
      'tourId': path.split('/').last,
      ...data as Map<String, dynamic>,
    };
    records = [row];
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'success': true, 'data': row} as T,
    );
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('newest tour version wins regardless of server row order', () async {
    final dio = _Dio()
      ..records = [
        {
          'tourId': 'customer_home',
          'version': 2,
          'stepIndex': 2,
          'status': 'COMPLETED',
        },
        {
          'tourId': 'customer_home',
          'version': 1,
          'stepIndex': 0,
          'status': 'STARTED',
        },
      ];
    final repository = GuidanceRepository(dio, const FlutterSecureStorage());
    final records = await repository.load('a', CancelToken());
    expect(records['customer_home']?.version, 2);
    expect(records['customer_home']?.status, 'COMPLETED');
  });
  test(
    'offline cache is scoped by account and pending steps sync on reconnect',
    () async {
      final dio = _Dio()..offline = true;
      const storage = FlutterSecureStorage();
      final repository = GuidanceRepository(dio, storage);
      const pending = GuidanceProgress(
        tourId: 'provider_start',
        status: 'DISMISSED',
        version: 1,
        stepIndex: 1,
        pendingSync: true,
      );
      await repository.cache('a', {'provider_start': pending});
      expect(
        (await repository.load(
          'a',
          CancelToken(),
        ))['provider_start']?.pendingSync,
        isTrue,
      );
      expect(await repository.load('b', CancelToken()), isEmpty);
      dio.offline = false;
      final synced = await repository.load('a', CancelToken());
      expect(synced['provider_start']?.status, 'DISMISSED');
      expect(synced['provider_start']?.pendingSync, isFalse);
      final cached =
          jsonDecode((await storage.read(key: 'guidance:a'))!) as List;
      expect((cached.single as Map)['pendingSync'], isFalse);
    },
  );
  test('server completion supersedes a previously synced local step from another device', () async {
    final dio = _Dio()
      ..records = [
        {
          'tourId': 'customer_home',
          'version': 1,
          'stepIndex': 2,
          'status': 'COMPLETED',
        },
      ];
    final repository = GuidanceRepository(dio, const FlutterSecureStorage());
    await repository.cache('a', {
      'customer_home': const GuidanceProgress(
        tourId: 'customer_home',
        status: 'STARTED',
        version: 1,
        stepIndex: 0,
      ),
    });
    expect(
      (await repository.load('a', CancelToken()))['customer_home']?.status,
      'COMPLETED',
    );
  });
}
