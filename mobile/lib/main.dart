import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/bootstrap/firebase_bootstrap.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
  PaintingBinding.instance.imageCache
    ..maximumSize = 250
    ..maximumSizeBytes = 50 << 20;
  ApiEndpoints.validateForRelease();
  initVietnameseDateFormatting();

  // Start Firebase initialization in parallel so Flutter paints the first splash frame immediately.
  startFirebaseInitialization();

  runApp(const ProviderScope(child: LambeApp()));
}
