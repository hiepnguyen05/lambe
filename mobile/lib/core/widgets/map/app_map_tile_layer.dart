import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../constants/map_constants.dart';
import 'app_map_tile_provider.dart';

enum AppMapAppearance { standard, tracking }

class AppMapTileLayer extends StatelessWidget {
  final AppMapAppearance appearance;

  const AppMapTileLayer({
    super.key,
    this.appearance = AppMapAppearance.standard,
  });

  const AppMapTileLayer.tracking({super.key})
    : appearance = AppMapAppearance.tracking;

  static const _standardColorFilter = ColorFilter.matrix(
    LambeMapTone._colorMatrix,
  );
  static const _trackingColorFilter = ColorFilter.matrix(
    LambeTrackingMapTone.colorMatrix,
  );

  static Widget _standardTileBuilder(
    BuildContext context,
    Widget tileWidget,
    TileImage tile,
  ) => ColorFiltered(colorFilter: _standardColorFilter, child: tileWidget);

  static Widget _trackingTileBuilder(
    BuildContext context,
    Widget tileWidget,
    TileImage tile,
  ) => ColorFiltered(colorFilter: _trackingColorFilter, child: tileWidget);

  @override
  Widget build(BuildContext context) {
    final isTracking = appearance == AppMapAppearance.tracking;
    final tileLayer = TileLayer(
      urlTemplate: MapConstants.tileUrlTemplate,
      userAgentPackageName: MapConstants.userAgentPackageName,
      maxZoom: MapConstants.maxZoom,
      tileProvider: createAppMapTileProvider(),
      tileBuilder: isTracking ? _trackingTileBuilder : _standardTileBuilder,
    );

    if (!isTracking) {
      return RepaintBoundary(child: tileLayer);
    }

    return RepaintBoundary(
      child: ColoredBox(
        color: LambeTrackingMapTone.backgroundColor,
        child: Stack(
          fit: StackFit.expand,
          children: [
            tileLayer,
            const IgnorePointer(child: ColoredBox(color: Color(0x04FFFFFF))),
          ],
        ),
      ),
    );
  }
}

class LambeMapTone extends StatelessWidget {
  final Widget child;

  const LambeMapTone({super.key, required this.child});

  static const _colorMatrix = <double>[
    0.686,
    0.176,
    0.018,
    0,
    20,
    0.052,
    0.810,
    0.018,
    0,
    26,
    0.052,
    0.176,
    0.651,
    0,
    25,
    0,
    0,
    0,
    1,
    0,
  ];

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix(_colorMatrix),
        child: child,
      ),
    );
  }
}

class LambeTrackingMapTone extends StatelessWidget {
  static const Color backgroundColor = Color(0xFFEDF3F2);

  final Widget child;

  const LambeTrackingMapTone({super.key, required this.child});

  /// Color matrix with alpha 0.96 baked in (avoids separate Opacity saveLayer).
  static const colorMatrix = <double>[
    0.91,
    0.03,
    0,
    0,
    4,
    0.01,
    0.95,
    0,
    0,
    3,
    0,
    0.02,
    0.93,
    0,
    5,
    0,
    0,
    0,
    0.96,
    0,
  ];

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ColoredBox(
        color: backgroundColor,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(
              colorFilter: const ColorFilter.matrix(colorMatrix),
              child: child,
            ),
            const IgnorePointer(child: ColoredBox(color: Color(0x04FFFFFF))),
          ],
        ),
      ),
    );
  }
}
