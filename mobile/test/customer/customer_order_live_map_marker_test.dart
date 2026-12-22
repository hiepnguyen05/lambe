import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/core/widgets/map/app_mini_map.dart';

const _destination = LatLng(21.031, 105.839);
const _start = LatLng(21.028, 105.834);
const _next = LatLng(21.030, 105.838);
const _route = [_start, LatLng(21.029, 105.835), _destination];

void main() {
  testWidgets(
    'ten-second GPS samples keep moving and use the displayed position on retarget',
    (tester) async {
      final controller = MapController();
      final now = DateTime.now();
      const third = LatLng(21.0305, 105.8385);
      Widget mapAt(LatLng point, DateTime at) => _map(
        AppMiniMap(
          mapController: controller,
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          currentPosition: point,
          positionCapturedAt: at,
        ),
      );
      await tester.pumpWidget(
        mapAt(_start, now.subtract(const Duration(seconds: 10))),
      );
      await tester.pumpWidget(mapAt(_next, now));
      await tester.pump(const Duration(seconds: 6));
      final midway = _currentMarker(tester);
      expect(midway.longitude, greaterThan(_start.longitude));
      expect(midway.longitude, lessThan(_next.longitude));
      await tester.pumpWidget(
        mapAt(third, now.add(const Duration(seconds: 5))),
      );
      expect(
        _currentMarker(tester).longitude,
        closeTo(midway.longitude, 0.000001),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(_currentMarker(tester).longitude, greaterThan(midway.longitude));
      expect(_currentMarker(tester).longitude, lessThan(third.longitude));
      // Replayed older GPS must not replace the newest movement target.
      await tester.pumpWidget(mapAt(_start, now));
      await tester.pump(const Duration(seconds: 12));
      expect(_currentMarker(tester), third);
    },
  );

  testWidgets(
    'expires position without API events and clears it when tracking ends',
    (tester) async {
      final controller = MapController();
      final at = DateTime.now().subtract(const Duration(seconds: 18));
      Widget mapAt({bool ended = false}) => _map(
        AppMiniMap(
          mapController: controller,
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          currentPosition: _start,
          positionCapturedAt: at,
          trackingEnded: ended,
          distanceMeters: 500,
          durationSeconds: 120,
        ),
      );
      await tester.pumpWidget(mapAt());
      expect(find.text('2 phút'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Vị trí chưa cập nhật'), findsOneWidget);
      expect(find.text('2 phút'), findsNothing);
      expect(_currentMarker(tester), _start);
      await tester.pumpWidget(mapAt(ended: true));
      expect(find.byIcon(Icons.delivery_dining_rounded), findsNothing);
    },
  );

  testWidgets(
    'location interpolation remains visible with reduced animations',
    (tester) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final controller = MapController();
      Widget mapAt(LatLng point) => _map(
        AppMiniMap(
          mapController: controller,
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          currentPosition: point,
        ),
      );

      await tester.pumpWidget(mapAt(_start));
      await tester.pumpWidget(mapAt(_next));
      await tester.pump(const Duration(seconds: 1));
      expect(_currentMarker(tester).longitude, greaterThan(_start.longitude));
      expect(_currentMarker(tester).longitude, lessThan(_next.longitude));
    },
  );

  testWidgets('temporary loss of tracking retains a clearly stale marker', (
    tester,
  ) async {
    final controller = MapController();
    Widget mapAt(LatLng? point) => _map(
      AppMiniMap(
        mapController: controller,
        mode: AppMiniMapMode.customerTracking,
        initialCenter: _destination,
        destination: _destination,
        currentPosition: point,
      ),
    );

    await tester.pumpWidget(mapAt(_start));
    await tester.pumpWidget(mapAt(null));
    expect(find.byIcon(Icons.delivery_dining_rounded), findsOneWidget);
    expect(_currentMarker(tester), _start);
    expect(find.text('Vị trí chưa cập nhật'), findsOneWidget);
    await tester.pumpWidget(mapAt(_next));
    await tester.pump(const Duration(seconds: 1));
    expect(_currentMarker(tester).longitude, greaterThan(_start.longitude));
    expect(_currentMarker(tester).longitude, lessThan(_next.longitude));
  });

  testWidgets('customer map shows the real route and moves smoothly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _map(
        AppMiniMap(
          mapController: MapController(),
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          positionLabel: 'Đang tới',
          currentPosition: _start,
          routePoints: _route,
          durationSeconds: 720,
          distanceMeters: 2400,
        ),
      ),
    );

    expect(find.text('12 phút'), findsOneWidget);
    expect(find.text('2,4 km'), findsOneWidget);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    expect(find.byIcon(Icons.location_on_rounded), findsOneWidget);
    expect(find.byIcon(Icons.spa_rounded), findsNothing);
    expect(find.byIcon(Icons.delivery_dining_rounded), findsOneWidget);
    expect(find.byIcon(Icons.two_wheeler_rounded), findsNothing);
    expect(_routeOnMap(tester), _route);
    expect(_currentMarker(tester), _start);

    await tester.pumpWidget(
      _map(
        AppMiniMap(
          mapController: MapController(),
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          positionLabel: 'Đang tới',
          currentPosition: _next,
          routePoints: _route,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2250));
    final midway = _currentMarker(tester);
    expect(midway.latitude, greaterThan(_start.latitude));
    expect(midway.latitude, lessThan(_next.latitude));
    expect(tester.takeException(), isNull);
  });

  testWidgets('provider map uses the same route and offers navigation', (
    tester,
  ) async {
    await tester.pumpWidget(
      _map(
        AppMiniMap(
          mapController: MapController(),
          mode: AppMiniMapMode.providerNavigation,
          initialCenter: _destination,
          destination: _destination,
          currentPosition: _start,
          onNavigate: () {},
          routePoints: _route,
          durationSeconds: 360,
          distanceMeters: 1700,
        ),
      ),
    );

    expect(_routeOnMap(tester), _route);
    expect(find.text('6 phút'), findsOneWidget);
    expect(find.text('1,7 km'), findsOneWidget);
    expect(find.text('Bạn ở đây'), findsOneWidget);
    expect(find.byTooltip('Mở chỉ đường'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('address map has no false marker and accepts a selected point', (
    tester,
  ) async {
    LatLng? selected;
    await tester.pumpWidget(
      _map(
        AppMiniMap(
          mapController: MapController(),
          mode: AppMiniMapMode.addressPicker,
          initialCenter: _destination,
          onSelectLocation: (point) => selected = point,
        ),
      ),
    );

    expect(find.text('Chạm để chọn vị trí'), findsOneWidget);
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      isEmpty,
    );
    await tester.tap(find.byType(FlutterMap));
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trip summary fits a narrow map with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _map(
        AppMiniMap(
          mapController: MapController(),
          mode: AppMiniMapMode.customerTracking,
          initialCenter: _destination,
          destination: _destination,
          positionLabel: 'Đang tới',
          currentPosition: _start,
          durationSeconds: 720,
          distanceMeters: 2400,
        ),
        textScaler: const TextScaler.linear(2),
      ),
    );

    expect(find.text('12 phút'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _map(Widget child, {TextScaler textScaler = TextScaler.noScaling}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: Scaffold(body: SizedBox(height: 320, child: child)),
    ),
  );
}

List<LatLng> _routeOnMap(WidgetTester tester) {
  final layer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
  return layer.polylines.last.points;
}

LatLng _currentMarker(WidgetTester tester) {
  final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
  return layer.markers.last.point;
}
