import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile/features/customer/booking/data/booking_order_submission_service.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_draft_entity.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_submission_entity.dart';
import 'package:mobile/features/customer/booking/domain/entities/order_quote_entity.dart';
import 'package:mobile/features/customer/booking/domain/entities/voucher_entity.dart';
import 'package:mobile/features/customer/booking/domain/repositories/booking_order_repository.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_confirmation_providers.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_draft_provider.dart';
import 'package:mobile/features/customer/booking/presentation/screens/booking_confirmation_screen.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/domain/repositories/customer_orders_repository.dart';
import 'package:mobile/features/customer/orders/presentation/providers/customer_orders_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';

class _FakeOrdersRepo implements CustomerOrdersRepository {
  @override
  Future<CustomerOrderEntity> getMyOrderById(String id) async =>
      CustomerOrderEntity(
        id: id,
        status: 'PENDING_PROVIDER',
        serviceName: 'Làm móng',
        servicePriceAmount: 200000,
        totalAmount: 200000,
        bookingType: 'ASAP',
        createdAt: DateTime.now(),
        providerResponseDeadlineAt:
            DateTime.now().add(const Duration(seconds: 30)),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _service = ServiceItemEntity(
  id: 'srv-1',
  code: 'NAIL',
  name: 'Làm móng',
  slug: 'lam-mong',
  minPriceAmount: 150000,
  maxPriceAmount: 250000,
  currencyCode: 'VND',
  defaultDurationMinutes: 60,
  category: ServiceCategorySummaryEntity(
    id: 'cat-1',
    code: 'NAIL',
    name: 'Móng',
    slug: 'mong',
  ),
);

final _draft = BookingDraftEntity(
  service: _service,
  providerId: 'prv-1',
  providerServiceId: 'ps-1',
  addressSource: 'SAVED',
  customerAddressId: 'addr-1',
  contactName: 'Nguyễn Minh',
  contactPhone: '0912345678',
);

OrderQuoteEntity _quote(String token, int total, {String? voucher}) =>
    OrderQuoteEntity(
      providerServiceId: 'ps-1',
      serviceName: 'Làm móng',
      servicePriceAmount: 200000,
      totalAmount: total,
      quoteToken: token,
      voucherCode: voucher,
      bookingType: 'ASAP',
    );

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'u-1', fullName: 'Minh', phone: '0912345678');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBookingOrderRepo implements BookingOrderRepository {
  final quoteRequests = <({String? voucherCode, Completer<OrderQuoteEntity> completer, CancelToken? token})>[];
  Completer<BookingSubmissionEntity>? submitCompleter;
  bool autoResolveQuote = false;
  int submitCalls = 0;

  @override
  Future<List<VoucherEntity>> getEligibleVouchers(String providerServiceId) async =>
      const [];

  @override
  Future<OrderQuoteEntity> getQuote({
    required BookingDraftEntity draft,
    String? voucherCode,
    CancelToken? cancelToken,
  }) {
    if (autoResolveQuote) {
      return Future.value(_quote('tok-auto', 200000, voucher: voucherCode));
    }
    final completer = Completer<OrderQuoteEntity>();
    quoteRequests.add((
      voucherCode: voucherCode,
      completer: completer,
      token: cancelToken,
    ));
    return completer.future;
  }

  @override
  Future<BookingSubmissionEntity> submitOrder({
    required BookingDraftEntity draft,
    required String contactName,
    required String contactPhone,
    required String customerNote,
    required String quoteToken,
    String? voucherCode,
  }) {
    submitCalls++;
    return submitCompleter!.future;
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('vi');
  });

  test('stale out-of-order fetchQuote response cannot overwrite latest voucher quote', () async {
    final repo = _FakeBookingOrderRepo();
    final notifier = BookingConfirmationNotifier(repo);
    addTearDown(notifier.dispose);

    final first = notifier.fetchQuote(_draft, voucherCode: 'OLD20');
    final second = notifier.fetchQuote(_draft, voucherCode: 'NEW50');

    expect(repo.quoteRequests, hasLength(2));
    expect(repo.quoteRequests[0].token?.isCancelled, isTrue);

    repo.quoteRequests[1].completer.complete(
      _quote('tok-new', 150000, voucher: 'NEW50'),
    );
    await second;

    repo.quoteRequests[0].completer.complete(
      _quote('tok-old', 180000, voucher: 'OLD20'),
    );
    await first;

    expect(notifier.state.quote?.quoteToken, 'tok-new');
    expect(notifier.state.quote?.totalAmount, 150000);
    expect(notifier.state.quote?.voucherCode, 'NEW50');
    expect(notifier.state.isLoadingQuote, isFalse);
  });

