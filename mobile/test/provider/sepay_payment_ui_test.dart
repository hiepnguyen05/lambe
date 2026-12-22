import 'package:mobile/features/provider/income/domain/entities/wallet_incident_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/features/provider/income/application/provider_wallet_notifier.dart';
import 'package:mobile/features/provider/income/application/provider_wallet_state.dart';
import 'package:mobile/features/provider/income/di/provider_income_providers.dart';
import 'package:mobile/features/provider/income/domain/entities/topup_response_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_transaction_entity.dart';
import 'package:mobile/features/provider/income/domain/repositories/provider_wallet_repository.dart';
import 'package:mobile/features/provider/income/presentation/screens/sepay_payment_screen.dart';
import 'package:mobile/features/provider/income/presentation/widgets/topup/topup_bottom_sheet.dart';

class _FakeWalletRepository implements ProviderWalletRepository {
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

  @override
  Future<WalletEntity> getWalletBalance() async => const WalletEntity(
    balanceAmount: 150000,
    heldAmount: 0,
    availableAmount: 150000,
    currencyCode: 'VND',
    sepayTopUpAvailable: true,
  );

  @override
  Future<List<WalletTransactionEntity>> getTransactions({
    int limit = 50,
    int offset = 0,
  }) async => const [];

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

class _FakeWalletNotifier extends ProviderWalletNotifier {
  _FakeWalletNotifier({WalletEntity? wallet, this.cancelResult})
    : super(_FakeWalletRepository()) {
    if (wallet != null) {
      state = ProviderWalletState(wallet: wallet);
    }
  }

  final TopUpResponseEntity? cancelResult;
  int cancelCalls = 0;

  @override
  Future<void> loadWalletData() async {}

  @override
  Future<TopUpResponseEntity?> checkTopUpStatus(String id) async => null;

