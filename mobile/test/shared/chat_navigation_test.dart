import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/routing/app_mode.dart';
import 'package:mobile/core/routing/app_mode_provider.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/chat/data/datasources/chat_events_source.dart';
import 'package:mobile/features/shared/chat/data/datasources/chat_remote_datasource.dart';
import 'package:mobile/features/shared/chat/di/chat_providers.dart';
import 'package:mobile/features/shared/chat/domain/entities/chat_message_entity.dart';
import 'package:mobile/features/shared/chat/presentation/screens/chat_room_screen.dart';

class _AuthRepo implements AuthRepository {
  final UserEntity user;
  _AuthRepo(this.user);

  @override
  Future<UserEntity?> getCurrentUser() async => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatDataSource implements ChatRemoteDataSource {
  @override
  Future<({List<ChatMessageEntity> messages, int? nextCursor})> getMessages({
    required String conversationId,
    int? beforeSequence,
    int? afterSequence,
    int limit = 50,
  }) async => (
    nextCursor: null,
    messages: [
      ChatMessageEntity(
        id: 'm-1',
        sequence: 1,
        kind: ChatMessageKind.serviceCard,
        senderUserId: 'prv-1',
        providerServiceId: 'ps-99',
        payload: const {
          'serviceName': 'Gội đầu dưỡng sinh',
          'priceAmount': 180000,
          'currencyCode': 'VND',
          'durationMinutes': 45,
        },
        clientMessageId: 'c-1',
        createdAt: DateTime(2026, 11, 20, 10, 0),
      ),
      ChatMessageEntity(
        id: 'm-2',
        sequence: 2,
        kind: ChatMessageKind.orderEvent,
        orderId: 'ord-42',
        payload: const {'event': 'ORDER_ACCEPTED', 'orderId': 'ord-42'},
        clientMessageId: 'c-2',
        createdAt: DateTime(2026, 11, 20, 10, 1),
      ),
    ],
  );

  @override
  Future<int> markRead({
    required String conversationId,
    required int lastReadSequence,
  }) async => lastReadSequence;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatEventsSource implements ChatEventsSource {
  @override
  Stream<ChatMessageEntity> watch({
    required String conversationId,
    required int afterSequence,
    required CancelToken cancelToken,
    required void Function() onConnected,
  }) {
    final controller = StreamController<ChatMessageEntity>();
    cancelToken.whenCancel.then((_) {
      if (!controller.isClosed) {
        controller.close();
      }
    });
    onConnected();
    return controller.stream;
  }
}

Future<String?> _runNavigationScenario(
  WidgetTester tester, {
  required AppMode mode,
  required String tapText,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  const user = UserEntity(id: 'u-1', roles: ['CUSTOMER', 'PROVIDER']);
  String? navigatedLocation;

  final router = GoRouter(
    initialLocation: '/room',
    routes: [
      GoRoute(
        path: '/room',
        builder: (_, __) =>
            const ChatRoomScreen(conversationId: 'conv-1', providerId: 'prv-1'),
      ),
      for (final path in [
        '/appointments/:id',
        '/provider/orders/:id',
        '/providers/:id/public',
        '/provider/services/:id',
      ])
        GoRoute(
          path: path,
          builder: (_, state) {
            navigatedLocation = state.matchedLocation;
            return Scaffold(body: Text(navigatedLocation!));
          },
        ),
    ],
  );
  addTearDown(router.dispose);

  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_AuthRepo(user)),
      chatRemoteDataSourceProvider.overrideWithValue(_FakeChatDataSource()),
      chatEventsSourceProvider.overrideWithValue(_FakeChatEventsSource()),
      appModeProvider(user.id).overrideWith((ref) async => mode),
    ],
  );
  addTearDown(container.dispose);
  await container.read(authNotifierProvider.notifier).refreshSession();
  await container.read(appModeProvider(user.id).future);
  container.read(flutterSecureStorageProvider);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();

  await tester.tap(find.text(tapText));
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox.shrink());
  return navigatedLocation;
}

void main() {
  testWidgets(
    'customer navigates to /appointments/:id and /providers/:id/public from chat bubbles',
    (tester) async {
      expect(
        await _runNavigationScenario(
          tester,
          mode: AppMode.customer,
          tapText: 'Xem chi tiết đơn',
        ),
        '/appointments/ord-42',
      );
    },
  );

  testWidgets(
    'customer taps ChatServiceCardBubble to open provider public profile instead of generic /services',
    (tester) async {
      expect(
        await _runNavigationScenario(
          tester,
          mode: AppMode.customer,
          tapText: 'Xem dịch vụ & Đặt lịch',
        ),
        '/providers/prv-1/public',
      );
    },
  );

  testWidgets(
    'provider navigates to /provider/orders/:id and /provider/services/:id from chat bubbles',
    (tester) async {
      expect(
        await _runNavigationScenario(
          tester,
          mode: AppMode.provider,
          tapText: 'Xem chi tiết đơn',
        ),
        '/provider/orders/ord-42',
      );

      expect(
        await _runNavigationScenario(
          tester,
          mode: AppMode.provider,
          tapText: 'Xem dịch vụ & Đặt lịch',
        ),
        '/provider/services/ps-99',
      );
    },
  );
}
