import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/widgets/map/app_map_tile_layer.dart';
import 'package:mobile/core/widgets/map/app_map_tile_provider.dart';

void main() {
  test('createAppMapTileProvider returns a shared singleton instance', () {
    final first = createAppMapTileProvider();
    final second = createAppMapTileProvider();
    expect(identical(first, second), isTrue);
  });

  testWidgets(
    'AppMapTileLayer applies ColorFiltered per tile via tileBuilder instead of wrapping entire TileLayer',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              options: MapOptions(),
              children: [AppMapTileLayer.tracking()],
            ),
          ),
        ),
      );
      await tester.pump();

      final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(tileLayer.tileBuilder, isNotNull);
      // No ancestor ColorFiltered wrapping the whole TileLayer (which forces full-viewport saveLayer).
      final ancestorColorFilter = find.ancestor(
        of: find.byType(TileLayer),
        matching: find.byType(ColorFiltered),
      );
      expect(ancestorColorFilter, findsNothing);
    },
  );
}
