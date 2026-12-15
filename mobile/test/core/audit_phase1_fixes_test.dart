import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/presentation/widgets/detail/customer_order_info_cards.dart';

class _ControlledFakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};
  Completer<void>? pendingWrite;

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
    if (key == 'access_token' && pendingWrite != null) {
      await pendingWrite!.future;
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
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
    return values[key];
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
    values.remove(key);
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
    values.clear();
  }

  @override
  Future<Map<String, String>> readAll({
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return Map<String, String>.from(values);
  }
}

void main() {
  test(
    'SecureStorageService does not repopulate stale access token cache after clearAll',
    () async {
      final fake = _ControlledFakeSecureStorage();
      final service = SecureStorageService(fake);

      fake.pendingWrite = Completer<void>();
      final writeFuture = service.saveAccessToken('stale-token');

      await service.clearAll();
      fake.pendingWrite!.complete();
      await writeFuture;

      // Clear storage directly to prove we're checking the in-memory cache too.
      fake.values.clear();
      expect(await service.getAccessToken(), isNull);
    },
  );

  testWidgets(
    'OrderSummaryCard converts UTC scheduledAt to local time and includes accepted add-on duration',
    (tester) async {
      final utcScheduled = DateTime.utc(2026, 6, 10, 3, 30);
      final order = CustomerOrderEntity.fromJson({
        'id': 'order-12345678',
        'status': 'ACCEPTED',
        'bookingType': 'SCHEDULED',
        'scheduledAt': utcScheduled.toIso8601String(),
        'expectedEndAt': utcScheduled
            .add(const Duration(minutes: 75))
            .toIso8601String(),
        'serviceName': 'Massage thư giãn',
        'durationMinutes': 60,
        'servicePriceAmount': 200000,
        'travelFeeAmount': 20000,
        'totalAmount': 270000,
        'currencyCode': 'VND',
        'addressLine': '123 Lê Lợi',
        'contactName': 'Nguyễn Văn A',
        'contactPhone': '0901234567',
        'createdAt': utcScheduled.toIso8601String(),
        'updatedAt': utcScheduled.toIso8601String(),
        'addOns': [
          {
            'id': 'addon-1',
            'providerServiceId': 'ps-1',
            'serviceName': 'Đá nóng',
            'status': 'ACCEPTED',
            'priceAmount': 50000,
            'durationMinutes': 15,
            'commissionAmount': 5000,
            'proposedTotalAmount': 270000,
            'proposedEndAt': utcScheduled
                .add(const Duration(minutes: 75))
                .toIso8601String(),
            'expiresAt': utcScheduled
                .add(const Duration(minutes: 10))
                .toIso8601String(),
            'createdAt': utcScheduled.toIso8601String(),
          },
        ],
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  OrderSummaryCard(order: order),
                  CustomerOrderPricingCard(order: order),
                ],
              ),
            ),
          ),
        ),
      );

      final expectedLocalTime = AppDateFormats.hmDashDmy.format(
        utcScheduled.toLocal(),
      );
      expect(find.text(expectedLocalTime), findsOneWidget);
      expect(find.text('75 phút'), findsOneWidget);
      expect(find.textContaining('Đá nóng (phát sinh)'), findsOneWidget);
    },
  );
}
