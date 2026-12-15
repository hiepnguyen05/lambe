import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';

import '../application/auth_notifier.dart';
import '../data/datasources/dio_auth_remote_datasource.dart';
import '../data/datasources/firebase_auth_identity_datasource.dart';
import '../data/repositories/auth_repository_impl.dart';
import '../domain/entities/user_entity.dart';
import '../domain/repositories/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dio = ref.watch(dioProvider);
  final storage = ref.watch(secureStorageProvider);
  return AuthRepositoryImpl(
    DioAuthRemoteDataSource(dio),
    FirebaseAuthIdentityDataSource(),
    storage,
    ref.watch(pushDeviceServiceProvider),
  );
});

final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AsyncValue<UserEntity?>>((ref) {
      return AuthNotifier(ref.watch(authRepositoryProvider));
    });
