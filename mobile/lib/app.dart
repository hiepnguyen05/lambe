import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/core/routing/app_router.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notification_coordinator.dart';
import 'package:mobile/features/shared/notifications/presentation/push_notification_coordinator.dart';

class LambeApp extends ConsumerStatefulWidget {
  const LambeApp({super.key});

  @override
  ConsumerState<LambeApp> createState() => _LambeAppState();
}

class _LambeAppState extends ConsumerState<LambeApp>
    with WidgetsBindingObserver {
  bool _locationRequestedForSession = false;
  Timer? _locationRetry;
  int _locationRetries = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(authNotifierProvider.select((v) => v.valueOrNull?.id), (
      previous,
      next,
    ) {
      if (next == previous) return;
      _locationRequestedForSession = false;
      _locationRetries = 0;
      _locationRetry?.cancel();
      if (next != null) _refreshLocation();
    }, fireImmediately: true);
  }

  void _refreshLocation() {
    // The permission prompt requires a visible Activity; never block routing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          ref.read(authNotifierProvider).valueOrNull == null ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _locationRequestedForSession = true;
      _locationRetry?.cancel();
      final userId = ref.read(authNotifierProvider).valueOrNull!.id;
      unawaited(
        ref.read(userLocationProvider.notifier).fetchLocation().then((
          location,
        ) {
          if (!mounted ||
              ref.read(authNotifierProvider).valueOrNull?.id != userId) {
            return;
          }
          if (location.error == null) {
            _locationRetries = 0;
          } else if (location.hasPermission &&
              location.serviceEnabled &&
              _locationRetries < 2) {
            _locationRetries++;
            _locationRetry?.cancel();
            _locationRetry = Timer(
              const Duration(seconds: 5),
              _refreshLocation,
            );
          }
        }),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final location = ref.read(userLocationProvider);
      if (!_locationRequestedForSession) {
        _refreshLocation();
      } else if (!location.isLoaded || location.error != null) {
        // Retry after returning from system settings, without repeatedly
        // opening the permission dialog if the user declined it.
        unawaited(_retryGrantedLocation());
      }
    }
  }

  Future<void> _retryGrantedLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (mounted &&
          (permission == LocationPermission.always ||
              permission == LocationPermission.whileInUse) &&
          await Geolocator.isLocationServiceEnabled()) {
        if (mounted) _refreshLocation();
      }
    } catch (_) {
      // The normal manual refresh remains available on unsupported devices.
    }
  }

  @override
  void dispose() {
    _locationRetry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) {
    final goRouter = ref.watch(goRouterProvider);

    return MaterialApp.router(
      title: 'Lambe Beauty',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: goRouter,
      scaffoldMessengerKey: _messengerKey,
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.3,
          child: PushNotificationCoordinator(
            router: goRouter,
            messengerKey: _messengerKey,
            child: OrderNotificationCoordinator(
              router: goRouter,
              messengerKey: _messengerKey,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
