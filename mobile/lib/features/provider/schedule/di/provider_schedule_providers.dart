import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../application/provider_schedule_notifier.dart';
import '../application/provider_schedule_state.dart';
import '../data/repositories/dio_provider_schedule_repository.dart';
import '../domain/repositories/provider_schedule_repository.dart';

final providerScheduleRepositoryProvider = Provider<ProviderScheduleRepository>(
  (ref) => DioProviderScheduleRepository(ref.watch(dioProvider)),
);

final providerScheduleNotifierProvider = StateNotifierProvider.autoDispose<
  ProviderScheduleNotifier,
  ProviderScheduleState
>((ref) {
  final userId = ref.watch(
    authNotifierProvider.select((s) => s.valueOrNull?.id),
  );
  return ProviderScheduleNotifier(
    ref.watch(providerScheduleRepositoryProvider),
    autoLoad: userId != null,
  );
});
