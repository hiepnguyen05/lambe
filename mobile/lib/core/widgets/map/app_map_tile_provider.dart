import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_map/flutter_map.dart';

TileProvider? _sharedMapTileProvider;

/// Returns a shared disk-cached [TileProvider] with a 40 MB cap and 7-day
/// freshness on native devices, while avoiding platform channel calls under `flutter test`.
TileProvider createAppMapTileProvider() {
  return _sharedMapTileProvider ??= _buildAppMapTileProvider();
}

TileProvider _buildAppMapTileProvider() {
  if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
    return NetworkTileProvider(
      cachingProvider: const DisabledMapCachingProvider(),
    );
  }
  return NetworkTileProvider(
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: 40 * 1024 * 1024,
      overrideFreshAge: const Duration(days: 7),
    ),
  );
}
