import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_draft_entity.dart';
import 'package:mobile/features/customer/booking/presentation/widgets/config/booking_config_address_section.dart';
import 'package:mobile/features/customer/booking/presentation/widgets/config/booking_config_contact_section.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';

void main() {
  const service = ServiceItemEntity(
    id: 'svc-1',
    code: 'CAT_TOC_NAM_CO_BAN',
    name: 'Cắt Tóc Nam Cơ Bản',
    slug: 'cat-toc-nam-co-ban',
    minPriceAmount: 40000,
    maxPriceAmount: 100000,
    category: ServiceCategorySummaryEntity(
      id: 'cat-1',
      code: 'HAIR_MEN',
      name: 'Tóc Nam',
      slug: 'toc-nam',
    ),
  );

  testWidgets('does not overflow on narrow width when no address is selected', (
    tester,
  ) async {
    const draft = BookingDraftEntity(service: service);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: Padding(
                padding: EdgeInsets.all(10),
                child: BookingConfigAddressSection(draft: draft),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Chọn hoặc thêm địa chỉ đón chuyên viên'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not overflow on narrow width when an address is selected', (
    tester,
  ) async {
    const draft = BookingDraftEntity(
      service: service,
      customerAddressId: 'addr-1',
      selectedAddress: AddressEntity(
        id: 'addr-1',
        label: 'Nhà riêng',
        addressLine: '123 Đường Lê Lợi, Quận 1, TP.HCM',
        latitude: 10.77,
        longitude: 106.70,
        isDefault: true,
      ),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: BookingConfigAddressSection(draft: draft),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Đổi địa chỉ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking contact fields fit narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: BookingConfigContactSection(
                    draft: BookingDraftEntity(service: service),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
