import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class FavoriteProvidersStore {
  final FlutterSecureStorage storage;

  const FavoriteProvidersStore(this.storage);

  String _key(String? userId) =>
      'favorite_providers_${(userId != null && userId.isNotEmpty) ? userId : 'guest'}';

  Future<Set<String>> read(String? userId) async {
    final saved = await storage.read(key: _key(userId));
    if (saved == null || saved.isEmpty) return {};
    final decoded = jsonDecode(saved);
    if (decoded is! List) return {};
    return decoded
        .whereType<String>()
        .where((id) => id.trim().isNotEmpty)
        .toSet();
  }

  Future<void> write(String? userId, Set<String> providerIds) => storage.write(
    key: _key(userId),
    value: jsonEncode(providerIds.toList()),
  );
}
