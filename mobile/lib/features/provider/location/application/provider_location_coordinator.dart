import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/features/shared/tracking/domain/order_tracking_snapshot.dart';

/// One sensor and one upload in flight for receiving and EN_ROUTE.
/// An already started mobile location session may continue in background.
class ProviderLocationCoordinator extends ChangeNotifier {
  final Future<Position> Function(bool) locate;
  final Stream<Position> Function(bool) positions;
  final Future<void> Function(Position, CancelToken) heartbeat;
  final Future<bool> Function(CancelToken) availability;
  final Future<OrderTrackingSnapshot?> Function(String, Position, CancelToken)
  send;
  final Future<Map<String, dynamic>> Function(String, CancelToken) getOrder;
  final DateTime Function() now;
  final bool backgroundExecution;
  final Duration trackingUploadMinInterval;
  final Future<void> Function(bool)? retainEngine;
  final Future<bool> Function()? prepareEngine;
  StreamSubscription<Position>? _subscription;
  Timer? _tick, _statusTimer, _startupTimer;
  CancelToken _cancel = CancelToken();
  Future<void> _sensorChange = Future.value();
  Future<Position>? _capture;
  Position? _latest, _lastTrackingPosition;
  OrderTrackingSnapshot? _tracking;
  DateTime? _heartbeatAttempt, _trackingAttempt;
  DateTime? _trackingAcknowledgedAt;
  String? _orderId, _issue;
  bool _online = false,
      _known = false,
      _foreground = true,
      _sending = false,
      _checking = false,
      _checkingOrder = false,
      _disposed = false,
      _reconcilingResume = false,
      _orderVerified = true;
  bool _serviceStarted = false;
  bool _servicePrepared = false;
  int _generation = 0;

  ProviderLocationCoordinator({
    required this.locate,
    required this.positions,
    required this.heartbeat,
    required this.availability,
    required this.send,
    required this.getOrder,
    DateTime Function()? clock,
    this.backgroundExecution = false,
    this.trackingUploadMinInterval = const Duration(seconds: 5),
    this.retainEngine,
    this.prepareEngine,
  }) : now = clock ?? DateTime.now;
  bool get online => _online;
  bool get availabilityKnown => _known;
  bool get foreground => _foreground;
  String? get issue => _issue;
  String? get orderId => _orderId;
  OrderTrackingSnapshot? get tracking => _tracking;
  LatLng? get currentPosition =>
      _latest == null ? null : LatLng(_latest!.latitude, _latest!.longitude);
  DateTime? get currentPositionCapturedAt => _latest?.timestamp;
  bool get _active =>
      !_disposed &&
      (_foreground ||
          (backgroundExecution && (_serviceStarted || _servicePrepared))) &&
      (_online || _orderId != null);

  bool _valid(Position p, {int seconds = 30}) =>
      p.latitude.isFinite &&
      p.longitude.isFinite &&
      p.latitude.abs() <= 90 &&
      p.longitude.abs() <= 180 &&
      p.accuracy.isFinite &&
      p.accuracy >= 0 &&
      p.accuracy <= 100 &&
      now().difference(p.timestamp).inSeconds <= seconds &&
      p.timestamp.difference(now()).inSeconds <= 10;

  bool get _canCaptureSilently =>
      (_foreground && _known) ||
      (backgroundExecution && _serviceStarted && _active);

  Future<Position> capture({bool requestPermission = false}) async {
    final canCapture =
        _foreground || (!requestPermission && _canCaptureSilently);
    if (_disposed || !canCapture) {
      throw StateError('Hãy mở ứng dụng để lấy vị trí.');
    }
    if (_latest != null && _valid(_latest!, seconds: 10)) return _latest!;
    final generation = _generation;
    final pending = _capture ??= locate(requestPermission);
    try {
      final value = await pending;
      if (_disposed ||
          generation != _generation ||
          (!_foreground && (requestPermission || !_canCaptureSilently))) {
        throw StateError('Phiên vị trí đã thay đổi.');
      }
      if (!_valid(value, seconds: 55)) {
        throw StateError('GPS chưa đủ mới/chính xác. Vui lòng thử lại.');
      }
      _receive(value);
      return value;
    } finally {
      if (identical(_capture, pending)) _capture = null;
    }
  }

