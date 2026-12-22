import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:latlong2/latlong.dart';

/// Đường cong di chuyển mượt liên tục (C¹-continuous):
/// - Trong 85% đầu hành trình: tốc độ đều (tuyến tính) để nối tiếp mượt giữa
///   các gói GPS liên tiếp mà không bị cảm giác "chạy một đoạn lại dừng".
/// - Trong 15% cuối: giảm tốc nhẹ về 0 nếu gói GPS tiếp theo đến chậm.
class SmoothGlideCurve extends Curve {
  static const double _linearEnd = 0.85;
  static const double _slope = 2.0 / (1.0 + _linearEnd);

  const SmoothGlideCurve();

  @override
  double transformInternal(double t) {
    if (t <= _linearEnd) {
      return _slope * t;
    }
    final remaining = 1.0 - t;
    return 1.0 - (_slope / (2.0 * (1.0 - _linearEnd))) * remaining * remaining;
  }
}

/// Nội suy vị trí theo vận tốc dài (arc-length) bám sát đường đi [routePoints].
class MapMotionPath {
  final List<LatLng> points;
  final List<double> _cumulativeMeters;
  final double totalMeters;

  MapMotionPath._(this.points, this._cumulativeMeters, this.totalMeters);

  factory MapMotionPath.between({
    required LatLng start,
    required LatLng end,
    List<LatLng> routePoints = const [],
    double maxSnapDistanceMeters = 120,
  }) {
    final path = _buildPath(
      start: start,
      end: end,
      routePoints: routePoints,
      maxSnapDistanceMeters: maxSnapDistanceMeters,
    );

    final cumulative = <double>[0];
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      total += _approxMeters(path[i - 1], path[i]);
      cumulative.add(total);
    }

    return MapMotionPath._(path, cumulative, total);
  }

  /// Lấy vị trí trên đường đi ứng với tiến độ [t] trong `[0, 1]`.
  LatLng sample(double t) {
    if (points.length <= 1 || totalMeters <= 0) {
      return points.last;
    }
    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0) return points.first;
    if (clamped >= 1) return points.last;

    final target = totalMeters * clamped;
    for (var i = 1; i < _cumulativeMeters.length; i++) {
      final segEnd = _cumulativeMeters[i];
      if (target <= segEnd) {
        final segStart = _cumulativeMeters[i - 1];
        final segLen = segEnd - segStart;
        final localT = segLen <= 0 ? 1.0 : (target - segStart) / segLen;
        final a = points[i - 1];
        final b = points[i];
        return LatLng(
          a.latitude + (b.latitude - a.latitude) * localT,
          a.longitude + (b.longitude - a.longitude) * localT,
        );
      }
    }
    return points.last;
  }

  /// Hướng ngang tại tiến độ [t] (`< 0` khi đi sang trái/tây, `> 0` khi đi sang phải/đông).
  double horizontalDirectionAt(double t) {
    if (points.length <= 1 || totalMeters <= 0) return 0;
    final clamped = t.clamp(0.0, 1.0);
    final target = totalMeters * clamped;
    for (var i = 1; i < _cumulativeMeters.length; i++) {
      if (target <= _cumulativeMeters[i] || i == _cumulativeMeters.length - 1) {
        return points[i].longitude - points[i - 1].longitude;
      }
    }
    return 0;
  }

  static List<LatLng> _buildPath({
    required LatLng start,
    required LatLng end,
    required List<LatLng> routePoints,
    required double maxSnapDistanceMeters,
  }) {
    if (routePoints.length < 2) {
      return [start, end];
    }

    final startProj = _projectOntoPolyline(start, routePoints);
    final endProj = _projectOntoPolyline(end, routePoints);

    final canFollowRoute =
        startProj.distanceMeters <= maxSnapDistanceMeters &&
        endProj.distanceMeters <= maxSnapDistanceMeters &&
        (endProj.segmentIndex > startProj.segmentIndex ||
            (endProj.segmentIndex == startProj.segmentIndex &&
                endProj.segmentT > startProj.segmentT));

    if (!canFollowRoute) {
      return [start, end];
    }

    final path = <LatLng>[start];
    for (var i = startProj.segmentIndex + 1; i <= endProj.segmentIndex; i++) {
      final vertex = routePoints[i];
      if (_approxMeters(path.last, vertex) > 0.5) {
        path.add(vertex);
      }
    }
    if (path.last != end) {
      path.add(end);
    }
    return path.length >= 2 ? path : [start, end];
  }

  static _PolylineProjection _projectOntoPolyline(
    LatLng point,
    List<LatLng> polyline,
  ) {
    var bestSegment = 0;
    var bestT = 0.0;
    var bestDistance = double.infinity;

    for (var i = 0; i < polyline.length - 1; i++) {
      final a = polyline[i];
      final b = polyline[i + 1];
      final proj = _projectOntoSegment(point, a, b);
      if (proj.distanceMeters < bestDistance) {
        bestDistance = proj.distanceMeters;
        bestSegment = i;
        bestT = proj.t;
      }
    }

    return _PolylineProjection(
      segmentIndex: bestSegment,
      segmentT: bestT,
      distanceMeters: bestDistance,
    );
  }

  static ({double t, double distanceMeters}) _projectOntoSegment(
    LatLng p,
    LatLng a,
    LatLng b,
  ) {
    final cosLat = math.cos(p.latitude * math.pi / 180.0);
    final ax = a.longitude * cosLat;
    final ay = a.latitude;
    final bx = b.longitude * cosLat;
    final by = b.latitude;
    final px = p.longitude * cosLat;
    final py = p.latitude;

    final dx = bx - ax;
    final dy = by - ay;
    final lenSq = dx * dx + dy * dy;
    final t = lenSq <= 0
        ? 0.0
        : (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);

    final closest = LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
    return (t: t, distanceMeters: _approxMeters(p, closest));
  }

  static double _approxMeters(LatLng a, LatLng b) {
    const metersPerDegreeLat = 111320.0;
    final avgLatRad = ((a.latitude + b.latitude) * 0.5) * math.pi / 180.0;
    final dLat = (b.latitude - a.latitude) * metersPerDegreeLat;
    final dLng =
        (b.longitude - a.longitude) * metersPerDegreeLat * math.cos(avgLatRad);
    return math.sqrt(dLat * dLat + dLng * dLng);
  }
}

