import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/order_services_list.dart';

void main() {
  group('resolveOrderServiceItems', () {
    test('prefers structured items when provided', () {
      const items = [
        OrderServiceItem('Sơn gel Hàn Quốc', 180000, 40),
        OrderServiceItem('Cắt da dưỡng móng', 80000, 25),
      ];
      final resolved = resolveOrderServiceItems(
        items: items,
        fallbackServiceName: 'Sơn gel Hàn Quốc + Cắt da dưỡng móng',
      );
      expect(resolved, items);
    });

    test('splits legacy concatenated fallbackServiceName on " + "', () {
      final resolved = resolveOrderServiceItems(
        fallbackServiceName: 'Cắt tóc nam + Gội đầu thư giãn + Cạo mặt',
      );
      expect(resolved.map((e) => e.serviceName).toList(), [
        'Cắt tóc nam',
        'Gội đầu thư giãn',
        'Cạo mặt',
      ]);
    });
  });

  group('OrderServicesList', () {
    testWidgets('renders each service as separate list rows instead of A + B', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OrderServicesList(
              items: [
                OrderServiceItem('Sơn gel Hàn Quốc', 180000, 40),
                OrderServiceItem('Cắt da dưỡng móng', 80000, 25),
              ],
              fallbackServiceName: 'Sơn gel Hàn Quốc + Cắt da dưỡng móng',
              showDuration: true,
              showPrice: true,
            ),
          ),
        ),
      );

      expect(find.text('Sơn gel Hàn Quốc + Cắt da dưỡng móng'), findsNothing);
      expect(find.text('Sơn gel Hàn Quốc'), findsOneWidget);
      expect(find.text('Cắt da dưỡng móng'), findsOneWidget);
      expect(find.text('40 phút'), findsOneWidget);
      expect(find.text('25 phút'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('compact mode truncates overflow with +N dịch vụ khác', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OrderServicesList(
              fallbackServiceName: 'DV 1 + DV 2 + DV 3 + DV 4',
              compact: true,
              maxVisible: 2,
            ),
          ),
        ),
      );

      expect(find.text('DV 1 + DV 2 + DV 3 + DV 4'), findsNothing);
      expect(find.text('DV 1'), findsOneWidget);
      expect(find.text('DV 2'), findsOneWidget);
      expect(find.text('DV 3'), findsNothing);
      expect(find.text('+2 dịch vụ khác'), findsOneWidget);
    });
  });
}
