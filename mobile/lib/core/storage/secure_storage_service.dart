import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile/core/utils/uuid_utils.dart';

final flutterSecureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
});

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(ref.watch(flutterSecureStorageProvider));
});

class SecureStorageService {
  final FlutterSecureStorage _storage;

  SecureStorageService(this._storage);

  int _cacheEpoch = 0;
  int _clearEpoch = 0;
  String? _cachedAccessToken;
  bool _hasCachedAccessToken = false;
  String? _cachedRefreshToken;
  bool _hasCachedRefreshToken = false;
  String? _cachedUserId;
  bool _hasCachedUserId = false;
  List<String>? _cachedRoles;
  final Map<String, String?> _cachedAppModes = {};

  void _resetMemoryCache() {
    _cacheEpoch++;
    _clearEpoch++;
    _cachedAccessToken = null;
    _hasCachedAccessToken = false;
    _cachedRefreshToken = null;
    _hasCachedRefreshToken = false;
    _cachedUserId = null;
    _hasCachedUserId = false;
    _cachedRoles = null;
    _cachedAppModes.clear();
  }

  static const String _keyAccessToken = 'access_token';
  static const String _keyRefreshToken = 'refresh_token';
  static const String _keyUserId = 'user_id';
  static const String _keyPhone = 'user_phone';
  static const String _keyRoles = 'user_roles';
  static const String _keyInstallationId = 'push_installation_id';
  static const String _keyPushPermissionExplained = 'push_permission_explained';
  static const String _keyPushDeviceRecordId = 'push_device_record_id';

  Future<void> saveAccessToken(String token) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await _storage.write(key: _keyAccessToken, value: token);
    if (clearEpoch == _clearEpoch) {
      _cachedAccessToken = token;
      _hasCachedAccessToken = true;
    }
  }

  Future<String?> getAccessToken() async {
    if (_hasCachedAccessToken) return _cachedAccessToken;
    final epoch = _cacheEpoch;
    final token = await _storage.read(key: _keyAccessToken);
    if (epoch == _cacheEpoch) {
      _cachedAccessToken = token;
      _hasCachedAccessToken = true;
    }
    return token;
  }

  Future<void> saveRefreshToken(String token) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await _storage.write(key: _keyRefreshToken, value: token);
    if (clearEpoch == _clearEpoch) {
      _cachedRefreshToken = token;
      _hasCachedRefreshToken = true;
    }
  }

  Future<String?> getRefreshToken() async {
    if (_hasCachedRefreshToken) return _cachedRefreshToken;
    final epoch = _cacheEpoch;
    final token = await _storage.read(key: _keyRefreshToken);
    if (epoch == _cacheEpoch) {
      _cachedRefreshToken = token;
      _hasCachedRefreshToken = true;
    }
    return token;
  }

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await Future.wait([
      saveAccessToken(accessToken),
      if (refreshToken != null && refreshToken.isNotEmpty)
        saveRefreshToken(refreshToken),
    ]);
  }

  Future<void> saveUserSession({
    required String userId,
    required String phone,
    List<String>? roles,
  }) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await Future.wait([
      _storage.write(key: _keyUserId, value: userId),
      _storage.write(key: _keyPhone, value: phone),
      if (roles != null)
        _storage.write(key: _keyRoles, value: roles.join(',')),
    ]);
    if (clearEpoch == _clearEpoch) {
      _cachedUserId = userId;
      _hasCachedUserId = true;
      if (roles != null) {
        _cachedRoles = List<String>.unmodifiable(roles);
      }
    }
  }

  Future<void> saveUserRoles(List<String> roles) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await _storage.write(key: _keyRoles, value: roles.join(','));
    if (clearEpoch == _clearEpoch) {
      _cachedRoles = List<String>.unmodifiable(roles);
    }
  }

  Future<List<String>> getUserRoles() async {
    if (_cachedRoles != null) return _cachedRoles!;
    final epoch = _cacheEpoch;
    final raw = await _storage.read(key: _keyRoles);
    final parsed = (raw == null || raw.trim().isEmpty)
        ? const <String>[]
        : List<String>.unmodifiable(
            raw.split(',').map((r) => r.trim()).where((r) => r.isNotEmpty),
          );
    if (epoch == _cacheEpoch) {
      _cachedRoles = parsed;
    }
    return parsed;
  }

  Future<String?> getUserId() async {
    if (_hasCachedUserId) return _cachedUserId;
    final epoch = _cacheEpoch;
    final userId = await _storage.read(key: _keyUserId);
    if (epoch == _cacheEpoch) {
      _cachedUserId = userId;
      _hasCachedUserId = true;
    }
    return userId;
  }

  Future<String?> getPhone() => _storage.read(key: _keyPhone);

  // Scoped to the account; clearAll also removes these session preferences.
  Future<String?> getAppMode(String userId) async {
    if (_cachedAppModes.containsKey(userId)) return _cachedAppModes[userId];
    final epoch = _cacheEpoch;
    final mode = await _storage.read(key: 'app_mode_$userId');
    if (epoch == _cacheEpoch) {
      _cachedAppModes[userId] = mode;
    }
    return mode;
  }

  Future<void> saveAppMode(String userId, String mode) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await _storage.write(key: 'app_mode_$userId', value: mode);
    if (clearEpoch == _clearEpoch) {
      _cachedAppModes[userId] = mode;
    }
  }

  Future<void> deleteAppMode(String userId) async {
    _cacheEpoch++;
    final clearEpoch = _clearEpoch;
    await _storage.delete(key: 'app_mode_$userId');
    if (clearEpoch == _clearEpoch) {
      _cachedAppModes.remove(userId);
    }
  }

  Future<void> clearAll() async {
    _resetMemoryCache();

    final results = await Future.wait([
      _storage.read(key: _keyInstallationId),
      _storage.read(key: _keyPushPermissionExplained),
    ]);
    final installationId = results[0];
    final pushPermissionExplained = results[1];
    await _storage.deleteAll();
    _resetMemoryCache();
    if (installationId != null) {
      await _storage.write(key: _keyInstallationId, value: installationId);
    }
    if (pushPermissionExplained != null) {
      await _storage.write(
        key: _keyPushPermissionExplained,
        value: pushPermissionExplained,
      );
    }
  }

  Future<String> getInstallationId() async {
    final existing = await _storage.read(key: _keyInstallationId);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = UuidUtils.generateV4();
    await _storage.write(key: _keyInstallationId, value: created);
    return created;
  }

  Future<bool> wasPushPermissionExplained() async =>
      await _storage.read(key: _keyPushPermissionExplained) == 'true';

  Future<void> markPushPermissionExplained() =>
      _storage.write(key: _keyPushPermissionExplained, value: 'true');

  Future<void> savePushDeviceRecordId(String id) =>
      _storage.write(key: _keyPushDeviceRecordId, value: id);

  Future<String?> getPushDeviceRecordId() =>
      _storage.read(key: _keyPushDeviceRecordId);

  Future<void> deletePushDeviceRecordId() =>
      _storage.delete(key: _keyPushDeviceRecordId);
}