  @override
  Future<TopUpResponseEntity?> cancelTopUp(String id) async {
    cancelCalls++;
    return cancelResult;
  }
}

void main() {
  testWidgets(
    'TopupBottomSheet displays balance preview without SePay branding',
    (tester) async {
      final notifier = _FakeWalletNotifier(
        wallet: const WalletEntity(
          balanceAmount: 150000,
          heldAmount: 0,
          availableAmount: 150000,
          currencyCode: 'VND',
          sepayTopUpAvailable: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerWalletNotifierProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TopupBottomSheet(initialAmount: '200.000')),
          ),
        ),
      );

      expect(find.text('Nạp tiền Ví nhận đơn'), findsOneWidget);
      expect(find.text('150.000 đ'), findsOneWidget);
      expect(find.text('350.000 đ'), findsOneWidget);
      expect(find.textContaining('SePay'), findsNothing);

      await tester.tap(find.text('500.000 đ'));
      await tester.pumpAndSettle();

      expect(find.text('650.000 đ'), findsOneWidget);
      expect(find.text('Tiếp tục nạp 500.000 đ'), findsOneWidget);
    },
  );

  testWidgets(
    'SepayPaymentScreen shows BIDV details, beneficiary, cancel & check buttons without SePay branding',
    (tester) async {
      const pendingTopUp = TopUpResponseEntity(
        id: 'top-up-1',
        amount: 200000,
        status: 'PENDING_PAYMENT',
        provider: 'SEPAY',
        orderId: 'LS20261216',
        bankTransfer: BankTransferInfo(
          bankCode: 'BIDV',
          bankName: 'Ngân hàng TMCP Đầu tư và Phát triển Việt Nam BIDV',
          accountNumber: '96247ZQHQL',
          accountName: 'CONG TY LAMBE',
          transferContent: 'PAY47506B225EE389F71',
          qrCodeUrl: '',
        ),
      );
      const cancelledTopUp = TopUpResponseEntity(
        id: 'top-up-1',
        amount: 200000,
        status: 'FAILED',
        provider: 'SEPAY',
        orderId: 'LS20261216',
        resultMessage: 'Giao dịch đã được hủy bởi người dùng.',
      );
      final notifier = _FakeWalletNotifier(cancelResult: cancelledTopUp);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerWalletNotifierProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: SepayPaymentScreen(
              topUp: pendingTopUp,
              amountFormatted: '200.000',
            ),
          ),
        ),
      );

      expect(find.text('Chuyển khoản nạp tiền'), findsOneWidget);
      expect(find.text('Chờ thanh toán'), findsOneWidget);
      expect(find.text('BIDV'), findsWidgets);
      expect(find.text('CONG TY LAMBE'), findsOneWidget);
      expect(find.text('96247ZQHQL'), findsOneWidget);
      expect(find.text('PAY47506B225EE389F71'), findsOneWidget);
      expect(find.text('Hủy giao dịch'), findsOneWidget);
      expect(find.text('Kiểm tra giao dịch'), findsOneWidget);
      expect(find.textContaining('SePay'), findsNothing);

      // Cancel flow opens confirmation dialog and transitions to Cancelled view
      await tester.ensureVisible(find.text('Hủy giao dịch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy giao dịch'));
      await tester.pumpAndSettle();
      expect(find.text('Hủy giao dịch nạp tiền?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Hủy giao dịch'));
      await tester.pumpAndSettle();

      expect(notifier.cancelCalls, 1);
      expect(find.text('Đã hủy giao dịch'), findsOneWidget);
      expect(find.text('Tạo giao dịch mới'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('SepayPaymentScreen renders dedicated success receipt screen', (
    tester,
  ) async {
    final notifier = _FakeWalletNotifier();
    final topUp = TopUpResponseEntity(
      id: 'top-up-ok',
      amount: 200000,
      status: 'SUCCEEDED',
      provider: 'SEPAY',
      orderId: 'LS-SUCCESS-01',
      sepayTransId: 'REF-999',
      paidAt: DateTime(2026, 12, 16, 15, 30),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          providerWalletNotifierProvider.overrideWith((ref) => notifier),
        ],
        child: MaterialApp(
          home: SepayPaymentScreen(topUp: topUp, amountFormatted: '200.000'),
        ),
      ),
    );

    expect(find.text('Kết quả giao dịch'), findsOneWidget);
    expect(find.text('Nạp tiền thành công'), findsOneWidget);
    expect(find.text('+200.000 đ'), findsOneWidget);
    expect(find.text('LS-SUCCESS-01'), findsOneWidget);
    expect(find.text('REF-999'), findsOneWidget);
    expect(find.text('Về ví của tôi'), findsOneWidget);
    expect(find.textContaining('SePay'), findsNothing);
  });

  testWidgets(
    'SepayPaymentScreen renders dedicated failed and expired screens',
    (tester) async {
      final notifier = _FakeWalletNotifier();

      const failedTopUp = TopUpResponseEntity(
        id: 'top-up-fail',
        amount: 100000,
        status: 'FAILED',
        provider: 'SEPAY',
        orderId: 'LS-FAIL-01',
        resultMessage: 'Ngân hàng từ chối giao dịch.',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerWalletNotifierProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: SepayPaymentScreen(
              topUp: failedTopUp,
              amountFormatted: '100.000',
            ),
          ),
        ),
      );

      expect(find.text('Thanh toán không thành công'), findsOneWidget);
      expect(find.text('Ngân hàng từ chối giao dịch.'), findsOneWidget);
      expect(find.text('Tạo giao dịch mới'), findsOneWidget);

      const expiredTopUp = TopUpResponseEntity(
        id: 'top-up-exp',
        amount: 100000,
        status: 'EXPIRED',
        provider: 'SEPAY',
        orderId: 'LS-EXP-01',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerWalletNotifierProvider.overrideWith((ref) => notifier),
          ],
          child: const MaterialApp(
            home: SepayPaymentScreen(
              key: ValueKey('expired-topup'),
              topUp: expiredTopUp,
              amountFormatted: '100.000',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Giao dịch đã hết hạn'), findsOneWidget);
    },
  );
}