  Future<void> confirmedOnline(bool value, {Position? seed}) async {
    if (_disposed) return;
    final changed = _online != value || _subscription == null;
    final validSeed = seed != null && _valid(seed);
    _online = value;
    _known = true;
    _issue = null;
    if (validSeed) {
      _latest = seed;
      _heartbeatAttempt = now();
    }
    _notify();
    // Never restart a running foreground service from a hidden Activity.
    if (changed &&
        !_foreground &&
        (_serviceStarted || _servicePrepared) &&
        _orderId != null) {
      return;
    }
    if (changed) await _restart(keepLatest: validSeed);
  }

  Future<void> reconcileAvailability() async {
    if (_disposed || (!_foreground && !_active) || _checking) return;
    _checking = true;
    final generation = _generation, token = _cancel;
    _known = false;
    _notify();
    try {
      final value = await availability(token);
      if (_disposed ||
          (!_foreground && !_active) ||
          generation != _generation) {
        return;
      }
      await confirmedOnline(value);
    } catch (_) {
      if (!_disposed && generation == _generation) {
        _issue = 'Chưa xác minh được trạng thái nhận đơn. Hãy tải lại.';
        _notify();
      }
    } finally {
      _checking = false;
    }
  }

  Future<void> start(String id) async {
    if (_disposed || (id == _orderId && _orderVerified)) return;
    _orderId = id;
    _orderVerified = true;
    _tracking = null;
    _trackingAttempt = null;
    _lastTrackingPosition = null;
    _trackingAcknowledgedAt = null;
    await _restart();
  }

  Future<void> stop({String? onlyOrderId}) async {
    if (_disposed || (onlyOrderId != null && _orderId != onlyOrderId)) return;
    _orderId = null;
    _tracking = null;
    _trackingAttempt = null;
    _lastTrackingPosition = null;
    if (!_foreground && (_serviceStarted || _servicePrepared) && _online) {
      // Continue the same GPS stream to receive orders; Android prohibits
      // starting another location FGS while hidden.
      _statusTimer?.cancel();
      _statusTimer = null;
      _notify();
      return;
    }
    await _restart();
  }

  Future<void> stopAll() async {
    if (_disposed) return;
    _online = false;
    _known = false;
    _orderId = null;
    _orderVerified = false;
    _tracking = null;
    _trackingAttempt = null;
    _lastTrackingPosition = null;
    _trackingAcknowledgedAt = null;
    await _restart();
  }

  Future<void> setForeground(bool value) async {
    if (_disposed || value == _foreground) return;
    _foreground = value;
    if (!value &&
        backgroundExecution &&
        (_serviceStarted || _servicePrepared)) {
      // The native service was prepared or started while visible. Keep that same sensor
      // and its notification alive; never start a new location FGS here.
      _notify();
      return;
    }
    if (value && backgroundExecution && (_serviceStarted || _servicePrepared)) {
      // Do not tear down a healthy service during a Home/recents round-trip.
      await reconcileAvailability();
      await _checkOrder();
      return;
    }
    if (!value) _orderVerified = false;
    _known = false;
    _reconcilingResume = value;
    await _restart();
    if (value && !_disposed) {
      // Read the server before renewing a receiving session; never auto go-online.
      await reconcileAvailability();
      await _checkOrder();
      _reconcilingResume = false;
      await _restart();
    }
  }

