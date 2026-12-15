import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/schedule/domain/entities/provider_setup_entity.dart';
import 'package:mobile/features/provider/workspace/data/repositories/dio_provider_dashboard_repository.dart';
import 'package:mobile/features/provider/schedule/data/repositories/dio_provider_schedule_repository.dart';
import 'package:mobile/features/provider/schedule/domain/entities/provider_working_hour_entity.dart';

class _RecordingDio implements Dio {
  Map<String, dynamic> setupResponse = {};
  Map<String, dynamic>? savedPayload;
  String? savedPath;
  int getCount = 0;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    getCount++;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'success': true, 'data': setupResponse} as T,
    );
  }

  @override
  Future<Response<T>> patch<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    savedPath = path;
    savedPayload = Map<String, dynamic>.from(data as Map);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'success': true, 'data': savedPayload} as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'service area update sends only the chosen fixed center and radius',
    () async {
      final dio = _RecordingDio();
      await DioProviderScheduleRepository(dio).updateServiceArea(
        const ProviderSetupEntity(
          serviceAreaName: '  Khu vực mới  ',
          serviceAreaLatitude: 21.1,
          serviceAreaLongitude: 106.1,
          serviceRadiusKm: 10,
        ),
      );
      expect(dio.savedPath, '/me/provider/setup/service-area');
      expect(dio.savedPayload, {
        'serviceAreaName': 'Khu vực mới',
        'serviceAreaLatitude': 21.1,
        'serviceAreaLongitude': 106.1,
        'serviceRadiusKm': 10,
      });
      expect(dio.getCount, 0);
    },
  );
  test(
    'updateSetupRadius sends only radius even before setup is complete',
    () async {
      final dio = _RecordingDio()
        ..setupResponse = {
          'serviceAreaName': 'Quận 1, TP.HCM',
          'serviceAreaLatitude': 10.7769,
          'serviceAreaLongitude': 106.7009,
          'serviceRadiusKm': 5,
          'workingHours': <dynamic>[],
          'services': [
            {'id': 'srv-active', 'status': 'ACTIVE'},
            {'id': 'srv-paused', 'status': 'PAUSED'},
          ],
        };

      final ds = DioProviderDashboardRepository(dio);
      await ds.updateSetupRadius(12);

      expect(dio.savedPath, '/me/provider/setup/radius');
      expect(dio.getCount, 0);
      expect(dio.savedPayload?['serviceRadiusKm'], 12);
      expect(dio.savedPayload?.length, 1);
    },
  );

  test('updateSetupRadius does not invent coordinates when missing', () async {
    final dio = _RecordingDio()
      ..setupResponse = {
        'serviceAreaName': '',
        'serviceAreaLatitude': null,
        'serviceAreaLongitude': null,
        'serviceRadiusKm': 5,
      };

    final ds = DioProviderDashboardRepository(dio);
    await ds.updateSetupRadius(10);
    expect(dio.savedPayload, {'serviceRadiusKm': 10});
    expect(
      ProviderSetupEntity.fromJson(dio.setupResponse).serviceAreaLatitude,
      isNull,
    );
  });

  test('updateWorkingHours sends only selected shifts', () async {
    final dio = _RecordingDio();
    final ds = DioProviderScheduleRepository(dio);
    await ds.updateWorkingHours(const [
      ProviderWorkingHourEntity(
        dayOfWeek: 1,
        startMinute: 480,
        endMinute: 1020,
      ),
    ]);
    expect(dio.savedPath, '/me/provider/setup/working-hours');
    expect(dio.getCount, 0);
    expect(dio.savedPayload, {
      'workingHours': [
        {'dayOfWeek': 1, 'startMinute': 480, 'endMinute': 1020},
      ],
    });
  });
}