class _PolylineProjection {
  final int segmentIndex;
  final double segmentT;
  final double distanceMeters;

  const _PolylineProjection({
    required this.segmentIndex,
    required this.segmentT,
    required this.distanceMeters,
  });
}

/// Ước lượng thời lượng animation thích ứng theo nhịp cập nhật GPS thực tế
/// (dùng trung bình trượt EMA nhân hệ số 1.15 để gói GPS mới đến ngay trước khi
/// animation cũ dừng hẳn).
class AdaptiveMotionDuration {
  static const int minMs = 1500;
  static const int maxMs = 12000;
  static const int defaultMs = 4500;

  double _emaIntervalMs = defaultMs.toDouble();
  DateTime? _lastUpdateAt;
  bool _hasMeasuredInterval = false;

  Duration nextDuration(DateTime now) {
    final previous = _lastUpdateAt;
    if (previous != null && !now.isAfter(previous)) {
      return _duration;
    }
    _lastUpdateAt = now;

    if (previous != null) {
      final elapsedMs = now.difference(previous).inMilliseconds;
      // Chỉ cập nhật EMA với khoảng thời gian GPS hợp lý (0.5s – 20s)
      if (elapsedMs >= 500 && elapsedMs <= 20000) {
        _emaIntervalMs = _hasMeasuredInterval
            ? 0.5 * elapsedMs + 0.5 * _emaIntervalMs
            : elapsedMs.toDouble();
        _hasMeasuredInterval = true;
      } else if (elapsedMs > 20000) {
        // A GPS outage is not a normal sampling interval.
        _emaIntervalMs = defaultMs.toDouble();
        _hasMeasuredInterval = false;
      }
    }

    return _duration;
  }

  Duration get _duration {
    final targetMs = (_emaIntervalMs * 1.15).round().clamp(minMs, maxMs);
    return Duration(milliseconds: targetMs);
  }

  void reset() {
    _emaIntervalMs = defaultMs.toDouble();
    _lastUpdateAt = null;
    _hasMeasuredInterval = false;
  }
}
