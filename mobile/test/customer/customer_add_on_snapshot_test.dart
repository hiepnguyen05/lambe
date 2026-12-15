import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/domain/repositories/customer_orders_repository.dart';
import 'package:mobile/features/customer/orders/presentation/providers/customer_orders_providers.dart';
import 'package:mobile/features/customer/orders/presentation/widgets/detail/customer_order_add_ons.dart';
import 'package:mobile/features/shared/order_add_ons/application/order_add_ons_controller.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';
import 'package:mobile/features/shared/order_safety/application/order_safety_controller.dart';

import '../support/add_on_fakes.dart';
import '../support/order_safety_fakes.dart'
    show FakeSafetyRepository;

class _Orders implements CustomerOrdersRepository {
  final reads = <Completer<CustomerOrderEntity>>[];
  @override
  Future<CustomerOrderEntity> getMyOrderById(String id) =>
      reads.removeAt(0).future;
  @override
  dynamic noSuchMethod(Invocation value) => super.noSuchMethod(value);
}

void main() {
  for (final approve in [false, true]) {
    test(
      'older in-flight GET cannot roll back an add-on ${approve ? 'approval' : 'rejection'} ACK',
      () async {
        final repo = _Orders();
        final initial = Completer<CustomerOrderEntity>();
        repo.reads.add(initial);
        final notifier = CustomerOrderDetailNotifier(repo, 'order');
        addTearDown(notifier.dispose);
        final before = CustomerOrderEntity.fromJson(
          orderJson(items: [addOnJson()]),
        );
        initial.complete(before);
        await Future<void>.delayed(Duration.zero);
        final slow = Completer<CustomerOrderEntity>();
        repo.reads.add(slow);
        final pending = notifier.fetchOrder(silent: true);
        final after = CustomerOrderEntity.fromJson({
          ...orderJson(
            items: [addOnJson(status: approve ? 'ACCEPTED' : 'REJECTED')],
          ),
          'totalAmount': approve ? 178000 : 138000,
        });
        notifier.applyServerOrder(after);
        expect(
          notifier.state.order?.addOnSnapshot?.items.single.status,
          approve ? 'ACCEPTED' : 'REJECTED',
        );
        slow.complete(before);
        await pending;
        expect(notifier.state.order?.totalAmount, approve ? 178000 : 138000);
        expect(
          notifier.state.order?.addOnSnapshot?.items.single.status,
          approve ? 'ACCEPTED' : 'REJECTED',
        );
      },
    );
  }

  testWidgets(
    'customer order screen shows only the add-on dialog and no inline proposal card underneath',
    (tester) async {
      final addOnsRepo = FakeAddOnsRepository()
        ..current = orderJson(
          items: [
            addOnJson(expires: DateTime.now().add(const Duration(minutes: 10))),
          ],
        );
      final order = CustomerOrderEntity.fromJson(addOnsRepo.current);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            orderAddOnsProvider.overrideWith(
              (ref, arg) => OrderAddOnsController(
                addOnsRepo,
                arg,
                safetyBlocked: () => false,
              ),
            ),
            orderSafetyProvider.overrideWith(
              (ref, arg) => OrderSafetyController(FakeSafetyRepository(), arg),
            ),
            orderNotificationEventsProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: CustomerOrderAddOns(order: order)),
          ),
        ),
      );

      await tester.pumpAndSettle();
      // Dialog is shown once
      expect(find.text('Đề nghị thêm dịch vụ'), findsOneWidget);
      expect(find.text('Từ chối'), findsOneWidget);
      expect(find.text('Đồng ý'), findsOneWidget);
      // Inline banner/card below is NOT rendered
      expect(find.text('Dịch vụ phát sinh'), findsNothing);
      expect(find.text('Chờ khách phản hồi'), findsNothing);
    },
  );
}
