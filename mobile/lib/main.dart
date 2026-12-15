import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/firebase_options.dart';
import 'package:mobile/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
  PaintingBinding.instance.imageCache
    ..maximumSize = 250
    ..maximumSizeBytes = 50 << 20;
  ApiEndpoints.validateForRelease();
  initVietnameseDateFormatting();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✅ Firebase initialized successfully.');
  } catch (e) {
    debugPrint('⚠️ Firebase initialization failed: $e');
  }

  runApp(const ProviderScope(child: LambeApp()));
}
