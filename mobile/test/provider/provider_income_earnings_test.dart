import 'package:mobile/features/provider/income/domain/entities/wallet_incident_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/provider/income/application/provider_wallet_notifier.dart';
import 'package:mobile/features/provider/income/di/provider_income_providers.dart';
import 'package:mobile/features/provider/income/domain/entities/topup_response_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_transaction_entity.dart';
import 'package:mobile/features/provider/income/domain/repositories/provider_wallet_repository.dart';
import 'package:mobile/features/provider/income/presentation/screens/provider_income_screen.dart';
import 'package:mobile/features/provider/income/presentation/widgets/topup/topup_bottom_sheet.dart';
import 'package:mobile/features/provider/income/presentation/widgets/wallet/transaction_history_list.dart';
import 'package:mobile/features/provider/workspace/application/provider_earnings_summary.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/today_earnings_card.dart';

class _FakeWalletRepo implements ProviderWalletRepository {
  @override
  Future<List<TopUpResponseEntity>> getTopUps({int limit = 50}) async =>
      const [];
  @override
  Future<TopUpResponseEntity> requestReconcile(String id) => getTopUpDetail(id);
  @override
  Future<WalletIncidentEntity> reportIncident(String id, {String? note}) =>
      throw UnimplementedError();
  @override
  Future<List<WalletIncidentEntity>> getIncidents({int page = 1}) async =>
      const [];

  final WalletEntity wallet;
  final List<WalletTransactionEntity> transactions;

  _FakeWalletRepo({required this.wallet, required this.transactions});

  @override
  Future<WalletEntity> getWalletBalance() async => wallet;

  @override
  Future<List<WalletTransactionEntity>> getTransactions({
    int limit = 50,
  }) async => transactions;

