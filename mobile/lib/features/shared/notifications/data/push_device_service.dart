import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';

class PushDeviceService {
  const PushDeviceService(this.dio, this.storage);

  final Dio dio;
  final SecureStorageService storage;

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<AuthorizationStatus> authorizationStatus() async =>
      (await FirebaseMessaging.instance.getNotificationSettings())
          .authorizationStatus;

  Future<bool> register() async {
    if (Firebase.apps.isEmpty || !_isSupportedPlatform) {
      return false;
    }
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        await messaging.getAPNSToken() == null) {
      return false;
    }
    final token = await messaging.getToken();
    if (token == null || token.isEmpty) {
      return false;
    }
    await registerToken(token);
    return true;
  }

  Future<void> registerToken(String token) async {
    if (token.isEmpty || !_isSupportedPlatform) {
      return;
    }
    final response = await dio.put<Map<String, dynamic>>(
      ApiEndpoints.mePushDevices,
      data: {
        'platform': defaultTargetPlatform == TargetPlatform.iOS
            ? 'IOS'
            : 'ANDROID',
        'deviceId': await storage.getInstallationId(),
        'token': token,
        'appVersion': '1.0.0',
      },
    );
    final payload = response.data;
    final data = payload?['data'];
    final recordId = (data is Map ? data['id'] : payload?['id'])?.toString();
    if (recordId != null && recordId.isNotEmpty) {
      await storage.savePushDeviceRecordId(recordId);
    }
  }

  /// Revokes the active server push-device record before session tokens expire.
  Future<void> unregister({bool deleteFcmToken = true}) async {
    final recordId = await storage.getPushDeviceRecordId();
    try {
      final accessToken = await storage.getAccessToken();
      if (recordId != null &&
          recordId.isNotEmpty &&
          accessToken != null &&
          accessToken.isNotEmpty) {
        try {
          await dio
              .delete<void>(ApiEndpoints.mePushDevice(recordId))
              .timeout(const Duration(seconds: 5));
        } catch (error) {
          debugPrint('⚠️ [PushDevice] Revoke failed: $error');
        }
      }
      if (deleteFcmToken && Firebase.apps.isNotEmpty && _isSupportedPlatform) {
        try {
          await FirebaseMessaging.instance.deleteToken().timeout(
            const Duration(seconds: 3),
          );
        } catch (error) {
          debugPrint('⚠️ [PushDevice] Delete FCM token failed: $error');
        }
      }
    } finally {
      await storage.deletePushDeviceRecordId();
    }
  }
}
