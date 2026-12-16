import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:mobile/firebase_options.dart';

Future<void>? _firebaseInitFuture;

/// Starts Firebase initialization asynchronously without blocking [runApp].
void startFirebaseInitialization() {
  if (Firebase.apps.isNotEmpty || _firebaseInitFuture != null) return;
  _firebaseInitFuture = _initFirebase();
}

/// Awaits an in-flight Firebase initialization if started by [main].
/// Returns immediately in widget tests where Firebase was not started.
Future<void> waitForFirebaseInitialization() async {
  final pending = _firebaseInitFuture;
  if (pending != null) {
    await pending;
  }
}

Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✅ Firebase initialized successfully.');
  } catch (e) {
    debugPrint('⚠️ Firebase initialization failed: $e');
  }
}
