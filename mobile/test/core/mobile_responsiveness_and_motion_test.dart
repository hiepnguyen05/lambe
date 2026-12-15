import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/recent_searches_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/services_list_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/customer_search_screen.dart';
import 'package:mobile/features/customer/home/presentation/providers/home_categories_provider.dart';

void main() {
  group('AppBreakpoints', () {
    test('returns expected columns and padding across phone and tablet widths', () {
      expect(AppBreakpoints.isCompactWidth(320), isTrue);
      expect(AppBreakpoints.isCompactWidth(390), isFalse);
      expect(AppBreakpoints.isTabletWidth(600), isTrue);
      expect(AppBreakpoints.categoryColumns(320), 2);
      expect(AppBreakpoints.categoryColumns(390), 4);
      expect(AppBreakpoints.categoryColumns(390, largeText: true), 2);
      expect(AppBreakpoints.maxContentWidth(390), 540);
      expect(AppBreakpoints.maxContentWidth(768), 720);
      expect(AppBreakpoints.horizontalPadding(320), 12);
      expect(AppBreakpoints.horizontalPadding(390), 16);
      expect(AppBreakpoints.horizontalPadding(768), 24);
    });
  });

  group('AppPressScale', () {
    testWidgets('scales down on pointer down and restores on pointer up', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppPressScale(
                pressedScale: 0.95,
                child: SizedBox(width: 100, height: 48, child: Text('Tap')),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(tester.getCenter(find.text('Tap')));
      await tester.pump();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 0.95);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
    });
  });

  group('CustomerSearchScreen responsive', () {
    for (final size in const [Size(320, 568), Size(390, 844), Size(768, 1024)]) {
      testWidgets('renders without overflow at ${size.width.toInt()}x${size.height.toInt()} with 1.3x text scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              allCatalogServicesProvider.overrideWith((ref) async => const []),
              homeCategoriesProvider.overrideWith(
                (ref) async => const [
                  HomeCategoryItem(
                    id: 'cat-1',
                    code: 'HAIR',
                    name: 'Cắt tóc tạo kiểu',
                    slug: 'cat-toc',
                    iconUrl: '',
                    sortOrder: 1,
                  ),
                ],
              ),
              recentSearchesProvider.overrideWith(
                (ref) => RecentSearchesNotifier()..addSearch('uốn tóc'),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.3),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
              home: const CustomerSearchScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tìm kiếm dịch vụ'), findsOneWidget);
        expect(find.text('uốn tóc'), findsOneWidget);
        expect(find.text('Cắt tóc tạo kiểu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
