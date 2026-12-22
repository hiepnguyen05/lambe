import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/core/widgets/map/app_mini_map.dart';
import 'package:mobile/core/widgets/map/map_motion_path.dart';

void main() {
  testWidgets(
    'AppMiniMap in addressPicker mode does not run an active repeat animation loop',
    (tester) async {
      final controller = MapController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: AppMiniMap(
                mapController: controller,
                mode: AppMiniMapMode.addressPicker,
                initialCenter: const LatLng(10.7769, 106.7009),
              ),
            ),
          ),
        ),
      );

      // If an infinite Ticker repeat were running in addressPicker mode, pumpAndSettle would time out.
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.byType(AppMiniMap), findsOneWidget);
    },
  );

  group('SmoothGlideCurve', () {
    test('is monotonic from 0 to 1 with steady linear speed in first 85%', () {
      const curve = SmoothGlideCurve();
      expect(curve.transform(0), 0);
      expect(curve.transform(1), closeTo(1, 1e-6));

      final d1 = curve.transform(0.2) - curve.transform(0.1);
      final d2 = curve.transform(0.5) - curve.transform(0.4);
      final d3 = curve.transform(0.8) - curve.transform(0.7);
      expect(d1, closeTo(d2, 1e-6));
      expect(d2, closeTo(d3, 1e-6));

      // Gentle deceleration in the final 15%
      final tailStep = curve.transform(1.0) - curve.transform(0.9);
      expect(tailStep, lessThan(d1));
      expect(tailStep, greaterThan(0));
    });
  });

  group('MapMotionPath', () {
    test(
      'follows route polyline around a corner instead of cutting across',
      () {
        const start = LatLng(10.7700, 106.7000);
        const corner = LatLng(10.7700, 106.7010);
        const end = LatLng(10.7710, 106.7010);

        final path = MapMotionPath.between(
          start: start,
          end: end,
          routePoints: const [start, corner, end],
        );

        expect(path.points.length, 3);
        final mid = path.sample(0.5);
        // Halfway along an equal-leg L-shaped path is right at the corner
        expect(mid.latitude, closeTo(corner.latitude, 0.0001));
        expect(mid.longitude, closeTo(corner.longitude, 0.0001));
      },
    );

    test('falls back to straight line when routePoints is empty', () {
      const start = LatLng(10.7700, 106.7000);
      const end = LatLng(10.7720, 106.7020);
      final path = MapMotionPath.between(start: start, end: end);

      final mid = path.sample(0.5);
      expect(mid.latitude, closeTo(10.7710, 1e-6));
      expect(mid.longitude, closeTo(106.7010, 1e-6));
    });
  });

  group('AdaptiveMotionDuration', () {
    test(
      'uses the first measured GPS interval rather than a short default',
      () {
        final estimator = AdaptiveMotionDuration();
        final first = DateTime(2026, 12, 14, 20);
        estimator.nextDuration(first);
        final duration = estimator.nextDuration(
          first.add(const Duration(seconds: 10)),
        );
        expect(duration.inMilliseconds, greaterThanOrEqualTo(10000));
      },
    );

    test('adapts smoothly to real GPS update cadence', () {
      final estimator = AdaptiveMotionDuration();
      final t0 = DateTime(2026, 12, 14, 20, 0, 0);
      final first = estimator.nextDuration(t0);
      expect(first.inMilliseconds, greaterThanOrEqualTo(4500));

      // Simulate 8s GPS cadence -> duration should lengthen above 4.5s
      var current = t0;
      Duration latest = first;
      for (var i = 0; i < 6; i++) {
        current = current.add(const Duration(seconds: 8));
        latest = estimator.nextDuration(current);
      }
      expect(latest.inMilliseconds, greaterThan(7500));
      expect(
        latest.inMilliseconds,
        lessThanOrEqualTo(AdaptiveMotionDuration.maxMs),
      );
    });
  });
}
