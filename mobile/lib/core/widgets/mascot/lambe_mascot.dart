import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_colors.dart';

/// Linh vật Lambe phiên bản 2D vector animation (theo thiết kế SVG 200x200).
///
/// Dùng 1 [AnimationController] (chu kỳ 36s = BCNN của 3.0s, 4.5s, 2.4s để mọi
/// hiệu ứng lặp liền mạch) kết hợp [RepaintBoundary] và `CustomPainter(repaint:)`
/// nên không rebuild widget tree mỗi frame và tự động dừng khi [isPlaying] hoặc
/// [TickerMode] tắt.
class LambeMascot extends StatefulWidget {
  /// Kích thước hiển thị (vuông).
  final double size;

  /// Bật/tắt bóng mềm phía dưới linh vật.
  final bool showShadow;

  /// Bật/tắt ngôi sao lấp lánh góc trên phải.
  final bool showSparkles;

  /// Bật/tắt chạy hoạt ảnh (tạm dừng khi bị che hoặc ngoài viewport).
  final bool isPlaying;

  /// Callback khi người dùng chạm vào linh vật.
  final VoidCallback? onTap;

  const LambeMascot({
    super.key,
    this.size = 120.0,
    this.showShadow = true,
    this.showSparkles = true,
    this.isPlaying = true,
    this.onTap,
  });

  @override
  State<LambeMascot> createState() => _LambeMascotState();
}

class _LambeMascotState extends State<LambeMascot>
    with SingleTickerProviderStateMixin {
  static const _cycleDuration = Duration(seconds: 36);
  static const _burstDuration = Duration(milliseconds: 2800);
  static const _restDuration = Duration(seconds: 6);

  late final AnimationController _controller;
  Timer? _scheduleTimer;
  bool _tickerEnabled = true;
  bool _inRestPhase = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _cycleDuration);
    if (widget.isPlaying) {
      _startBurst();
    }
  }

  void _startBurst() {
    _scheduleTimer?.cancel();
    if (!widget.isPlaying || !_tickerEnabled) return;
    _inRestPhase = false;
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
    _scheduleTimer = Timer(_burstDuration, _enterRest);
  }

  void _enterRest() {
    _scheduleTimer?.cancel();
    if (!mounted) return;
    _inRestPhase = true;
    if (_controller.isAnimating) {
      _controller.stop(canceled: false);
    }
    if (widget.isPlaying && _tickerEnabled) {
      _scheduleTimer = Timer(_restDuration, _startBurst);
    }
  }

  void _syncPlayback() {
    final shouldPlay = widget.isPlaying && _tickerEnabled;
    if (!shouldPlay) {
      _scheduleTimer?.cancel();
      _inRestPhase = false;
      if (_controller.isAnimating) {
        _controller.stop(canceled: false);
      }
      return;
    }
    if (!_controller.isAnimating && !_inRestPhase) {
      _startBurst();
    } else if (_inRestPhase && (_scheduleTimer == null || !_scheduleTimer!.isActive)) {
      _scheduleTimer = Timer(_restDuration, _startBurst);
    }
  }

  void _handleTap() {
    if (widget.isPlaying && _tickerEnabled) {
      _startBurst();
    }
    widget.onTap?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled != _tickerEnabled) {
      _tickerEnabled = enabled;
      _syncPlayback();
    }
  }

  @override
  void didUpdateWidget(covariant LambeMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _LambeMascotPainter(
            animation: _controller,
            showShadow: widget.showShadow,
            showSparkles: widget.showSparkles,
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: content,
      );
    }

    return content;
  }
}

class _LambeMascotPainter extends CustomPainter {
  final Animation<double> animation;
  final bool showShadow;
  final bool showSparkles;

