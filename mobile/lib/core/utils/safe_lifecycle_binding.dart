import 'package:flutter/widgets.dart';

/// Attaches [observer] when a [WidgetsBinding] has already been initialized,
/// returning whether the app is currently foreground (`true` in headless tests).
bool tryRegisterLifecycleObserver(WidgetsBindingObserver observer) {
  try {
    final binding = WidgetsBinding.instance;
    binding.addObserver(observer);
    final lifecycle = binding.lifecycleState;
    return lifecycle == null ||
        lifecycle == AppLifecycleState.resumed ||
        lifecycle == AppLifecycleState.inactive;
  } catch (_) {
    return true;
  }
}

void tryUnregisterLifecycleObserver(WidgetsBindingObserver observer) {
  try {
    WidgetsBinding.instance.removeObserver(observer);
  } catch (_) {}
}
