import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/notifications/domain/entities/app_notification_entity.dart';
import 'package:mobile/features/shared/notifications/domain/repositories/notifications_repository.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';
import 'package:mobile/features/shared/notifications/presentation/push_notification_coordinator.dart';

const _id = '12345678-1234-4234-8234-123456789012';

class _Auth extends Fake implements AuthRepository {
  final session = Completer<UserEntity?>();
  @override
  Future<UserEntity?> getCurrentUser() => session.future;
}

class _Notifications extends Fake implements NotificationsRepository {
  final resolved = <AppNotificationEntity>[];
  Completer<String?>? resolution;
  @override
  Future<String?> resolveDestination(AppNotificationEntity notice) async {
    resolved.add(notice);
    if (resolution != null) return resolution!.future;
    return notice.metadata?['recipientRole'] == 'PROVIDER'
        ? '/provider/orders/$_id'
        : '/appointments/$_id';
  }
}

RemoteMessage _message({
  String type = 'ORDER',
  String role = 'CUSTOMER',
  String id = _id,
}) => RemoteMessage(
  messageId: 'push-1',
  data: {'entityType': type, 'entityId': id, 'recipientRole': role},
);

class _App {
  final auth = _Auth();
  final notices = _Notifications();
  final initial = Completer<RemoteMessage?>();
  late final ProviderContainer container;
  late final GoRouter router;
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  _App({String location = '/splash'}) {
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        notificationsRepositoryProvider.overrideWithValue(notices),
        initialPushMessageProvider.overrideWith((ref) => initial.future),
      ],
    );
    router = GoRouter(
      initialLocation: location,
      routes: [
        for (final path in [
          '/splash',
          '/auth',
          '/onboarding',
          '/home',
          '/provider/home',
          '/appointments/$_id',
          '/provider/orders/$_id',
          '/chat/room',
        ])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text(path)),
          ),
      ],
    );
  }

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        scaffoldMessengerKey: messengerKey,
        builder: (_, child) => PushNotificationCoordinator(
          router: router,
          messengerKey: messengerKey,
          child: child!,
        ),
      ),
    ),
  );

  void dispose() {
    router.dispose();
    container.dispose();
  }
}

void main() {
  for (final role in ['CUSTOMER', 'PROVIDER']) {
    testWidgets(
      'cold-start $role push waits for startup, then stays on the requested order',
      (tester) async {
        final app = _App();
        addTearDown(app.dispose);
        app.auth.session.complete(UserEntity(id: 'user-1', roles: [role]));
        app.initial.complete(_message(role: role));
        await app.mount(tester);
        await tester.pumpAndSettle();
        expect(app.notices.resolved, isEmpty);
        expect(find.text('/splash'), findsOneWidget);

        final home = role == 'PROVIDER' ? '/provider/home' : '/home';
        final target = role == 'PROVIDER'
            ? '/provider/orders/$_id'
            : '/appointments/$_id';
        app.router.go(home);
        await tester.pumpAndSettle();
        expect(find.text(target), findsOneWidget);
        expect(app.notices.resolved, hasLength(1));
        await tester.pump(const Duration(seconds: 3));
        expect(find.text(target), findsOneWidget);
        app.router.pop();
        await tester.pumpAndSettle();
        expect(find.text(home), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('retains an initial push through sign-in and onboarding', (
    tester,
  ) async {
    final app = _App();
    addTearDown(app.dispose);
    app.initial.complete(_message());
    await app.mount(tester);
    await tester.pumpAndSettle();
    app.router.go('/auth');
    await tester.pumpAndSettle();
    expect(app.notices.resolved, isEmpty);
    app.auth.session.complete(const UserEntity(id: 'user-1'));
    await tester.pumpAndSettle();
    expect(app.notices.resolved, isEmpty);
    app.router.go('/onboarding');
    await tester.pumpAndSettle();
    expect(app.notices.resolved, isEmpty);
    app.router.go('/home');
    await tester.pumpAndSettle();
    expect(find.text('/appointments/$_id'), findsOneWidget);
    expect(app.notices.resolved, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'late initial message opens chat when startup has already finished',
    (tester) async {
      final app = _App(location: '/home');
      addTearDown(app.dispose);
      app.auth.session.complete(const UserEntity(id: 'user-1'));
      await app.mount(tester);
      await tester.pumpAndSettle();
      app.initial.complete(_message(type: 'CHAT'));
      await tester.pumpAndSettle();
      expect(find.text('/chat/room'), findsOneWidget);
      expect(app.router.state.uri.queryParameters['conversationId'], _id);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('does not open a provider order for a customer-only account', (
    tester,
  ) async {
    final app = _App(location: '/home');
    addTearDown(app.dispose);
    app.auth.session.complete(
      const UserEntity(id: 'user-1', roles: ['CUSTOMER']),
    );
    app.initial.complete(_message(role: 'PROVIDER'));
    await app.mount(tester);
    await tester.pumpAndSettle();
    expect(app.notices.resolved, isEmpty);
    expect(find.text('/home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'does not navigate an in-flight order request after signing out',
    (tester) async {
      final app = _App(location: '/home');
      addTearDown(app.dispose);
      app.auth.session.complete(const UserEntity(id: 'user-1'));
      app.notices.resolution = Completer<String?>();
      app.initial.complete(_message());
      await app.mount(tester);
      await tester.pumpAndSettle();
      expect(app.notices.resolved, hasLength(1));
      app.container.read(authNotifierProvider.notifier).expireSession();
      app.router.go('/auth');
      await tester.pumpAndSettle();
      app.notices.resolution!.complete('/appointments/$_id');
      await tester.pumpAndSettle();
      expect(find.text('/auth'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
