import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../application/provider_wallet_notifier.dart';
import '../application/provider_wallet_state.dart';
import '../data/repositories/dio_provider_wallet_repository.dart';
import '../domain/repositories/provider_wallet_repository.dart';

final providerWalletRepositoryProvider = Provider<ProviderWalletRepository>(
  (ref) => DioProviderWalletRepository(ref.watch(dioProvider)),
);

final providerWalletNotifierProvider =
    StateNotifierProvider<
      ProviderWalletNotifier,
      ProviderWalletState
    >((ref) {
      final userId = ref.watch(
        authNotifierProvider.select((s) => s.valueOrNull?.id),
      );
      final repository = ref.watch(providerWalletRepositoryProvider);
      return ProviderWalletNotifier(repository, autoLoad: userId != null);
    });