  Future<void> _restart({bool keepLatest = false}) {
    final generation = ++_generation;
    _cancel.cancel();
    _cancel = CancelToken();
    _tick?.cancel();
    _tick = null;
    _statusTimer?.cancel();
    _statusTimer = null;
    _startupTimer?.cancel();
    _startupTimer = null;
    if (!keepLatest) _latest = null;
    if (!_foreground) _tracking = null;
    _notify();
    _sensorChange = _sensorChange
        .then((_) async {
          await _subscription?.cancel();
          _subscription = null;
          _serviceStarted = false;
          _servicePrepared = false;
          if (!_active || generation != _generation || _reconcilingResume) {
            if (generation == _generation) await retainEngine?.call(false);
            return;
          }
          // Resume waits for explicit server reconciliation below, not cached online UI.
          if (!_known && _orderId == null) {
            await retainEngine?.call(false);
            return;
          }
          if (backgroundExecution && _foreground && prepareEngine != null) {
            final prepared = await prepareEngine!.call();
            if (_disposed || generation != _generation) {
              // _sensorChange serializes a newer start after this cleanup.
              if (prepared) await retainEngine?.call(false);
              return;
            }
            _servicePrepared = prepared;
          }
          if (!_active || generation != _generation) return;
          _subscription = positions(_orderId != null && _orderVerified).listen(
            (p) {
              if (generation == _generation) {
                if (!_serviceStarted) {
                  _serviceStarted = true;
                  _startupTimer?.cancel();
                  unawaited(retainEngine?.call(true));
                }
                _receive(p);
              }
            },
            onError: (Object _) {
              if (!_disposed && generation == _generation) {
                _sensorFailed(
                  'Không cập nhật được GPS. Kiểm tra quyền và định vị.',
                );
              }
            },
          );
          if (_servicePrepared && !_serviceStarted) {
            // Do not keep a started service indefinitely with no GPS fix.
            _startupTimer = Timer(const Duration(seconds: 55), () {
              if (_disposed || generation != _generation || _serviceStarted) {
                return;
              }
              _sensorFailed(
                'Không nhận được GPS. Hãy mở Lambe để kiểm tra vị trí.',
              );
            });
          }
          _tick = Timer.periodic(
            const Duration(seconds: 10),
            (_) => unawaited(_flush()),
          );
          if (_orderId != null) {
            _statusTimer = Timer.periodic(
              const Duration(seconds: 20),
              (_) => unawaited(_checkOrder()),
            );
          }
        })
        .catchError((Object _) {
          if (!_disposed && generation == _generation) {
            _servicePrepared = false;
            unawaited(retainEngine?.call(false));
            _known = false;
            _issue = 'Không mở được GPS. Kiểm tra quyền và thử lại.';
            _notify();
          }
        });
    return _sensorChange;
  }

  void _sensorFailed(String issue) {
    _generation++;
    final subscription = _subscription;
    _subscription = null;
    _serviceStarted = false;
    _servicePrepared = false;
    _startupTimer?.cancel();
    _tick?.cancel();
    _statusTimer?.cancel();
    _cancel.cancel();
    _cancel = CancelToken();
    _latest = null;
    _known = false;
    _issue = issue;
    // Ensure cancellation finishes before releasing the explicitly started
    // service, and serialize cleanup with any visible retry.
    _sensorChange = _sensorChange.then((_) async {
      try {
        await subscription?.cancel();
      } finally {
        await retainEngine?.call(false);
      }
    });
    _notify();
  }

  void _receive(Position p) {
    if (_disposed ||
        (!_foreground && !_active) ||
        !_valid(p) ||
        (_latest != null && !p.timestamp.isAfter(_latest!.timestamp))) {
      return;
    }
    _latest = p;
    _issue = null;
    _notify();
    unawaited(_flush());
  }

