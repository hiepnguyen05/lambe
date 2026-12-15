import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/customer/home/presentation/providers/home_categories_provider.dart';
import 'package:mobile/features/customer/home/presentation/widgets/home_header_app_bar.dart';
import 'package:mobile/features/customer/home/presentation/widgets/home_service_categories_section.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'cust-1', roles: ['CUSTOMER']);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }
}

void main() {
  test('homeCategoriesProvider returns empty list when API returns [] and throws on error (no 8 mock items)', () async {
    final emptyDio = Dio()
      ..httpClientAdapter = _StubAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({'success': true, 'data': []}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
    final emptyContainer = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(emptyDio)],
    );
    addTearDown(emptyContainer.dispose);

    final emptyResult = await emptyContainer.read(
      homeCategoriesProvider.future,
    );
    expect(emptyResult, isEmpty);

    final failingDio = Dio()
      ..httpClientAdapter = _StubAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
    final failContainer = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(failingDio)],
    );
    addTearDown(failContainer.dispose);

    await expectLater(
      failContainer.read(homeCategoriesProvider.future),
      throwsA(isA<DioException>()),
    );
  });

  testWidgets(
    'HomeHeaderAppBar shows location and notification bell without avatar',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
            totalUnreadNotificationsCountProvider.overrideWithValue(2),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  HomeHeaderAppBar(
                    locationName: 'Nhà riêng',
                    addressLine: '123 Nguyễn Trãi, Hà Nội',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nhà riêng'), findsOneWidget);
      expect(find.text('123 Nguyễn Trãi, Hà Nội'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      expect(find.byIcon(Icons.person_rounded), findsNothing);
      expect(find.byType(ClipOval), findsNothing);
    },
  );

  testWidgets(
    'HomeServiceCategoriesSection shows no 8 fake categories while loading, shows error on failure, and renders real data',
    (tester) async {
      final completer = Completer<List<HomeCategoryItem>>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeCategoriesProvider.overrideWith((ref) => completer.future),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HomeServiceCategoriesSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // While loading on app open, none of the 8 mock categories should appear.
      expect(find.text('Làm Nail & Móng'), findsNothing);
      expect(find.text('Chăm sóc Da & Spa'), findsNothing);
      expect(find.text('Tất cả 8 dịch vụ'), findsNothing);

      completer.complete(const [
        HomeCategoryItem(
          id: 'real-1',
          code: 'REAL_NAIL',
          name: 'Nail Nghệ Thuật',
          slug: 'nail-nghe-thuat',
        ),
        HomeCategoryItem(
          id: 'real-2',
          code: 'REAL_HAIR',
          name: 'Tạo Kiểu Tóc',
          slug: 'tao-kieu-toc',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Nail Nghệ Thuật'), findsOneWidget);
      expect(find.text('Tạo Kiểu Tóc'), findsOneWidget);
      expect(find.text('Tất cả 2 dịch vụ'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeServiceCategoriesSection renders retry UI when homeCategoriesProvider fails',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeCategoriesProvider.overrideWith(
              (ref) => Future<List<HomeCategoryItem>>.error(
                Exception('network down'),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HomeServiceCategoriesSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không tải được danh mục dịch vụ.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Làm Nail & Móng'), findsNothing);
    },
  );

  testWidgets('home categories fit at 320px with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeCategoriesProvider.overrideWith(
            (ref) async => List.generate(
              8,
              (index) => HomeCategoryItem(
                id: '$index',
                code: 'C$index',
                name: 'Chăm sóc da và thư giãn',
                slug: 'category-$index',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: HomeServiceCategoriesSection(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