  test('disposing notifier during quote or submit cancels and skips state writes safely', () async {
    final repo = _FakeBookingOrderRepo();
    final notifier = BookingConfirmationNotifier(repo);

    final firstQuote = notifier.fetchQuote(_draft);
    repo.quoteRequests[0].completer.complete(_quote('tok-1', 200000));
    await firstQuote;

    repo.submitCompleter = Completer<BookingSubmissionEntity>();
    final submitting = notifier.submitOrder(
      draft: _draft,
      contactName: 'Nguyễn Minh',
      contactPhone: '0912345678',
      customerNote: '',
    );

    notifier.dispose();
    repo.submitCompleter!.complete(
      const BookingSubmissionEntity(id: 'ord-1', status: 'PENDING_PROVIDER'),
    );
    await expectLater(submitting, completion(isNotNull));
  });

  testWidgets('BookingConfirmationScreen syncs contact edits to draft and rejects invalid phone before submit', (
    tester,
  ) async {
    final repo = _FakeBookingOrderRepo()..autoResolveQuote = true;
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
        bookingOrderRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authNotifierProvider.notifier).refreshSession();
    container.read(bookingDraftProvider.notifier).initialize(service: _service);
    container.read(bookingDraftProvider.notifier).selectSavedAddress(
          const AddressEntity(
            id: 'addr-1',
            addressLine: '123 Nguyễn Huệ',
            contactName: 'Minh Anh',
            contactPhone: '0912345678',
          ),
        );
    container.read(bookingDraftProvider.notifier).selectProvider(
          providerId: 'prv-1',
          providerServiceId: 'ps-1',
          providerDisplayName: 'Chuyên viên Hoa',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BookingConfirmationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final phoneField = find.widgetWithText(TextField, '0912345678');
    await tester.enterText(phoneField, '091');
    await tester.pump();
    expect(container.read(bookingDraftProvider)?.contactPhone, '091');

    final submitBtn = find.widgetWithText(ElevatedButton, 'Xác nhận đặt lịch');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(repo.submitCalls, 0);
    expect(
      find.textContaining('số điện thoại Việt Nam hợp lệ'),
      findsOneWidget,
    );
  });

  testWidgets('BookingConfirmationScreen opens in-place waiting popup instead of navigating away on submit', (
    tester,
  ) async {
    final repo = _FakeBookingOrderRepo()
      ..autoResolveQuote = true
      ..submitCompleter = Completer<BookingSubmissionEntity>()
        ..submitCompleter!.complete(
          BookingSubmissionEntity(
            id: 'ord-waiting-1',
            status: 'PENDING_PROVIDER',
            providerResponseDeadlineAt: DateTime.now().add(
              const Duration(seconds: 30),
            ),
          ),
        );
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
        bookingOrderRepositoryProvider.overrideWithValue(repo),
        customerOrdersRepositoryProvider.overrideWithValue(_FakeOrdersRepo()),
        orderNotificationEventsProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authNotifierProvider.notifier).refreshSession();
    container.read(bookingDraftProvider.notifier).initialize(service: _service);
    container.read(bookingDraftProvider.notifier).selectSavedAddress(
          const AddressEntity(
            id: 'addr-1',
            addressLine: '123 Nguyễn Huệ',
            contactName: 'Minh Anh',
            contactPhone: '0912345678',
          ),
        );
    container.read(bookingDraftProvider.notifier).selectProvider(
          providerId: 'prv-1',
          providerServiceId: 'ps-1',
          providerDisplayName: 'Chuyên viên Hoa',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BookingConfirmationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final submitBtn = find.widgetWithText(ElevatedButton, 'Xác nhận đặt lịch');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.submitCalls, 1);
    expect(find.text('Đang chờ Chuyên viên Hoa xác nhận'), findsOneWidget);
    expect(find.textContaining('Thời gian phản hồi còn'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
}