  Future<void> _flush() async {
    if (!_active || _sending) return;
    final generation = _generation,
        id = _orderVerified ? _orderId : null,
        token = _cancel,
        at = now();
    final point = _latest;
    final validPoint = point != null && _valid(point) ? point : null;
    final elapsed = _trackingAttempt == null
        ? 999
        : at.difference(_trackingAttempt!).inSeconds;
    final moved = validPoint == null || _lastTrackingPosition == null
        ? double.infinity
        : Geolocator.distanceBetween(
            _lastTrackingPosition!.latitude,
            _lastTrackingPosition!.longitude,
            validPoint.latitude,
            validPoint.longitude,
          );
    final trackDue =
        id != null &&
        validPoint != null &&
        (_trackingAcknowledgedAt == null ||
            validPoint.timestamp.isAfter(_trackingAcknowledgedAt!)) &&
        elapsed >= trackingUploadMinInterval.inSeconds &&
        (elapsed >= 10 || moved >= 25);
    final heartDue =
        _online &&
        (_heartbeatAttempt == null ||
            at.difference(_heartbeatAttempt!).inSeconds >= 60);
    final canCaptureForHeartbeat =
        heartDue && validPoint == null && _canCaptureSilently;
    if (!trackDue &&
        !(heartDue && (validPoint != null || canCaptureForHeartbeat))) {
      return;
    }
    _sending = true;
    Position? capturedPoint;
    try {
      if (trackDue) {
        final trackPoint = validPoint;
        _trackingAttempt = at;
        _lastTrackingPosition = trackPoint;
        try {
          final value = await send(id, trackPoint, token);
          if (!_disposed && generation == _generation) {
            _trackingAcknowledgedAt = trackPoint.timestamp;
          }
          if (!_disposed && generation == _generation && value != null) {
            _tracking = value;
            _notify();
          }
        } on DioException catch (error) {
          if (!_disposed &&
              generation == _generation &&
              const {403, 404}.contains(error.response?.statusCode)) {
            await stop(onlyOrderId: id);
          } else if (!_disposed &&
              generation == _generation &&
              error.response?.statusCode == 409) {
            // 409 can mean a stale GPS sample; verify the order before ending tracking.
            await _checkOrder();
          }
        } catch (_) {
          /* Next tick uses only the latest fresh sample. */
        }
      }
      if (_disposed || generation != _generation) return;
      if (heartDue) {
        var heartPoint = _latest != null && _valid(_latest!) ? _latest : null;
        if (heartPoint == null && _canCaptureSilently) {
          try {
            final captured = await capture(requestPermission: false);
            if (_disposed || generation != _generation) return;
            if (_valid(captured)) {
              capturedPoint = captured;
              heartPoint = captured;
            }
          } catch (_) {
            return;
          }
        }
        if (heartPoint == null || !_valid(heartPoint)) return;
        _heartbeatAttempt = now();
        try {
          await heartbeat(heartPoint, token);
          if (!_disposed && generation == _generation && !_known) {
            _known = true;
            _notify();
          }
        } catch (_) {
          if (!_disposed && generation == _generation) {
            // Retry transient failures on the next few ticks, rather than waiting
            // another full minute (the server presence TTL is only two minutes).
            _heartbeatAttempt = now().subtract(const Duration(seconds: 50));
            await reconcileAvailability();
          }
        }
      }
    } finally {
      _sending = false;
      final baseline = point ?? capturedPoint;
      if (_active &&
          _latest != null &&
          (baseline == null ||
              _latest!.timestamp.isAfter(baseline.timestamp))) {
        unawaited(_flush());
      }
    }
  }

  Future<void> _checkOrder() async {
    final id = _orderId, generation = _generation, token = _cancel;
    if (!_active || id == null || _checkingOrder) return;
    _checkingOrder = true;
    try {
      final value = await getOrder(id, token);
      if (!_disposed && generation == _generation) {
        if (value['status'] != 'EN_ROUTE') {
          await stop(onlyOrderId: id);
        } else if (!_orderVerified) {
          _orderVerified = true;
          await _restart();
        }
      }
    } on DioException catch (error) {
      if (!_disposed &&
          generation == _generation &&
          const {403, 404}.contains(error.response?.statusCode)) {
        await stop(onlyOrderId: id);
      }
    } catch (_) {
      /* Keep last order, do not infer completion from a network error. */
    } finally {
      _checkingOrder = false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _cancel.cancel();
    _tick?.cancel();
    _statusTimer?.cancel();
    _startupTimer?.cancel();
    _latest = null;
    _tracking = null;
    _serviceStarted = false;
    _servicePrepared = false;
    final subscription = _subscription;
    _subscription = null;
    unawaited(() async {
      try {
        await subscription?.cancel();
      } finally {
        await retainEngine?.call(false);
      }
    }());
    super.dispose();
  }
}
