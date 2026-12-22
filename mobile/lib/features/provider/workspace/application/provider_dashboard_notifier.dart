import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/network/network_exceptions.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../domain/entities/provider_dashboard_entity.dart';
import '../di/provider_workspace_providers.dart';

class ProviderDashboardNotifier extends AsyncNotifier<ProviderDashboardEntity> {
  int _generation = 0;
  bool _disposed = false, _changing = false;
  CancelToken _cancel = CancelToken();
  bool _current(int generation) => !_disposed && generation == _generation;
  @override
  Future<ProviderDashboardEntity> build() async {
    final generation = ++_generation;
    _disposed = false;
    _changing = false;
    _cancel = CancelToken();
    final cancel = _cancel;
    ref.onDispose(() {
      _disposed = true;
      cancel.cancel();
    });
    final userId = ref.watch(
      authNotifierProvider.select((auth) => auth.valueOrNull?.id),
    );
    if (userId == null && ref.read(authNotifierProvider) is AsyncData) {
      return const ProviderDashboardEntity();
    }
    final repository = ref.watch(providerDashboardRepositoryProvider);
    final locations = ref.watch(providerLocationCoordinatorProvider.notifier);
    ref.listen(
      providerLocationCoordinatorProvider.select(
        (v) => (v.online, v.availabilityKnown),
      ),
      (_, next) {
        final previous = state.valueOrNull;
        if (_current(generation) && previous != null && !_changing) {
          state = AsyncData(
            previous.copyWith(isOnline: next.$1, availabilityVerified: next.$2),
          );
        }
      },
    );
    final values = await Future.wait<Object>([
      repository.getAvailability(cancelToken: cancel),
      repository.getSetupRadius(cancelToken: cancel),
    ]);
    if (!_current(generation)) throw StateError('Phiên đối tác đã thay đổi.');
    await locations.confirmedOnline(values[0] as bool);
    return ProviderDashboardEntity(
      isOnline: values[0] as bool,
      availabilityVerified: true,
      serviceRadius: values[1] as int,
    );
  }

  Future<String?> toggleOnlineStatus(
    bool online, {
    Future<bool> Function()? confirmLocation,
  }) async {
    final previous = state.valueOrNull;
    if (previous == null || _changing || _disposed) return null;
    final generation = _generation, token = _cancel;
    final locations = ref.read(providerLocationCoordinatorProvider);
    final repository = ref.read(providerDashboardRepositoryProvider);
    _changing = true;
    state = AsyncData(previous.copyWith(isUpdating: true));
    var writeStarted = false;
    try {
      if (online) {
        final blocker = await repository.getReceivingBlocker(
          cancelToken: token,
        );
        if (!_current(generation)) return null;
        if (blocker != null) return blocker;
        if (confirmLocation != null && !await confirmLocation()) return null;
        if (!_current(generation)) return null;
        final position = await locations.capture(requestPermission: true);
        if (!_current(generation)) return null;
        writeStarted = true;
        await repository.goOnline((
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyMeters: position.accuracy,
          capturedAt: position.timestamp,
          sequence: position.timestamp.millisecondsSinceEpoch,
        ), cancelToken: token);
        if (!_current(generation)) return null;
        // Finish preparing the background location session before presenting
        // the toggle as ready. Otherwise a user may close the task immediately.
        await locations.confirmedOnline(true, seed: position);
        if (!_current(generation)) return null;
        state = AsyncData(
          (state.valueOrNull ?? previous).copyWith(
            isOnline: true,
            availabilityVerified: locations.availabilityKnown,
            isUpdating: false,
          ),
        );
      } else {
        writeStarted = true;
        await repository.goOffline(cancelToken: token);
        if (!_current(generation)) return null;
        state = AsyncData(
          (state.valueOrNull ?? previous).copyWith(
            isOnline: false,
            availabilityVerified: true,
            isUpdating: false,
          ),
        );
        await locations.confirmedOnline(false);
      }
      return null;
    } catch (error) {
      if (!_current(generation)) return null;
      if (!writeStarted) return _message(error);
      if (online && _isReceivingRejection(error)) {
        // The online endpoint closes the session before returning a blocker.
        unawaited(locations.confirmedOnline(false));
        state = AsyncData(
          (state.valueOrNull ?? previous).copyWith(
            isOnline: false,
            availabilityVerified: true,
          ),
        );
        return _message(error);
      }
      // A failed write is not proof of either online/offline. Read the server again.
      await locations.reconcileAvailability();
      if (_current(generation)) {
        state = AsyncData(
          (state.valueOrNull ?? previous).copyWith(
            isOnline: locations.online,
            availabilityVerified: locations.availabilityKnown,
            isUpdating: false,
          ),
        );
      }
      return _message(error);
    } finally {
      if (_current(generation)) {
        _changing = false;
        final current = state.valueOrNull;
        if (current?.isUpdating == true) {
          state = AsyncData(current!.copyWith(isUpdating: false));
        }
      }
    }
  }

  bool _isReceivingRejection(Object error) {
    if (error is! DioException) return false;
    final response = error.response;
    final data = response?.data;
    return const {400, 403, 409}.contains(response?.statusCode) &&
        data is Map &&
        const {
          'PROVIDER_SAFETY_HOLD',
          'PROVIDER_SUSPENDED',
          'PROVIDER_SETUP_INCOMPLETE',
          'PROVIDER_WORKING_HOURS_REQUIRED',
          'PROVIDER_ACTIVE_SERVICE_REQUIRED',
          'PROVIDER_WALLET_BALANCE_TOO_LOW',
        }.contains(data['code']);
  }

  Future<void> refreshAvailability() async {
    if (_disposed || _changing) return;
    await ref.read(providerLocationCoordinatorProvider).reconcileAvailability();
  }

  Future<String?> setRadius(int radius) async {
    final previous = state.valueOrNull;
    if (previous == null || _disposed) return null;
    final generation = _generation;
    state = AsyncData(previous.copyWith(serviceRadius: radius));
    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .updateSetupRadius(radius, cancelToken: _cancel);
      return null;
    } catch (error) {
      if (_current(generation)) {
        state = AsyncData(
          (state.valueOrNull ?? previous).copyWith(
            serviceRadius: previous.serviceRadius,
          ),
        );
      }
      return _message(error);
    }
  }

  String _message(Object error) {
    if (error is StateError) return error.message.toString();
    if (error is TimeoutException) {
      return 'Quá thời gian chờ GPS hoặc kết nối. Vui lòng thử lại.';
    }
    if (error is PlatformException && error.message?.isNotEmpty == true) {
      return error.message!;
    }
    if (error is FormatException && error.message.isNotEmpty) {
      return error.message;
    }
    if (error is DioException) {
      return ExceptionHandler.extractMessage(
        error,
        fallback: 'Chưa xác nhận được thao tác. Kiểm tra kết nối và tải lại trạng thái.',
      );
    }
    return 'Chưa xác nhận được thao tác. Kiểm tra kết nối và tải lại trạng thái.';
  }
}
