import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../../domain/entities/service_item_entity.dart';

const int kMaxSelectedServices = 10;

enum ServiceSelectionOutcome {
  added,
  removed,
  categoryConflict,
  maxLimitReached,
}

class SelectedServicesNotifier extends StateNotifier<List<ServiceItemEntity>> {
  SelectedServicesNotifier() : super(const []);

  String? get activeCategoryKey =>
      state.isEmpty ? null : _categoryKey(state.first);

  String? get activeCategoryName =>
      state.isEmpty ? null : state.first.category.name;

  static String _categoryKey(ServiceItemEntity service) {
    final id = service.category.id.trim();
    if (id.isNotEmpty) return id;
    return service.category.slug.trim();
  }

  bool isSameCategory(ServiceItemEntity service) {
    if (state.isEmpty) return true;
    return _categoryKey(state.first) == _categoryKey(service);
  }

  bool isSelected(ServiceItemEntity service) {
    return state.any((s) => s.id == service.id);
  }

  bool isSelectedById(String serviceId) {
    return state.any((s) => s.id == serviceId);
  }

  ServiceSelectionOutcome toggle(ServiceItemEntity service) {
    if (isSelected(service)) {
      state = state.where((s) => s.id != service.id).toList();
      return ServiceSelectionOutcome.removed;
    }
    if (!isSameCategory(service)) {
      return ServiceSelectionOutcome.categoryConflict;
    }
    if (state.length >= kMaxSelectedServices) {
      return ServiceSelectionOutcome.maxLimitReached;
    }
    state = [...state, service];
    return ServiceSelectionOutcome.added;
  }

  void replaceWith(ServiceItemEntity service) {
    state = [service];
  }

  void select(ServiceItemEntity service) {
    if (isSelected(service)) return;
    if (!isSameCategory(service)) {
      state = [service];
      return;
    }
    if (state.length >= kMaxSelectedServices) return;
    state = [...state, service];
  }

  void deselect(ServiceItemEntity service) {
    state = state.where((s) => s.id != service.id).toList();
  }

  void deselectById(String serviceId) {
    state = state.where((s) => s.id != serviceId).toList();
  }

  void clear() {
    state = const [];
  }
}

final selectedServicesProvider =
    StateNotifierProvider<SelectedServicesNotifier, List<ServiceItemEntity>>((
      ref,
    ) {
      ref.watch(authNotifierProvider.select((s) => s.valueOrNull?.id));
      return SelectedServicesNotifier();
    });

final totalSelectedPriceProvider = Provider<int>((ref) {
  final selected = ref.watch(selectedServicesProvider);
  return selected.fold<int>(0, (sum, item) => sum + item.minPriceAmount);
});

final totalSelectedDurationProvider = Provider<int>((ref) {
  final selected = ref.watch(selectedServicesProvider);
  return selected.fold<int>(
    0,
    (sum, item) =>
        sum + (item.defaultDurationMinutes > 0 ? item.defaultDurationMinutes : 45),
  );
});

final selectedServicesCountProvider = Provider<int>((ref) {
  final selected = ref.watch(selectedServicesProvider);
  return selected.length;
});
