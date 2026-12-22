import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../application/provider_wallet_notifier.dart';
import '../application/provider_wallet_state.dart';
import '../data/repositories/dio_provider_wallet_repository.dart';
import '../domain/entities/topup_response_entity.dart';
import '../domain/entities/wallet_incident_entity.dart';
import '../domain/repositories/provider_wallet_repository.dart';

final providerWalletRepositoryProvider = Provider<ProviderWalletRepository>(
  (ref) => DioProviderWalletRepository(ref.watch(dioProvider)),
);

final providerTopUpHistoryProvider =
    FutureProvider.autoDispose<List<TopUpResponseEntity>>((ref) {
      final userId = ref.watch(
        authNotifierProvider.select((s) => s.valueOrNull?.id),
      );
      return userId == null
          ? Future.value(<TopUpResponseEntity>[])
          : ref.watch(providerWalletRepositoryProvider).getTopUps();
    });

final providerWalletIncidentsProvider =
    FutureProvider.autoDispose<List<WalletIncidentEntity>>((ref) {
      final userId = ref.watch(
        authNotifierProvider.select((s) => s.valueOrNull?.id),
      );
      return userId == null
          ? Future.value(<WalletIncidentEntity>[])
          : ref.watch(providerWalletRepositoryProvider).getIncidents();
    });

final providerWalletNotifierProvider =
    StateNotifierProvider<ProviderWalletNotifier, ProviderWalletState>((ref) {
      final userId = ref.watch(
        authNotifierProvider.select((s) => s.valueOrNull?.id),
      );
      final repository = ref.watch(providerWalletRepositoryProvider);
      return ProviderWalletNotifier(repository, autoLoad: userId != null);
    });
