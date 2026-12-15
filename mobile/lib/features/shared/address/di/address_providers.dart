import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../application/address_notifier.dart';
import '../data/repositories/dio_address_repository.dart';
import '../domain/entities/address_entity.dart';
import '../domain/repositories/address_repository.dart';

final addressRepositoryProvider = Provider<AddressRepository>((ref) {
  return DioAddressRepository(ref.watch(dioProvider));
});

final addressNotifierProvider =
    StateNotifierProvider<AddressNotifier, AsyncValue<List<AddressEntity>>>((
      ref,
    ) {
      final userId = ref.watch(
        authNotifierProvider.select((s) => s.valueOrNull?.id),
      );
      return AddressNotifier(
        ref.watch(addressRepositoryProvider),
        autoLoad: userId != null,
      );
    });
