import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/map_constants.dart';
import '../../theme/app_colors.dart';
import 'app_map_tile_layer.dart';
import 'map_motion_path.dart';

enum AppMiniMapMode { customerTracking, providerNavigation, addressPicker }

class AppMiniMap extends StatefulWidget {
  final MapController mapController;
  final AppMiniMapMode mode;
  final LatLng initialCenter;
  final LatLng? destination;
  final LatLng? currentPosition;
  final DateTime? positionCapturedAt;
  final bool trackingEnded;
  final List<LatLng> routePoints;
  final bool isGeoapifyRoute;
  final int? durationSeconds;
  final int? distanceMeters;
  final String destinationLabel;
  final String positionLabel;
  final ValueChanged<LatLng>? onSelectLocation;
  final VoidCallback? onNavigate;
  final bool showControls;

  const AppMiniMap({
    super.key,
    required this.mapController,
    required this.mode,
    required this.initialCenter,
    this.destination,
    this.currentPosition,
    this.positionCapturedAt,
    this.trackingEnded = false,
    this.routePoints = const [],
    this.isGeoapifyRoute = false,
    this.durationSeconds,
    this.distanceMeters,
    this.destinationLabel = 'Điểm hẹn',
    this.positionLabel = 'Bạn ở đây',
    this.onSelectLocation,
    this.onNavigate,
    this.showControls = true,
  });

  @override
  State<AppMiniMap> createState() => _AppMiniMapState();
}

