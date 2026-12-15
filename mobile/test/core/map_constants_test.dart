import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/constants/map_constants.dart';

void main() {
  test('uses OpenStreetMap by default and accepts a custom tile URL', () {
    const customUrl = String.fromEnvironment('TEST_MAP_TILE_URL');
    expect(
      MapConstants.tileUrlTemplate,
      customUrl.isEmpty ? MapConstants.osmTileUrl : customUrl,
    );
  });
}
