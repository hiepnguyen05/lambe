import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/routing/app_router.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/core/widgets/mascot/lambe_mascot.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/category_service_card.dart';
import 'package:mobile/features/customer/home/presentation/widgets/home_chatbot_mascot_fab.dart';
import 'package:mobile/features/customer/home/presentation/widgets/home_customer_bottom_nav_bar.dart';
import 'package:mobile/features/customer/orders/presentation/widgets/cancellation/order_cancellation_bottom_sheet.dart';
import 'package:mobile/features/customer/orders/presentation/widgets/review/order_review_bottom_sheet.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_entity.dart';
import 'package:mobile/features/provider/income/presentation/widgets/topup/topup_bottom_sheet.dart';
import 'package:mobile/features/provider/income/presentation/widgets/wallet/wallet_balance_card.dart';
import 'package:mobile/features/shared/chat/presentation/widgets/moderation/chat_report_bottom_sheet.dart';
import 'package:mobile/features/shared/chat/application/chat_inbox_notifier.dart';
import 'package:mobile/features/shared/chat/di/chat_providers.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/shared_order_card.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_profile_entity.dart';
import 'package:mobile/features/shared/profile/presentation/widgets/sections/partner_profile_header_card.dart';
import 'package:go_router/go_router.dart';

class _CountingSecureStorage implements FlutterSecureStorage {
  final Map<String, String> _store = {};
  int readCalls = 0;

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    readCalls++;
    return _store[key];
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _store.remove(key);
  }

  @override
  Future<void> deleteAll({
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _store.clear();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapViewport(
  Widget child, {
  required Size size,
  double textScale = 1.0,
  double bottomInset = 0.0,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
      viewInsets: EdgeInsets.only(bottom: bottomInset),
    ),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: size.height,
          child: child,
        ),
      ),
    ),
  );
}

