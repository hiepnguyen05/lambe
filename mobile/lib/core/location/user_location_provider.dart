import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class UserLocationModel {
  final double latitude;
  final double longitude;
  final String addressLine;
  final String? district;
  final String? city;
  final bool isLoaded;
  final bool hasPermission;
  final bool serviceEnabled;
  final String? error;

  const UserLocationModel({
    this.latitude = 10.7731,
    this.longitude = 106.703,
    this.addressLine = '',
    this.district,
    this.city,
    this.isLoaded = false,
    this.hasPermission = false,
    this.serviceEnabled = false,
    this.error,
  });

  UserLocationModel copyWith({
    double? latitude,
    double? longitude,
    String? addressLine,
    String? district,
    String? city,
    bool? isLoaded,
    bool? hasPermission,
    bool? serviceEnabled,
    String? error,
  }) {
    return UserLocationModel(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      addressLine: addressLine ?? this.addressLine,
      district: district ?? this.district,
      city: city ?? this.city,
      isLoaded: isLoaded ?? this.isLoaded,
      hasPermission: hasPermission ?? this.hasPermission,
      serviceEnabled: serviceEnabled ?? this.serviceEnabled,
      error: error,
    );
  }

  @override
  String toString() =>
      'UserLocationModel(lat: $latitude, lng: $longitude, address: $addressLine, isLoaded: $isLoaded)';
}

class UserLocationNotifier extends StateNotifier<UserLocationModel> {
  UserLocationNotifier() : super(const UserLocationModel());

  Future<UserLocationModel>? _fetchInFlight;
  StreamSubscription<Position>? _positionStreamSub;
  Timer? _geocodeDebounceTimer;
  DateTime? _lastGeocodeTime;
  double _lastGeocodeLat = 0.0;
  double _lastGeocodeLng = 0.0;

  @override
  void dispose() {
    _geocodeDebounceTimer?.cancel();
    _positionStreamSub?.cancel();
    super.dispose();
  }

  /// Lấy vị trí GPS hiện tại của người dùng kèm địa chỉ phường/quận/thành phố
  Future<UserLocationModel> fetchLocation({
    Duration timeout = const Duration(seconds: 8),
    bool enableStream = false,
  }) async {
    // Splash, login and home may all request the same fix concurrently.
    final pending = _fetchInFlight ??= _fetchLocation(timeout);
    try {
      final result = await pending;
      if (mounted &&
          enableStream &&
          result.error == null &&
          result.hasPermission) {
        startPositionStream();
      }
      return result;
    } finally {
      if (identical(_fetchInFlight, pending)) _fetchInFlight = null;
    }
  }

  Future<UserLocationModel> _fetchLocation(Duration timeout) async {
    try {
      debugPrint('📍 [UserLocation] Kiểm tra dịch vụ định vị GPS...');
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return state;
      if (!serviceEnabled) {
        debugPrint('⚠️ [UserLocation] Dịch vụ định vị đang tắt trên thiết bị.');
        state = state.copyWith(
          serviceEnabled: false,
          isLoaded: true,
          addressLine: 'Chưa bật định vị GPS',
          error: 'Dịch vụ định vị chưa bật',
        );
        return state;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (!mounted) return state;
      if (permission == LocationPermission.denied) {
        debugPrint('📍 [UserLocation] Yêu cầu cấp quyền định vị...');
        permission = await Geolocator.requestPermission();
        if (!mounted) return state;
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('⚠️ [UserLocation] Quyền định vị bị từ chối ($permission).');
        state = state.copyWith(
          hasPermission: false,
          serviceEnabled: serviceEnabled,
          isLoaded: true,
          addressLine: 'Chưa cấp quyền vị trí',
          error: 'Chưa cấp quyền truy cập vị trí',
        );
        return state;
      }

      // Dùng LocationAccuracy.medium (~100m) cho khách hàng: khóa tọa độ nhanh hơn & tiết kiệm pin
      final LocationSettings locationSettings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.medium,
          forceLocationManager: false,
          intervalDuration: const Duration(seconds: 2),
          timeLimit: timeout,
        );
      } else {
        locationSettings = AppleSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: timeout,
        );
      }