  _LambeMascotPainter({
    required this.animation,
    required this.showShadow,
    required this.showSparkles,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 200.0;
    final dx = (size.width - 200.0 * scale) / 2.0;
    final dy = (size.height - 200.0 * scale) / 2.0;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    final t = animation.value * 36.0;

    // 1. floatHead & shadowPulse & ear wiggle (3.0s ease-in-out)
    final floatEase = _easeInOutWave(t, 3.0);
    final headOffsetY = -6.0 * floatEase;
    final shadowScaleX = 1.0 - 0.14 * floatEase;
    final shadowOpacity = 0.16 - 0.08 * floatEase;
    final earAngleRad = (6.0 * math.pi / 180.0) * floatEase;

    // 2. blinkEyes (4.5s)
    final eyeScaleY = _blinkScaleY(t);

    // 3. twinkle (2.4s ease-in-out)
    final twinkleEase = _easeInOutWave(t, 2.4);

    if (showShadow) {
      _drawShadow(canvas, shadowScaleX, shadowOpacity);
    }

    // Mascot body group (floatHead)
    canvas.save();
    canvas.translate(0, headOffsetY);

    _drawLeftEar(canvas, -earAngleRad);
    _drawRightEar(canvas, earAngleRad);
    _drawHead(canvas);
    _drawVisor(canvas);
    _drawEyes(canvas, eyeScaleY);
    _drawCheeksAndSmile(canvas);

    if (showSparkles) {
      _drawSparkle(canvas, twinkleEase);
    }

    canvas.restore();
    canvas.restore();
  }

  /// Sóng 0 -> 1 -> 0 dạng ease-in-out tương ứng `0%, 100% -> 50%`.
  static double _easeInOutWave(double tSeconds, double periodSeconds) {
    final phase = (tSeconds % periodSeconds) / periodSeconds;
    return 0.5 - 0.5 * math.cos(2.0 * math.pi * phase);
  }

  /// Chớp mắt tại mốc 44%-48% và 94%-98% trong chu kỳ 4.5s.
  static double _blinkScaleY(double tSeconds) {
    final p = (tSeconds % 4.5) / 4.5;
    if (p >= 0.44 && p <= 0.48) {
      final local = (p - 0.44) / 0.04; // 0..1
      final dip = 1.0 - (2.0 * local - 1.0).abs(); // 0 -> 1 -> 0
      return 1.0 - 0.9 * Curves.easeInOut.transform(dip);
    }
    if (p >= 0.94 && p <= 0.98) {
      final local = (p - 0.94) / 0.04;
      final dip = 1.0 - (2.0 * local - 1.0).abs();
      return 1.0 - 0.9 * Curves.easeInOut.transform(dip);
    }
    return 1.0;
  }

  void _drawShadow(Canvas canvas, double scaleX, double opacity) {
    canvas.save();
    canvas.translate(100, 168);
    canvas.scale(scaleX, 1.0);
    canvas.translate(-100, -168);

    final paint = Paint()
      ..color = AppColors.primaryContainer.withValues(alpha: opacity)
      ..style = PaintingStyle.fill;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(100, 168), width: 72, height: 10),
      paint,
    );
    canvas.restore();
  }

  void _drawLeftEar(Canvas canvas, double angleRad) {
    canvas.save();
    canvas.translate(50, 106);
    canvas.rotate(angleRad);
    canvas.translate(-50, -106);

    final topPath = Path()
      ..moveTo(50, 96)
      ..cubicTo(32, 82, 22, 92, 34, 108)
      ..cubicTo(40, 116, 50, 114, 54, 106)
      ..close();
    final topPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.onPrimary, AppColors.categoryIconBg],
      ).createShader(topPath.getBounds());
    canvas.drawPath(topPath, topPaint);

    final bottomPath = Path()
      ..moveTo(48, 106)
      ..cubicTo(34, 108, 30, 120, 42, 124)
      ..cubicTo(50, 126, 56, 118, 56, 112)
      ..close();
    canvas.drawPath(
      bottomPath,
      Paint()..color = AppColors.primaryFixed.withValues(alpha: 0.95),
    );
    canvas.restore();
  }

  void _drawRightEar(Canvas canvas, double angleRad) {
    canvas.save();
    canvas.translate(150, 106);
    canvas.rotate(angleRad);
    canvas.translate(-150, -106);

    final topPath = Path()
      ..moveTo(150, 96)
      ..cubicTo(168, 82, 178, 92, 166, 108)
      ..cubicTo(160, 116, 150, 114, 146, 106)
      ..close();
    final topPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.onPrimary, AppColors.categoryIconBg],
      ).createShader(topPath.getBounds());
    canvas.drawPath(topPath, topPaint);

    final bottomPath = Path()
      ..moveTo(152, 106)
      ..cubicTo(166, 108, 170, 120, 158, 124)
      ..cubicTo(150, 126, 144, 118, 144, 112)
      ..close();
    canvas.drawPath(
      bottomPath,
      Paint()..color = AppColors.primaryFixed.withValues(alpha: 0.95),
    );
    canvas.restore();
  }

  void _drawHead(Canvas canvas) {
    const headRect = Rect.fromLTWH(48, 54, 104, 96);
    final headPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.6, -0.8),
        end: Alignment(0.6, 0.8),
        stops: [0.0, 0.5, 1.0],
        colors: [
          Color(0xFF5EEAD4),
          Color(0xFF14B8A6),
          AppColors.primaryContainer,
        ],
      ).createShader(headRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect, const Radius.circular(48)),
      headPaint,
    );

    // Subtle top gloss
    final glossPath = Path()
      ..moveTo(68, 66)
      ..cubicTo(82, 59, 118, 59, 132, 66);
    final glossPaint = Paint()
      ..color = AppColors.onPrimary.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(glossPath, glossPaint);
  }

  void _drawVisor(Canvas canvas) {
    const visorRect = Rect.fromLTWH(60, 74, 80, 58);
    final visorPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.primaryContainer, AppColors.primary],
      ).createShader(visorRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(visorRect, const Radius.circular(28)),
      visorPaint,
    );
  }

  void _drawEyes(Canvas canvas, double scaleY) {
    canvas.save();
    canvas.translate(100, 100);
    canvas.scale(1.0, scaleY);
    canvas.translate(-100, -100);

    final whitePaint = Paint()..color = AppColors.onPrimary;
    final mintHighlight = Paint()..color = AppColors.primaryFixed;
    final smallGlint = Paint()
      ..color = AppColors.onPrimary.withValues(alpha: 0.95);

    // Left Eye
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(80, 100), width: 15, height: 18),
      whitePaint,
    );
    canvas.drawCircle(const Offset(78, 96.5), 2.8, mintHighlight);
    canvas.drawCircle(const Offset(82.5, 103), 1.2, smallGlint);

    // Right Eye
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(120, 100), width: 15, height: 18),
      whitePaint,
    );
    canvas.drawCircle(const Offset(118, 96.5), 2.8, mintHighlight);
    canvas.drawCircle(const Offset(122.5, 103), 1.2, smallGlint);

    canvas.restore();
  }

  void _drawCheeksAndSmile(Canvas canvas) {
    final cheekPaint = Paint()
      ..color = AppColors.primaryFixed.withValues(alpha: 0.60);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(70, 112), width: 10, height: 5.6),
      cheekPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(130, 112), width: 10, height: 5.6),
      cheekPaint,
    );

    final smilePath = Path()
      ..moveTo(93, 113)
      ..quadraticBezierTo(100, 119, 107, 113);
    final smilePaint = Paint()
      ..color = AppColors.onPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(smilePath, smilePaint);
  }

  void _drawSparkle(Canvas canvas, double twinkleEase) {
    final scale = 1.0 + 0.25 * twinkleEase;
    final angleRad = (15.0 * math.pi / 180.0) * twinkleEase;
    final opacity = 0.9 + 0.1 * twinkleEase;

    canvas.save();
    canvas.translate(148, 65);
    canvas.rotate(angleRad);
    canvas.scale(scale, scale);
    canvas.translate(-148, -65);

    final sparklePath = Path()
      ..moveTo(148, 58)
      ..lineTo(150, 63)
      ..lineTo(155, 65)
      ..lineTo(150, 67)
      ..lineTo(148, 72)
      ..lineTo(146, 67)
      ..lineTo(141, 65)
      ..lineTo(146, 63)
      ..close();
    canvas.drawPath(
      sparklePath,
      Paint()..color = const Color(0xFF2DD4BF).withValues(alpha: opacity),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LambeMascotPainter oldDelegate) {
    return oldDelegate.showShadow != showShadow ||
        oldDelegate.showSparkles != showSparkles;
  }
}
