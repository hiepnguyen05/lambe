import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/guidance/application/guidance_controller.dart';
import 'package:mobile/features/shared/guidance/data/guidance_repository.dart';
import 'package:mobile/features/shared/guidance/domain/guidance_progress.dart';

class _Auth extends Fake implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'user-a', roles: ['CUSTOMER']);
}

class _SlowRepository extends GuidanceRepository {
  final remote = Completer<void>();
  Map<String, GuidanceProgress> cached = {};
  _SlowRepository() : super(Dio(), const FlutterSecureStorage());
  @override
  Future<Map<String, GuidanceProgress>> load(
    String userId,
    CancelToken cancel,
  ) async => {};
  @override
  Future<void> cache(
    String userId,
    Map<String, GuidanceProgress> records,
  ) async {
    cached = {...records};
  }

  @override
  Future<GuidanceProgress> saveRemote(
    GuidanceProgress progress,
    CancelToken? cancel,
  ) async {
    await remote.future;
    return progress.synced;
  }
}

void main() {
  test(
    'latest step is cached while an earlier server write is still pending',
    () async {
      final repository = _SlowRepository();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_Auth()),
          guidanceRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(() {
        if (!repository.remote.isCompleted) repository.remote.complete();
      });
      await container.read(authNotifierProvider.notifier).refreshSession();
      await container.read(guidanceProgressProvider.future);
      final controller = container.read(guidanceProgressProvider.notifier);
      controller.save('customer_home', 1, 0, 'STARTED');
      await Future<void>.delayed(Duration.zero);
      controller.save('customer_home', 1, 2, 'COMPLETED');
      await Future<void>.delayed(Duration.zero);
      expect(repository.cached['customer_home']?.stepIndex, 2);
      expect(repository.cached['customer_home']?.status, 'COMPLETED');
      repository.remote.complete();
      await controller.flush();
      expect(repository.cached['customer_home']?.pendingSync, isFalse);
    },
  );
}