      Position? position;
      // Ưu tiên dùng vị trí gần nhất còn mới (< 2 phút, độ chính xác <= 200m)
      // để tránh bật chip GPS không cần thiết
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null &&
            lastKnown.accuracy <= 200 &&
            DateTime.now().difference(lastKnown.timestamp).inSeconds <= 120) {
          position = lastKnown;
          debugPrint(
            '📍 [UserLocation] Dùng vị trí cached còn mới: ${position.latitude}, ${position.longitude}',
          );
        }
      } catch (_) {}

      if (position == null) {
        try {
          debugPrint(
            '📍 [UserLocation] Đang lấy tọa độ GPS thực tế từ LocationManager...',
          );
          position = await Geolocator.getCurrentPosition(
            locationSettings: locationSettings,
          );
          debugPrint(
            '📍 [UserLocation] Tọa độ GPS tươi mới: ${position.latitude}, ${position.longitude}',
          );
        } catch (gpsError) {
          debugPrint(
            '⚠️ [UserLocation] getCurrentPosition lỗi ($gpsError), kiểm tra vị trí gần nhất...',
          );
          try {
            position = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 12),
              ),
            );
          } catch (_) {
            final fallback = await Geolocator.getLastKnownPosition();
            if (fallback != null &&
                fallback.accuracy <= 200 &&
                DateTime.now().difference(fallback.timestamp).inSeconds <=
                    120) {
              position = fallback;
            }
          }
        }
      }

      if (!mounted) return state;
      if (position == null) {
        debugPrint('⚠️ [UserLocation] Không thể lấy được tọa độ GPS.');
        state = state.copyWith(
          isLoaded: true,
          hasPermission: true,
          serviceEnabled: true,
          addressLine: state.addressLine.isNotEmpty
              ? state.addressLine
              : 'Không thể lấy tọa độ GPS',
          error: 'Không thể lấy tọa độ hiện tại',
        );
        return state;
      }

      await _applyPosition(position);
      if (!mounted) return state;

      return state;
    } catch (e) {
      debugPrint('❌ [UserLocation] Lỗi khi xử lý vị trí: $e');
      if (!mounted) return state;
      state = state.copyWith(
        isLoaded: true,
        addressLine: state.addressLine.isNotEmpty
            ? state.addressLine
            : 'Không thể xác định vị trí',
        error: e.toString(),
      );
      return state;
    }
  }

  void startPositionStream() => _startPositionStream();

  /// Update the address label from the shared provider fix without starting GPS.
  Future<void> updateAddressForPosition(Position position) =>
      _applyPosition(position);

  Future<void> stopPositionStream() async {
    _geocodeDebounceTimer?.cancel();
    _geocodeDebounceTimer = null;
    final previous = _positionStreamSub;
    _positionStreamSub = null;
    await previous?.cancel();
  }

  void _startPositionStream() {
    _positionStreamSub?.cancel();
    try {
      final LocationSettings streamSettings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        streamSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          forceLocationManager: false,
          distanceFilter: 10,
          intervalDuration: const Duration(
            seconds: 10,
          ), // Polling 10s kết hợp distanceFilter: 10m tránh cạn pin
        );
      } else {
        streamSettings = AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        );
      }

      _positionStreamSub =
          Geolocator.getPositionStream(locationSettings: streamSettings).listen(
            (Position newPos) {
              if (!mounted) return;
              // Chỉ cập nhật nếu tọa độ thực sự thay đổi đáng kể (>0.0001 ~ 11m)
              if ((newPos.latitude - state.latitude).abs() > 0.0001 ||
                  (newPos.longitude - state.longitude).abs() > 0.0001) {
                debugPrint(
                  '📡 [UserLocation] GPS máy ảo/thiết bị thay đổi: ${newPos.latitude}, ${newPos.longitude}',
                );
                // 1. Cập nhật ngay tọa độ mới vào state mà không cần chờ geocoding
                state = state.copyWith(
                  latitude: newPos.latitude,
                  longitude: newPos.longitude,
                  isLoaded: true,
                  hasPermission: true,
                  serviceEnabled: true,
                );

                // 2. Debounce và throttle reverse geocoding để tránh cạn pin & spam request
                _geocodeDebounceTimer?.cancel();
                _geocodeDebounceTimer = Timer(const Duration(seconds: 3), () {
                  if (!mounted) return;
                  final now = DateTime.now();
                  final hasMovedSignificantly =
                      (_lastGeocodeLat - newPos.latitude).abs() > 0.001 ||
                      (_lastGeocodeLng - newPos.longitude).abs() > 0.001;
                  final isTimeElapsed =
                      _lastGeocodeTime == null ||
                      now.difference(_lastGeocodeTime!) >
                          const Duration(seconds: 45);

                  if (hasMovedSignificantly || isTimeElapsed) {
                    _applyPosition(newPos);
                  }
                });
              }
            },
            onError: (err) {
              debugPrint('⚠️ [UserLocation] Lỗi stream vị trí: $err');
            },
          );
    } catch (e) {
      debugPrint('⚠️ [UserLocation] Không thể khởi chạy stream vị trí: $e');
    }
  }

  Future<void> _applyPosition(Position position) async {
    if (!mounted) return;
    // Publish the fix immediately even when the address service is slow.
    state = UserLocationModel(
      latitude: position.latitude,
      longitude: position.longitude,
      addressLine:
          '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}',
      isLoaded: true,
      hasPermission: true,
      serviceEnabled: true,
    );
    String address = '';
    String? district;
    String? city;

    try {
      final placemarks = await Geocoding()
          .placemarkFromCoordinates(position.latitude, position.longitude)
          .timeout(const Duration(seconds: 4));

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final rawParts = <String>[];

        final street = place.street ?? place.thoroughfare;
        final name = place.name;
        final subLocality = place.subLocality;
        final subAdmin = place.subAdministrativeArea;
        final locality = place.locality;
        final admin = place.administrativeArea;

        if (street != null && street.trim().isNotEmpty) {
          rawParts.add(street.trim());
        } else if (name != null && name.trim().isNotEmpty) {
          rawParts.add(name.trim());
        }

        if (subLocality != null && subLocality.trim().isNotEmpty) {
          rawParts.add(subLocality.trim());
        }
        if (subAdmin != null && subAdmin.trim().isNotEmpty) {
          district = subAdmin.trim();
          rawParts.add(district);
        }
        if (locality != null && locality.trim().isNotEmpty) {
          rawParts.add(locality.trim());
        }
        if (admin != null && admin.trim().isNotEmpty) {
          city = admin.trim();
          rawParts.add(city);
        }

        // Khử trùng lặp chuỗi địa chỉ
        final cleanParts = <String>[];
        for (final part in rawParts) {
          final lower = part.toLowerCase();
          final exists = cleanParts.any(
            (p) =>
                p.toLowerCase() == lower ||
                p.toLowerCase().contains(lower) ||
                lower.contains(p.toLowerCase()),
          );
          if (!exists) {
            cleanParts.add(part);
          }
        }

        if (cleanParts.isNotEmpty) {
          address = cleanParts.join(', ');
        }
      }
    } catch (geoError) {
      debugPrint(
        '⚠️ [UserLocation] Không thể reverse geocode tọa độ: $geoError',
      );
    }

    if (address.isEmpty) {
      address =
          '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
    }

    if (!mounted ||
        state.latitude != position.latitude ||
        state.longitude != position.longitude) {
      return;
    }

    state = UserLocationModel(
      latitude: position.latitude,
      longitude: position.longitude,
      addressLine: address,
      district: district,
      city: city,
      isLoaded: true,
      hasPermission: true,
      serviceEnabled: true,
    );

    _lastGeocodeTime = DateTime.now();
    _lastGeocodeLat = position.latitude;
    _lastGeocodeLng = position.longitude;

    debugPrint(
      '✅ [UserLocation] Vị trí mới được áp dụng: $address (${position.latitude}, ${position.longitude})',
    );
  }
}

final userLocationProvider =
    StateNotifierProvider<UserLocationNotifier, UserLocationModel>((ref) {
      return UserLocationNotifier();
    });
