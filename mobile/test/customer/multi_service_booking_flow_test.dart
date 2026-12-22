import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_draft_entity.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_draft_provider.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/selected_services_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/services_list_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/category_services_screen.dart';
import 'package:mobile/features/customer/home/presentation/providers/home_categories_provider.dart';

void main() {
  const nailCategory = ServiceCategorySummaryEntity(
    id: 'cat-nail',
    code: 'NAIL',
    name: 'Làm móng',
    slug: 'nail',
  );
  const hairCategory = ServiceCategorySummaryEntity(
    id: 'cat-hair',
    code: 'HAIR',
    name: 'Làm tóc',
    slug: 'hair',
  );

  const nailGel = ServiceItemEntity(
    id: 's-1',
    code: 'NAIL_GEL',
    name: 'Sơn gel Hàn Quốc',
    slug: 'son-gel',
    minPriceAmount: 150000,
    maxPriceAmount: 250000,
    defaultDurationMinutes: 45,
    category: nailCategory,
  );
  const nailCare = ServiceItemEntity(
    id: 's-2',
    code: 'NAIL_CARE',
    name: 'Cắt da dưỡng móng',
    slug: 'cat-da-duong-mong',
    minPriceAmount: 80000,
    maxPriceAmount: 120000,
    defaultDurationMinutes: 30,
    category: nailCategory,
  );
  const hairCut = ServiceItemEntity(
    id: 's-3',
    code: 'HAIR_CUT',
    name: 'Cắt tóc tạo kiểu',
    slug: 'cat-toc',
    minPriceAmount: 200000,
    maxPriceAmount: 350000,
    defaultDurationMinutes: 60,
    category: hairCategory,
  );

  test(
    'direct provider draft keeps different categories, offering IDs and prices',
    () {
      final notifier = BookingDraftNotifier();
      addTearDown(notifier.dispose);
      notifier.initialize(
        service: nailGel,
        additionalServices: [hairCut],
        allowMixedCategories: true,
      );
      notifier.setDirectProviderOnline(false, initial: true);
      notifier.selectProvider(
        providerId: 'provider',
        providerServiceId: 'offer-nail',
        providerServiceIds: ['offer-nail', 'offer-hair'],
        providerDisplayName: 'Partner',
        providerPriceAmount: 380000,
      );
      expect(notifier.state!.selectedServices.map((s) => s.id), ['s-1', 's-3']);
      expect(notifier.state!.bookingType, BookingType.scheduled);
      // No valid offering from this provider: cannot add it.
      notifier.toggleAdditionalService(nailCare);
      expect(notifier.state!.selectedServices.length, 2);
      notifier.toggleAdditionalService(
        nailCare,
        directOfferingId: 'offer-care',
        offeringPricesByService: {'s-1': 180000, 's-2': 90000, 's-3': 200000},
      );
      expect(notifier.state!.providerServiceIds, [
        'offer-nail',
        'offer-hair',
        'offer-care',
      ]);
      expect(notifier.state!.providerPriceAmount, 470000);
      notifier.removeSelectedService(
        's-1',
        offeringIdsByService: {'s-2': 'offer-care', 's-3': 'offer-hair'},
        offeringPricesByService: {'s-2': 90000, 's-3': 200000},
      );
      expect(notifier.state!.providerServiceId, 'offer-hair');
      expect(notifier.state!.providerServiceIds, ['offer-hair', 'offer-care']);
      expect(notifier.state!.providerPriceAmount, 290000);
      expect(notifier.state!.providerId, 'provider');
    },
  );

  test('catalog draft still rejects a mixed-category basket', () {
    final notifier = BookingDraftNotifier();
    addTearDown(notifier.dispose);
    notifier.initialize(service: nailGel, additionalServices: [hairCut]);
    notifier.toggleAdditionalService(hairCut);
    expect(notifier.state!.selectedServices.map((s) => s.id), ['s-1']);
  });

  group('SelectedServicesNotifier', () {
    test('enforces same category and max 10 services', () {
      final notifier = SelectedServicesNotifier();

      expect(notifier.toggle(nailGel), ServiceSelectionOutcome.added);
      expect(notifier.toggle(nailCare), ServiceSelectionOutcome.added);
      expect(notifier.state.length, 2);

      // Different category triggers conflict without mutating current basket
      expect(
        notifier.toggle(hairCut),
        ServiceSelectionOutcome.categoryConflict,
      );
      expect(notifier.state.map((s) => s.id).toList(), ['s-1', 's-2']);

      // Replace switches basket to the new category
      notifier.replaceWith(hairCut);
      expect(notifier.state.map((s) => s.id).toList(), ['s-3']);

      // Enforces max 10 services limit
      notifier.clear();
      for (var i = 0; i < kMaxSelectedServices; i++) {
        final item = ServiceItemEntity(
          id: 'item-$i',
          code: 'C_$i',
          name: 'Dịch vụ $i',
          slug: 'dv-$i',
          minPriceAmount: 100000,
          maxPriceAmount: 150000,
          category: nailCategory,
        );
        expect(notifier.toggle(item), ServiceSelectionOutcome.added);
      }
      const eleventh = ServiceItemEntity(
        id: 'item-10',
        code: 'C_10',
        name: 'Dịch vụ 10',
        slug: 'dv-10',
        minPriceAmount: 100000,
        maxPriceAmount: 150000,
        category: nailCategory,
      );
      expect(
        notifier.toggle(eleventh),
        ServiceSelectionOutcome.maxLimitReached,
      );
      expect(notifier.state.length, kMaxSelectedServices);
    });
  });

  testWidgets(
    'CategoryServicesScreen lets user select multiple same-category services via + and handles category conflict',
    (tester) async {
      BookingConfigEntry? receivedEntry;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const CategoryServicesScreen(),
          ),
          GoRoute(
            path: '/booking/config',
            builder: (_, state) {
              receivedEntry = state.extra as BookingConfigEntry;
              return const Scaffold(body: Text('Config Screen'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            allCatalogServicesProvider.overrideWith(
              (ref) async => const [nailGel, nailCare, hairCut],
            ),
            homeCategoriesProvider.overrideWith((ref) async => const []),
            selectedServicesProvider.overrideWith(
              (ref) => SelectedServicesNotifier(),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // No old 'Đặt ngay' button on service cards; '+' buttons shown instead
      expect(find.text('Đặt ngay'), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsNWidgets(3));

      // Tap '+' on nailGel and nailCare
      await tester.tap(find.byIcon(Icons.add_rounded).at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_rounded).at(0));
      await tester.pumpAndSettle();

      expect(find.text('2 dịch vụ'), findsOneWidget);
      expect(find.text('Làm móng • ~75 phút'), findsOneWidget);
      expect(find.text('230.000đ'), findsNothing);

      // Tapping '+' on hairCut (different category) opens conflict dialog
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Đổi danh mục đặt lịch?'), findsOneWidget);

      // Keep existing basket
      await tester.tap(find.text('Giữ danh sách cũ'));
      await tester.pumpAndSettle();
      expect(find.text('2 dịch vụ'), findsOneWidget);

      // Proceed to booking config with both selected services
      await tester.tap(find.text('Đặt lịch'));
      await tester.pumpAndSettle();

      expect(find.text('Config Screen'), findsOneWidget);
      expect(receivedEntry?.services.map((s) => s.id).toList(), ['s-1', 's-2']);
    },
  );
}
