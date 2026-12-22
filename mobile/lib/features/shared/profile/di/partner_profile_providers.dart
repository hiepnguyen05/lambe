import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../application/favorite_providers_notifier.dart';
import '../application/partner_profile_notifier.dart';
import '../data/datasources/partner_profile_remote_datasource.dart';
import '../data/repositories/favorite_providers_store.dart';
import '../data/repositories/partner_profile_repository_impl.dart';
import '../domain/entities/partner_profile_entity.dart';
import '../domain/entities/partner_public_profile_entity.dart';
import '../domain/repositories/partner_profile_repository.dart';

final partnerProfileRemoteDataSourceProvider =
    Provider<PartnerProfileRemoteDataSource>((ref) {
      return DioPartnerProfileRemoteDataSource(ref.watch(dioProvider));
    });

final partnerProfileRepositoryProvider = Provider<PartnerProfileRepository>((
  ref,
) {
  return PartnerProfileRepositoryImpl(
    ref.watch(partnerProfileRemoteDataSourceProvider),
  );
});

final partnerProfileNotifierProvider =
    AsyncNotifierProvider<PartnerProfileNotifier, PartnerProfileEntity>(() {
      return PartnerProfileNotifier();
    });

final publicPartnerProfileProvider = FutureProvider.autoDispose
    .family<PartnerPublicProfileEntity, String>((ref, providerId) async {
      final cancelToken = CancelToken();
      ref.onDispose(cancelToken.cancel);
      final repository = ref.watch(partnerProfileRepositoryProvider);
      if (repository is PartnerProfileRepositoryImpl) {
        return repository.getPublicProfileCancellable(providerId, cancelToken);
      }
      return repository.getPublicProfile(providerId);
    });

final favoriteProvidersProvider =
    StateNotifierProvider<FavoriteProvidersNotifier, Set<String>>((ref) {
      final userId = ref.watch(
        authNotifierProvider.select((state) => state.valueOrNull?.id),
      );
      final storage = ref.watch(flutterSecureStorageProvider);
      return FavoriteProvidersNotifier(
        store: FavoriteProvidersStore(storage),
        userId: userId,
      );
    });
