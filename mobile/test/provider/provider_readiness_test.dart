import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/features/provider/workspace/application/provider_readiness_provider.dart';
import 'package:mobile/features/provider/workspace/data/repositories/dio_provider_dashboard_repository.dart';

class _Gps extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.denied;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
}

void main() {
  test(
    'lists the missing setup checks from the availability response',
    () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'GET');
              expect(request.path, '/me/provider/availability');
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {
                    'success': true,
                    'data': {
                      'receivingEligibility': {
                        'eligible': false,
                        'blockerCode': 'PROVIDER_SETUP_INCOMPLETE',
                        'blockerMessage': 'Hãy hoàn tất thiết lập.',
                        'checks': [
                          {'code': 'AREA', 'ready': true},
                          {'code': 'WORKING_HOURS', 'ready': false},
                          {'code': 'SERVICES', 'ready': false},
                        ],
                      },
                    },
                  },
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);
      final repository = DioProviderDashboardRepository(dio);
      expect(
        await repository.getReceivingBlocker(cancelToken: CancelToken()),
        'Bạn cần hoàn tất: Lịch làm việc, Dịch vụ đủ điều kiện.',
      );
    },
  );

  testWidgets('GPS checklist refreshes after returning from device settings', (
    tester,
  ) async {
    final original = GeolocatorPlatform.instance;
    final gps = _Gps();
    GeolocatorPlatform.instance = gps;
    addTearDown(() => GeolocatorPlatform.instance = original);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(gpsReadinessProvider, (_, _) {});
    addTearDown(subscription.close);
    expect(await container.read(gpsReadinessProvider.future), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    gps.permission = LocationPermission.whileInUse;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 1));
    expect(await container.read(gpsReadinessProvider.future), isTrue);
    await tester.pump(const Duration(milliseconds: 1));
  });
}
