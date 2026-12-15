import 'dart:async';

import 'package:flutter/material.dart';

/// Widget chuyên biệt cách ly bộ đếm ngược thời gian,
/// chỉ vẽ lại phần widget builder khi giây thay đổi, tránh làm rebuild toàn bộ màn hình cha.
class OrderCountdown extends StatefulWidget {
  final DateTime deadline;
  final Widget Function(BuildContext, Duration) builder;
  final VoidCallback? onExpired;
  final DateTime Function() now;

  const OrderCountdown({
    super.key,
    required this.deadline,
    required this.builder,
    this.onExpired,
    this.now = DateTime.now,
  });

  @override
  State<OrderCountdown> createState() => _OrderCountdownState();
}

class _OrderCountdownState extends State<OrderCountdown>
    with WidgetsBindingObserver {
  Timer? _timer;
  late Duration _remaining;
  bool _notifiedExpired = false;
  bool _foreground = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _remaining = _timeLeft();
    _syncTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (_tickerEnabled != enabled) {
      _tickerEnabled = enabled;
      _syncTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (_foreground != fg) {
      _foreground = fg;
      _syncTimer();
    }
  }

  @override
  void didUpdateWidget(covariant OrderCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline) {
      _notifiedExpired = false;
      _remaining = _timeLeft();
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (_foreground && _tickerEnabled && _remaining > Duration.zero) {
      final next = _timeLeft();
      if (mounted && next.inSeconds != _remaining.inSeconds) {
        setState(() => _remaining = next);
      }
      if (_timer?.isActive != true) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      }
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  Duration _timeLeft() {
    final difference = widget.deadline.difference(widget.now());
    return difference.isNegative ? Duration.zero : difference;
  }

  void _tick() {
    final next = _timeLeft();
    if (next.inSeconds != _remaining.inSeconds ||
        (next == Duration.zero && _remaining != Duration.zero)) {
      setState(() => _remaining = next);
    }
    if (next == Duration.zero && !_notifiedExpired) {
      _notifiedExpired = true;
      _timer?.cancel();
      widget.onExpired?.call();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: widget.builder(context, _remaining));
}
