import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/dio_catalog_repository.dart';
import '../../domain/entities/service_filter_params.dart';
import '../../domain/entities/service_item_entity.dart';
import './catalog_providers.dart';
import './service_filter_provider.dart';

const _catalogCacheTtl = Duration(minutes: 5);

/// Provider lấy toàn bộ danh sách dịch vụ với bộ nhớ đệm TTL 5 phút và tự hủy request khi dispose
final allCatalogServicesProvider =
    FutureProvider.autoDispose<List<ServiceItemEntity>>((ref) async {
      final link = ref.keepAlive();
      Timer? cacheTimer;
      final cancelToken = CancelToken();

      ref.onCancel(() {
        cacheTimer?.cancel();
        cacheTimer = Timer(_catalogCacheTtl, link.close);
      });
      ref.onResume(() {
        cacheTimer?.cancel();
        cacheTimer = null;
      });
      ref.onDispose(() {
        cacheTimer?.cancel();
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('allCatalogServicesProvider disposed');
        }
      });

      final repository = ref.watch(catalogRepositoryProvider);
      if (repository is DioCatalogRepository) {
        return repository.getServices(
          const ServiceFilterParams(),
          cancelToken: cancelToken,
        );
      }
      return repository.getServices(const ServiceFilterParams());
    });

/// Provider lấy danh sách dịch vụ theo bộ lọc server
final servicesListProvider =
    FutureProvider.autoDispose<List<ServiceItemEntity>>((ref) async {
      final cancelToken = CancelToken();
      ref.onDispose(() {
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('servicesListProvider disposed');
        }
      });
      final repository = ref.watch(catalogRepositoryProvider);
      final filter = ref.watch(serviceFilterProvider);
      if (repository is DioCatalogRepository) {
        return repository.getServices(filter, cancelToken: cancelToken);
      }
      return repository.getServices(filter);
    });