  @override
  Future<TopUpResponseEntity> createSepayTopUp(
    double amount, {
    String? idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<TopUpResponseEntity> getTopUpDetail(String id) =>
      throw UnimplementedError();

  @override
  Future<TopUpResponseEntity> cancelTopUp(String id) =>
      throw UnimplementedError();
}

void main() {
  group('WalletTransactionEntity backend contract', () {
    test('parses backend COMMISSION, HOLD, RELEASE, VOUCHER_REIMBURSEMENT and ADJUSTMENT fields', () {
      final commission = WalletTransactionEntity.fromJson({
        'id': 'tx-1',
        'orderId': '12345678-aaaa-4bbb-8ccc-000000000001',
        'type': 'COMMISSION',
        'amount': 30000,
        'balanceBeforeAmount': 200000,
        'balanceAfterAmount': 170000,
        'heldBeforeAmount': 30000,
        'heldAfterAmount': 0,
        'reason': null,
        'createdAt': '2026-11-27T08:00:00.000Z',
      });
      expect(commission.type, TransactionType.commissionDeduction);
      expect(commission.isCredit, isFalse);
      expect(commission.balanceAfter, 170000);
      expect(commission.availableAfter, 170000);
      expect(commission.shortOrderCode, '#12345678');
      expect(commission.displayTitle, 'Khấu trừ hoa hồng đơn hàng');

      final hold = WalletTransactionEntity.fromJson({
        'id': 'tx-2',
        'orderId': 'abcdef12-0000-4000-8000-000000000002',
        'type': 'HOLD',
        'amount': 45000,
        'balanceBeforeAmount': 200000,
        'balanceAfterAmount': 200000,
        'heldBeforeAmount': 0,
        'heldAfterAmount': 45000,
        'reason': 'ORDER_ADD_ON',
        'createdAt': '2026-11-27T09:00:00.000Z',
      });
      expect(hold.type, TransactionType.hold);
      expect(hold.isCredit, isFalse);
      expect(hold.availableAfter, 155000);
      expect(hold.displayTitle, 'Tạm giữ hoa hồng dịch vụ phát sinh');

      final voucher = WalletTransactionEntity.fromJson({
        'id': 'tx-3',
        'orderId': 'abcdef12-0000-4000-8000-000000000002',
        'type': 'VOUCHER_REIMBURSEMENT',
        'amount': 20000,
        'balanceBeforeAmount': 170000,
        'balanceAfterAmount': 190000,
        'heldBeforeAmount': 0,
        'heldAfterAmount': 0,
        'reason': 'PLATFORM_VOUCHER',
        'createdAt': '2026-11-27T09:30:00.000Z',
      });
      expect(voucher.type, TransactionType.voucherReimbursement);
      expect(voucher.isCredit, isTrue);
      expect(voucher.displayTitle, 'Bù trợ giá voucher sàn');

      final negativeAdjustment = WalletTransactionEntity.fromJson({
        'id': 'tx-4',
        'type': 'ADJUSTMENT',
        'amount': 15000,
        'balanceBeforeAmount': 190000,
        'balanceAfterAmount': 175000,
        'heldAfterAmount': 0,
        'reason': 'Điều chỉnh thủ công',
        'createdAt': '2026-11-27T10:00:00.000Z',
      });
      expect(negativeAdjustment.isCredit, isFalse);
      expect(negativeAdjustment.displayTitle, 'Điều chỉnh thủ công');
    });
  });

  group('summarizeProviderEarnings', () {
    test('aggregates today, week, and month from completed orders', () {
      // Friday Nov 27, 2026 12:00 local
      final now = DateTime(2026, 11, 27, 12, 0);
      final orders = [
        // Today completed
        {
          'status': 'COMPLETED',
          'completedAt': DateTime(
            2026,
            11,
            27,
            10,
            0,
          ).toUtc().toIso8601String(),
          'totalAmount': 300000,
          'platformFundedAmount': 20000,
          'commissionAmount': 48000,
        },
        // Same week (Tuesday Nov 24)
        {
          'status': 'COMPLETED',
          'completedAt': DateTime(
            2026,
            11,
            24,
            15,
            0,
          ).toUtc().toIso8601String(),
          'totalAmount': 200000,
          'platformFundedAmount': 0,
          'commissionAmount': 30000,
        },
        // Same month (earlier week Nov 10)
        {
          'status': 'COMPLETED',
          'completedAt': DateTime(
            2026,
            11,
            10,
            15,
            0,
          ).toUtc().toIso8601String(),
          'totalAmount': 500000,
          'platformFundedAmount': 0,
          'commissionAmount': 75000,
        },
        // Non-completed ignored
        {
          'status': 'CANCELLED',
          'completedAt': DateTime(
            2026,
            11,
            27,
            11,
            0,
          ).toUtc().toIso8601String(),
          'totalAmount': 999000,
          'commissionAmount': 99000,
        },
      ];

      final today = summarizeProviderEarnings(
        orders,
        period: IncomePeriod.today,
        now: now,
      );
      expect(today.completedOrders, 1);
      expect(today.grossIncome, 300000);
      expect(today.platformSubsidy, 20000);
      expect(today.commissionDeducted, 48000);
      expect(today.netIncome, 272000);

      final week = summarizeProviderEarnings(
        orders,
        period: IncomePeriod.week,
        now: now,
      );
      expect(week.completedOrders, 2);
      expect(week.netIncome, 442000);

      final month = summarizeProviderEarnings(
        orders,
        period: IncomePeriod.month,
        now: now,
      );
      expect(month.completedOrders, 3);
      expect(month.netIncome, 867000);
    });
  });

  testWidgets('TodayEarningsCard shows today stats and navigates/opens topup', (
    tester,
  ) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final router = GoRouter(
      initialLocation: '/provider/home',
      routes: [
        GoRoute(
          path: '/provider/home',
          builder: (_, __) => const Scaffold(body: TodayEarningsCard()),
        ),
        GoRoute(
          path: '/provider/income',
          builder: (_, __) => const Scaffold(body: Text('Income Tab')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          providerWalletRepositoryProvider.overrideWithValue(
            _FakeWalletRepo(
              wallet: const WalletEntity(
                balanceAmount: 0,
                heldAmount: 0,
                availableAmount: 0,
                currencyCode: 'VND',
                sepayTopUpAvailable: true,
              ),
              transactions: const [],
            ),
          ),
          providerWalletNotifierProvider.overrideWith(
            (ref) => ProviderWalletNotifier(
              ref.watch(providerWalletRepositoryProvider),
            ),
          ),
          providerCompletedOrdersProvider.overrideWith(
            (ref) async => [
              {
                'status': 'COMPLETED',
                'completedAt': nowIso,
                'totalAmount': 400000,
                'platformFundedAmount': 50000,
                'commissionAmount': 67500,
              },
            ],
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('382.500'), findsOneWidget);
    expect(find.text('1 đơn hoàn tất'), findsOneWidget);

    await tester.tap(find.text('Nạp ví'));
    await tester.pumpAndSettle();
    expect(find.byType(TopupBottomSheet), findsOneWidget);

    Navigator.of(tester.element(find.byType(TopupBottomSheet))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chi tiết'));
    await tester.pumpAndSettle();
    expect(find.text('Income Tab'), findsOneWidget);
  });

  testWidgets(
    'ProviderIncomeScreen switches period tabs and displays ledger transactions',
    (tester) async {
      final now = DateTime.now();
      final todayIso = now.toUtc().toIso8601String();
      final thisMonthEarlier = DateTime(now.year, now.month, 1, 9, 0);
      final walletRepo = _FakeWalletRepo(
        wallet: const WalletEntity(
          balanceAmount: 250000,
          heldAmount: 30000,
          availableAmount: 220000,
          currencyCode: 'VND',
        ),
        transactions: [
          WalletTransactionEntity.fromJson({
            'id': 'tx-topup',
            'type': 'TOP_UP',
            'amount': 100000,
            'balanceBeforeAmount': 150000,
            'balanceAfterAmount': 250000,
            'heldAfterAmount': 30000,
            'reason': 'MOMO transaction 999',
            'createdAt': todayIso,
          }),
          WalletTransactionEntity.fromJson({
            'id': 'tx-comm',
            'orderId': 'ord-99990000',
            'type': 'COMMISSION',
            'amount': 30000,
            'balanceBeforeAmount': 180000,
            'balanceAfterAmount': 150000,
            'heldAfterAmount': 0,
            'createdAt': todayIso,
          }),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerWalletNotifierProvider.overrideWith(
              (ref) => ProviderWalletNotifier(walletRepo),
            ),
            providerCompletedOrdersProvider.overrideWith(
              (ref) async => [
                {
                  'status': 'COMPLETED',
                  'completedAt': todayIso,
                  'totalAmount': 200000,
                  'platformFundedAmount': 0,
                  'commissionAmount': 30000,
                },
                if (thisMonthEarlier.day != now.day)
                  {
                    'status': 'COMPLETED',
                    'completedAt': thisMonthEarlier.toUtc().toIso8601String(),
                    'totalAmount': 500000,
                    'platformFundedAmount': 0,
                    'commissionAmount': 75000,
                  },
              ],
            ),
          ],
          child: const MaterialApp(home: ProviderIncomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('170.000 đ'), findsOneWidget);
      expect(find.text('Nạp tiền ví qua MoMo'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TransactionHistoryList),
          matching: find.text('+100.000 đ'),
        ),
        findsOneWidget,
      );
      expect(find.text('Khấu trừ hoa hồng đơn hàng'), findsOneWidget);
      expect(find.text('-30.000 đ'), findsOneWidget);
      expect(find.text('#ORD99990'), findsOneWidget);

      if (thisMonthEarlier.day != now.day) {
        await tester.tap(find.text('Tháng này'));
        await tester.pumpAndSettle();
        expect(find.text('595.000 đ'), findsOneWidget);
      }
    },
  );
}