class _AppMiniMapState extends State<AppMiniMap>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _minMoveMeters = 1.5;
  static const double _maxSmoothJumpMeters = 1500.0;
  static const _freshnessLimit = Duration(seconds: 20);

  late final AnimationController _movement;
  late final CurvedAnimation _curvedMovement;
  late final AnimationController _pulse;
  final AdaptiveMotionDuration _motionDuration = AdaptiveMotionDuration();
  MapMotionPath? _motionPath;
  LatLng? _lastPosition;
  DateTime? _lastCapturedAt;
  Timer? _freshnessTimer;
  bool _positionFresh = false;
  bool _reduceMotion = false;
  bool _cameraSyncScheduled = false;
  bool _facingLeft = false;
  bool _didFitRoute = false;
  bool _following = false;
  bool _foreground = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _movement = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: AdaptiveMotionDuration.defaultMs),
      value: 1,
      // Location interpolation conveys live data, not a decorative animation.
      animationBehavior: AnimationBehavior.preserve,
    );
    _curvedMovement = CurvedAnimation(
      parent: _movement,
      curve: const SmoothGlideCurve(),
    );
    _movement.addListener(_onMovementTick);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _updatePosition();
    _syncPulseAnimation();
    _scheduleInitialFit();
  }

  void _onMovementTick() {
    final path = _motionPath;
    if (path == null) return;
    final progress = _curvedMovement.value;
    final dx = path.horizontalDirectionAt(progress);
    if (dx.abs() > 1e-6) {
      _facingLeft = dx < 0;
    }
    _syncFollowingCamera();
  }

  void _syncFollowingCamera() {
    if (!mounted ||
        !_following ||
        !_didFitRoute ||
        !_foreground ||
        !_tickerEnabled) {
      return;
    }
    // forward(from: 0) also notifies during didUpdateWidget. Do not mutate
    // FlutterMap's camera while the widget tree is being built.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_cameraSyncScheduled) return;
      _cameraSyncScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _cameraSyncScheduled = false;
        _syncFollowingCamera();
      });
      return;
    }
    final pos = _displayedPosition;
    if (pos != null) {
      widget.mapController.move(pos, widget.mapController.camera.zoom);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    _tickerEnabled = enabled;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncPulseAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (_foreground != fg) {
      _foreground = fg;
      if (fg &&
          _lastCapturedAt != null &&
          DateTime.now().difference(_lastCapturedAt!) >= _freshnessLimit) {
        setState(() => _positionFresh = false);
      }
      _syncPulseAnimation();
    }
  }

  void _syncPulseAnimation() {
    final shouldPulse =
        _foreground &&
        _tickerEnabled &&
        !_reduceMotion &&
        widget.mode != AppMiniMapMode.addressPicker &&
        _positionFresh;
    if (shouldPulse) {
      if (!_pulse.isAnimating) {
        _pulse.repeat();
      }
    } else {
      if (_pulse.isAnimating) _pulse.stop();
      if (_pulse.value != 1) _pulse.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant AppMiniMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode ||
        widget.destination != oldWidget.destination) {
      _didFitRoute = false;
    }
    if (widget.currentPosition != oldWidget.currentPosition ||
        widget.positionCapturedAt != oldWidget.positionCapturedAt ||
        widget.trackingEnded != oldWidget.trackingEnded ||
        widget.mode != oldWidget.mode) {
      _updatePosition();
    }
    _syncPulseAnimation();
    _scheduleInitialFit();
  }

  void _updatePosition() {
    if (widget.trackingEnded || widget.mode == AppMiniMapMode.addressPicker) {
      _freshnessTimer?.cancel();
      _positionFresh = false;
      _movement.stop();
      _motionPath = null;
      _lastPosition = null;
      _lastCapturedAt = null;
      _motionDuration.reset();
      return;
    }
    final next = widget.currentPosition;
    final capturedAt = widget.positionCapturedAt;
    if (capturedAt != null &&
        _lastCapturedAt != null &&
        (capturedAt.isBefore(_lastCapturedAt!) ||
            (capturedAt.isAtSameMomentAs(_lastCapturedAt!) &&
                next != null &&
                next != _lastPosition))) {
      return; // A delayed/replayed sample must not move the marker backwards.
    }
    _freshnessTimer?.cancel();
    final age = capturedAt == null
        ? null
        : DateTime.now().difference(capturedAt);
    final remaining = age == null ? null : _freshnessLimit - age;
    if (next == null ||
        !next.latitude.isFinite ||
        !next.longitude.isFinite ||
        next.latitude.abs() > 90 ||
        next.longitude.abs() > 180 ||
        (remaining != null && remaining <= Duration.zero) ||
        (age != null && age < const Duration(seconds: -10))) {
      // Keep the last verified target visible, without pretending it is live.
      _positionFresh = false;
      return;
    }
    _positionFresh = true;
    if (remaining != null) {
      _freshnessTimer = Timer(remaining, () {
        if (!mounted) return;
        setState(() => _positionFresh = false);
        _syncPulseAnimation();
      });
    }
    _lastCapturedAt = capturedAt;
    final duration = _motionDuration.nextDuration(capturedAt ?? DateTime.now());
    if (next == _lastPosition) {
      return; // Stationary fixes refresh age, not motion.
    }

    final displayed = _displayedPosition;
    _lastPosition = next;
    final direct = displayed == null
        ? null
        : MapMotionPath.between(start: displayed, end: next);
    if (direct == null ||
        direct.totalMeters < _minMoveMeters ||
        direct.totalMeters > _maxSmoothJumpMeters ||
        !_foreground ||
        !_tickerEnabled) {
      _motionPath = MapMotionPath.between(start: next, end: next);
      _movement.value = 1;
      return;
    }
    final routedPath = MapMotionPath.between(
      start: displayed!,
      end: next,
      routePoints: widget.routePoints,
    );
    // A refreshed route may no longer contain the previous GPS point; never
    // turn a small real movement into a huge path (and a visible teleport).
    _motionPath = routedPath.totalMeters <= _maxSmoothJumpMeters
        ? routedPath
        : direct;
    _movement.duration = duration;
    _movement.forward(from: 0);
  }

  LatLng? get _displayedPosition {
    final path = _motionPath;
    if (path == null) return null;
    return path.sample(_curvedMovement.value);
  }

  void _scheduleInitialFit() {
    if (_didFitRoute ||
        widget.mode == AppMiniMapMode.addressPicker ||
        _lastPosition == null ||
        widget.destination == null) {
      return;
    }
    _didFitRoute = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showRoute();
    });
  }

  double get _maxZoom => switch (widget.mode) {
    AppMiniMapMode.customerTracking => 15,
    AppMiniMapMode.providerNavigation => 18,
    AppMiniMapMode.addressPicker => 19,
  };

  void _showRoute() {
    _following = false;
    final destination = widget.destination;
    final position = _displayedPosition;
    if (destination == null) return;
    if (position == null) {
      widget.mapController.move(destination, _maxZoom.clamp(0, 16));
      return;
    }
    widget.mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([position, destination]),
        padding: const EdgeInsets.fromLTRB(48, 96, 48, 48),
        maxZoom: _maxZoom.clamp(0, 15),
      ),
    );
  }

  void _centerOnPosition() {
    final position = _displayedPosition;
    if (position == null) return;
    if (widget.mode == AppMiniMapMode.providerNavigation) {
      setState(() => _following = true);
    }
    widget.mapController.move(position, _maxZoom.clamp(0, 16));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _freshnessTimer?.cancel();
    _movement.removeListener(_onMovementTick);
    _curvedMovement.dispose();
    _movement.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAddress = widget.mode == AppMiniMapMode.addressPicker;
    final hasRoute = _positionFresh && widget.routePoints.length > 1;
    final showGeoapifyCredit = hasRoute && widget.isGeoapifyRoute;

    return RepaintBoundary(
      child: Stack(
        children: [
          FlutterMap(
            mapController: widget.mapController,
            options: MapOptions(
              initialCenter: widget.currentPosition ?? widget.initialCenter,
              initialZoom: isAddress ? 16 : 14.5,
              minZoom: isAddress ? 12 : 11,
              maxZoom: _maxZoom,
              backgroundColor: LambeTrackingMapTone.backgroundColor,
              onTap: widget.onSelectLocation == null
                  ? null
                  : (_, point) => widget.onSelectLocation!(point),
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _following) {
                  setState(() => _following = false);
                }
              },
            ),
            children: [
              const AppMapTileLayer.tracking(),
              if (hasRoute)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: widget.routePoints,
                      strokeWidth: 9,
                      color: const Color(0xE6FFFFFF),
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                    ),
                    Polyline(
                      points: widget.routePoints,
                      strokeWidth: 5,
                      color: AppColors.primaryContainer,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                    ),
                  ],
                ),
              AnimatedBuilder(
                animation: _movement,
                builder: (context, _) {
                  final position = _displayedPosition;
                  return MarkerLayer(
                    markers: [
                      if (widget.destination != null)
                        Marker(
                          point: widget.destination!,
                          width: 94,
                          height: 72,
                          child: _DestinationMarker(
                            label: widget.destinationLabel,
                          ),
                        ),
                      if (position != null && !isAddress)
                        Marker(
                          point: position,
                          width: 94,
                          height: 78,
                          child: _CurrentPositionMarker(
                            label: _positionFresh
                                ? widget.positionLabel
                                : 'Vị trí cuối',
                            pulseAnimation: _pulse,
                            facingLeft: _facingLeft,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          if (widget.showControls || showGeoapifyCredit)
            Positioned(
              top: widget.showControls ? 14 : 90,
              left: 14,
              right: 68,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.showControls)
                      _MapSummary(
                        isAddress: isAddress,
                        hasDestination: widget.destination != null,
                        hasPosition: _lastPosition != null,
                        isStale: _lastPosition != null && !_positionFresh,
                        durationSeconds: _positionFresh
                            ? widget.durationSeconds
                            : null,
                        distanceMeters: _positionFresh
                            ? widget.distanceMeters
                            : null,
                      ),
                    if (showGeoapifyCredit) ...[
                      const SizedBox(height: 4),
                      const _MapAttribution(
                        label: 'Powered by Geoapify',
                        url: 'https://www.geoapify.com/',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (widget.showControls)
            Positioned(
              top: 14,
              right: 14,
              child: Column(
                children: [
                  if (widget.mode == AppMiniMapMode.providerNavigation &&
                      widget.onNavigate != null) ...[
                    _MapButton(
                      icon: Icons.near_me_rounded,
                      tooltip: 'Mở chỉ đường',
                      onTap: widget.onNavigate,
                    ),
                    const SizedBox(height: 8),
                  ],
                  _MapButton(
                    icon: isAddress
                        ? Icons.center_focus_strong_rounded
                        : Icons.my_location_rounded,
                    tooltip: isAddress
                        ? 'Xem địa chỉ đã chọn'
                        : widget.mode == AppMiniMapMode.providerNavigation
                        ? 'Bám theo vị trí của tôi'
                        : 'Xem vị trí chuyên viên',
                    onTap: isAddress
                        ? () => widget.mapController.move(
                            widget.destination ?? widget.initialCenter,
                            16,
                          )
                        : _lastPosition == null
                        ? null
                        : _centerOnPosition,
                  ),
                  if (!isAddress) ...[
                    const SizedBox(height: 8),
                    _MapButton(
                      icon: Icons.alt_route_rounded,
                      tooltip: 'Xem toàn bộ hành trình',
                      onTap: _showRoute,
                    ),
                  ],
                ],
              ),
            ),
          const Positioned(
            bottom: 8,
            left: 8,
            child: _MapAttribution(
              label: MapConstants.attribution,
              url: 'https://www.openstreetmap.org/copyright',
            ),
          ),
        ],
      ),
    );
  }
}

class _MapAttribution extends StatelessWidget {
  final String label;
  final String url;

  const _MapAttribution({required this.label, required this.url});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE6FFFFFF),
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: () {
          launchUrl(
            Uri.parse(url),
            mode: LaunchMode.externalApplication,
          ).catchError((_) => false);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _MapSummary extends StatelessWidget {
  final bool isAddress;
  final bool hasDestination;
  final bool hasPosition;
  final bool isStale;
  final int? durationSeconds;
  final int? distanceMeters;

  const _MapSummary({
    required this.isAddress,
    required this.hasDestination,
    required this.hasPosition,
    required this.isStale,
    required this.durationSeconds,
    required this.distanceMeters,
  });

  @override
  Widget build(BuildContext context) {
    final hasRoute =
        hasPosition &&
        durationSeconds != null &&
        distanceMeters != null &&
        durationSeconds! >= 0 &&
        distanceMeters! >= 0;
    final title = isAddress
        ? hasDestination
              ? 'Địa chỉ đã chọn'
              : 'Chạm để chọn vị trí'
        : isStale
        ? 'Vị trí chưa cập nhật'
        : hasRoute
        ? '${(durationSeconds! / 60).ceil()} phút'
        : hasPosition
        ? 'Đang tính tuyến'
        : 'Đang chờ vị trí';
    final distance = hasRoute
        ? distanceMeters! < 1000
              ? '${distanceMeters!} m'
              : '${(distanceMeters! / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km'
        : null;

    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: const Color(0x220B1C30),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Wrap(
          spacing: 10,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 8, color: AppColors.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            if (distance != null)
              Text(
                distance,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DestinationMarker extends StatelessWidget {
  final String label;

  const _DestinationMarker({required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _MarkerCircle(
          icon: Icons.location_on_rounded,
          color: AppColors.primary,
        ),
        const SizedBox(height: 3),
        _MarkerLabel(label: label, dot: true),
      ],
    );
  }
}

class _CurrentPositionMarker extends StatelessWidget {
  final String label;
  final Animation<double> pulseAnimation;
  final bool facingLeft;

  const _CurrentPositionMarker({
    required this.label,
    required this.pulseAnimation,
    this.facingLeft = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 54,
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: pulseAnimation,
                  builder: (context, _) {
                    final pulse = pulseAnimation.value;
                    return Transform.scale(
                      scale: 1 + pulse * 0.55,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer.withValues(
                            alpha: 0.5 * (1 - pulse),
                          ),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  },
                ),
              ),
              _MarkerCircle(
                icon: Icons.delivery_dining_rounded,
                color: AppColors.primaryContainer,
                flipHorizontal: facingLeft,
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        _MarkerLabel(label: label),
      ],
    );
  }
}

class _MarkerCircle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool flipHorizontal;

  const _MarkerCircle({
    required this.icon,
    required this.color,
    this.flipHorizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(icon, color: Colors.white, size: 20);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: flipHorizontal
          ? Transform.flip(flipX: true, child: iconWidget)
          : iconWidget,
    );
  }
}

class _MarkerLabel extends StatelessWidget {
  final String label;
  final bool dot;

  const _MarkerLabel({required this.label, this.dot = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 94, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xF5FFFFFF),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x260F172A),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            const Icon(Icons.circle, size: 6, color: AppColors.secondary),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _MapButton({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}
