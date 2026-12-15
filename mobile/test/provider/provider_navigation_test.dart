import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_main_screen.dart';

void main() {
  testWidgets(
    'provider main screen renders income tab and switches branch without overflow on 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: '/provider/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) =>
                ProviderMainScreen(navigationShell: navigationShell),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/provider/home',
                    builder: (_, __) => const Text('Screen Home'),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/provider/orders',
                    builder: (_, __) => const Text('Screen Orders'),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/provider/income',
                    builder: (_, __) => const Text('Screen Income'),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/provider/account',
                    builder: (_, __) => const Text('Screen Account'),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trang chủ'), findsOneWidget);
      expect(find.text('Đơn đặt'), findsOneWidget);
      expect(find.text('Khám phá'), findsNothing);
      expect(find.text('Thu nhập'), findsOneWidget);
      expect(find.text('Đánh giá'), findsNothing);
      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('Screen Home'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap on 'Khám phá' tab
      await tester.tap(find.text('Thu nhập'));
      await tester.pumpAndSettle();

      expect(find.text('Screen Income'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap on 'Tài khoản' tab (shifted to index 4 after removing Reviews)
      await tester.tap(find.text('Tài khoản'));
      await tester.pumpAndSettle();

      expect(find.text('Screen Account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
