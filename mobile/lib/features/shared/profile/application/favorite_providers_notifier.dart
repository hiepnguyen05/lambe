import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/favorite_providers_store.dart';

class FavoriteProvidersNotifier extends StateNotifier<Set<String>> {
  final FavoriteProvidersStore? store;
  final String? userId;
  int _revision = 0;
  Future<void> _writeQueue = Future.value();

  FavoriteProvidersNotifier({this.store, this.userId}) : super(const {}) {
    _restore();
  }

  Future<void> _restore() async {
    final localStore = store;
    if (localStore == null) return;
    final revision = _revision;
    try {
      final saved = await localStore.read(userId);
      if (mounted && revision == _revision) {
        state = saved;
      }
    } catch (_) {
      // Unavailable local storage should not block profile viewing.
    }
  }

  bool toggle(String providerId) {
    final trimmed = providerId.trim();
    if (trimmed.isEmpty) return false;

    final updated = Set<String>.from(state);
    final isNowFavorite = !updated.contains(trimmed);
    if (isNowFavorite) {
      updated.add(trimmed);
    } else {
      updated.remove(trimmed);
    }
    state = updated;
    _save();
    return isNowFavorite;
  }

  void _save() {
    _revision++;
    final localStore = store;
    if (localStore == null) return;
    final snapshot = Set<String>.from(state);
    _writeQueue = _writeQueue
        .then((_) => localStore.write(userId, snapshot))
        .catchError((Object _) {
          debugPrint('Favorite providers could not be saved.');
        });
  }
}