class _IdleChatInboxNotifier extends StateNotifier<ChatInboxState>
    implements ChatInboxNotifier {
  _IdleChatInboxNotifier() : super(const ChatInboxState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('initVietnameseDateFormatting keeps default en_US and vi_VN formatters working', () {
    initVietnameseDateFormatting();
    final sample = DateTime(2026, 12, 1, 9, 30);

    final formattedVi = AppDateFormats.hmDashWeekdayDmyVi.format(sample);
    expect(formattedVi, contains('09:30'));
    expect(formattedVi, contains('01/12/2026'));

    expect(AppDateFormats.hmBulletDmy.format(sample), '09:30 • 01/12/2026');
    expect(AppDateFormats.hmDashDmy.format(sample), '09:30 - 01/12/2026');
    expect(AppDateFormats.dmy.format(sample), '01/12/2026');
  });

  testWidgets('SharedOrderCard formats scheduled order after initVietnameseDateFormatting', (
    tester,
  ) async {
    initVietnameseDateFormatting();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SharedOrderCard(
            item: SharedOrderCardItem(
              id: 'ord-1',
              serviceName: 'Gội đầu dưỡng sinh',
              status: 'CONFIRMED',
              totalAmount: 250000,
              bookingType: 'SCHEDULED',
              scheduledAt: DateTime(2026, 12, 14, 15, 0),
              locationText: 'Quận 1, TP.HCM',
              onTap: () {},
            ),
            currencyFormatter: CurrencyUtils.vndCurrency,
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('15:00 • 14/12/2026'), findsOneWidget);
  });

  test('SecureStorageService caches credentials in RAM and resets on clearAll', () async {
    final backend = _CountingSecureStorage();
    final storage = SecureStorageService(backend);

    expect(await storage.getAccessToken(), isNull);
    expect(backend.readCalls, 1);

    // Subsequent reads hit RAM instead of crossing platform channels.
    expect(await storage.getAccessToken(), isNull);
    expect(backend.readCalls, 1);

    await storage.saveTokens(accessToken: 'tok-1', refreshToken: 'ref-1');
    expect(await storage.getAccessToken(), 'tok-1');
    expect(await storage.getRefreshToken(), 'ref-1');
    expect(backend.readCalls, 1);

    await storage.saveUserSession(
      userId: 'u-1',
      phone: '0901234567',
      roles: const ['CUSTOMER', 'PROVIDER'],
    );
    expect(await storage.getUserId(), 'u-1');
    expect(await storage.getUserRoles(), const ['CUSTOMER', 'PROVIDER']);
    expect(backend.readCalls, 1);

    await storage.clearAll();
    expect(await storage.getAccessToken(), isNull);
    expect(await storage.getUserId(), isNull);
  });

  testWidgets('LambeApp clamps extreme root TextScaler to [1.0, 1.3]', (
    tester,
  ) async {
    double? observedScale;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) {
            observedScale = MediaQuery.textScalerOf(context).scale(10) / 10;
            return const SizedBox.shrink();
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [goRouterProvider.overrideWithValue(router)],
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: const LambeApp(),
        ),
      ),
    );
    await tester.pump();

    expect(observedScale, closeTo(1.3, 0.001));
  });

  testWidgets('Cards render cleanly at 320x568 with 1.3x text scale', (
    tester,
  ) async {
    const smallPhone = Size(320, 568);
    tester.view.physicalSize = smallPhone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final cards = <String, Widget>{
      'WalletBalanceCard': WalletBalanceCard(
        wallet: const WalletEntity(
          balanceAmount: 15000000,
          heldAmount: 500000,
          availableAmount: 14500000,
          currencyCode: 'VND',
        ),
        onTopupTap: () {},
        onQuickTopupSelect: (_) {},
      ),
      'PartnerProfileHeaderCard': const PartnerProfileHeaderCard(
        profile: PartnerProfileEntity(
          id: 'prov-123456',
          displayName: 'Nguyễn Thị Chuyên Viên Rất Dài Trên Màn Nhỏ',
          biography: 'Trang điểm cô dâu & chăm sóc da chuyên sâu',
          rating: 4.95,
          reviewCount: 128,
          isVerified: true,
        ),
      ),
      'CategoryServiceCard': CategoryServiceCard(
        service: const ServiceItemEntity(
          id: 'svc-1',
          code: 'MAKEUP',
          name: 'Trang điểm dự tiệc cao cấp tại nhà',
          slug: 'makeup-party',
          minPriceAmount: 1200000,
          maxPriceAmount: 2500000,
          category: ServiceCategorySummaryEntity(
            id: 'cat-1',
            code: 'MAKEUP',
            name: 'Trang điểm',
            slug: 'trang-diem',
          ),
        ),
        onBookNow: () {},
      ),
    };

    for (final entry in cards.entries) {
      await tester.pumpWidget(
        _wrapViewport(entry.value, size: smallPhone, textScale: 1.3),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: entry.key);
    }
  });

  testWidgets(
    'Keyboard bottom sheets fit 800x360 landscape viewport with viewInsets',
    (tester) async {
      const landscape = Size(800, 360);
      tester.view.physicalSize = landscape;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final sheets = <Widget>[
        OrderCancellationBottomSheet(onConfirm: (_) async => true),
        OrderReviewBottomSheet(
          providerName: 'Lan Anh Beauty',
          serviceName: 'Gội đầu dưỡng sinh',
          onConfirm: (_, __) async => true,
        ),
        ChatReportBottomSheet(onSubmit: ({required reason, detail}) async => true),
        const TopupBottomSheet(),
      ];

      for (final sheet in sheets) {
        await tester.pumpWidget(
          ProviderScope(
            child: _wrapViewport(
              Align(alignment: Alignment.bottomCenter, child: sheet),
              size: landscape,
              textScale: 1.3,
              bottomInset: 200,
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('HomeChatbotMascotFab pauses mascot playback under TickerMode(false)', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TickerMode(
          enabled: false,
          child: Scaffold(body: HomeChatbotMascotFab()),
        ),
      ),
    );
    await tester.pump();

    final mascot = tester.widget<LambeMascot>(find.byType(LambeMascot));
    expect(mascot.isPlaying, isFalse);
  });

  testWidgets('HomeCustomerBottomNavBar stays compact and never covers Scaffold body', (
    tester,
  ) async {
    const phoneSize = Size(360, 780);
    tester.view.physicalSize = phoneSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const bodyKey = Key('scaffold_body_content');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatInboxNotifierProvider('customer').overrideWith(
            (_) => _IdleChatInboxNotifier(),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: phoneSize,
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: const SizedBox.expand(
                key: bodyKey,
                child: ColoredBox(color: Colors.white),
              ),
              bottomNavigationBar: HomeCustomerBottomNavBar(
                onTabSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final navHeight = tester.getSize(find.byType(HomeCustomerBottomNavBar)).height;
    final bodyHeight = tester.getSize(find.byKey(bodyKey)).height;
    expect(navHeight, lessThanOrEqualTo(90));
    expect(bodyHeight, greaterThan(680));
  });
}
