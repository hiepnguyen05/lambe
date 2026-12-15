/// Tracks exponential backoff between transient stream or network retries.
class ReconnectBackoff {
  final Duration initialDelay;
  final Duration maxDelay;
  int _attempt = 0;

  ReconnectBackoff({
    this.initialDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
  });

  int get attempt => _attempt;

  void reset() => _attempt = 0;

  Duration nextDelay() {
    final shift = _attempt.clamp(0, 10);
    _attempt++;
    final ms = (initialDelay.inMilliseconds * (1 << shift)).clamp(
      initialDelay.inMilliseconds,
      maxDelay.inMilliseconds,
    );
    return Duration(milliseconds: ms);
  }
}
