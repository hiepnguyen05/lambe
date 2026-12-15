import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/shared/address/application/address_notifier.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/address/domain/repositories/address_repository.dart';
import 'package:mobile/features/shared/address/presentation/screens/address_list_screen.dart';
import 'package:mobile/features/shared/address/presentation/screens/edit_address_screen.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/profile/presentation/screens/edit_profile_screen.dart';

class _FakeAuthRepo implements AuthRepository {
  final UserEntity user;
  _FakeAuthRepo(this.user);

  @override
  Future<UserEntity?> getCurrentUser() async => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAddressRepo implements AddressRepository {
  final List<AddressEntity> items;
  String? lastDefaultId;

  _FakeAddressRepo(this.items);

  @override
  Future<List<AddressEntity>> getAddresses() async => items;

  @override
  Future<AddressEntity> setDefaultAddress(String id) async {
    lastDefaultId = id;
    return items.firstWhere((e) => e.id == id).copyWith(isDefault: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'EditProfileScreen renders identity card, gender selector, phone, and fits 320px without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const user = UserEntity(
        id: 'u-1',
        fullName: 'Nguyễn Minh Anh',
        phone: '0912345678',
        gender: 'FEMALE',
        roles: ['CUSTOMER'],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_FakeAuthRepo(user)),
          ],
          child: const MaterialApp(home: EditProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thông tin cá nhân'), findsOneWidget);
      expect(find.text('Nguyễn Minh Anh'), findsWidgets);
      expect(find.text('0912345678'), findsWidgets);
      expect(find.text('Đổi ảnh đại diện'), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);
      expect(find.text('Nam'), findsOneWidget);
      expect(find.text('Nữ'), findsOneWidget);
      expect(find.text('Khác'), findsOneWidget);
      expect(find.text('Lưu thay đổi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AddressListScreen renders clean address cards with inline actions and zero 320px overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeAddressRepo([
        const AddressEntity(
          id: 'addr-1',
          type: 'HOME',
          label: 'Nhà riêng',
          addressLine: '123 Nguyễn Huệ, Bến Nghé, Quận 1, TP.HCM',
          contactName: 'Nguyễn Minh Anh',
          contactPhone: '0912345678',
          note: 'Gọi trước khi đến',
          isDefault: true,
        ),
        const AddressEntity(
          id: 'addr-2',
          type: 'WORK',
          label: 'Văn phòng',
          addressLine: '45 Lê Lợi, Quận 1, TP.HCM',
          contactName: 'Nguyễn Minh Anh',
          contactPhone: '0912345678',
          isDefault: false,
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            addressNotifierProvider.overrideWith((ref) => AddressNotifier(repo)),
          ],
          child: const MaterialApp(home: AddressListScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sổ địa chỉ'), findsOneWidget);
      expect(find.text('Nhà riêng'), findsOneWidget);
      expect(find.text('Mặc định'), findsOneWidget);
      expect(find.text('Đặt mặc định'), findsOneWidget);
      expect(find.text('Sửa'), findsNWidgets(2));
      expect(find.text('Xóa'), findsNWidgets(2));
      expect(find.text('Thêm địa chỉ mới'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Đặt mặc định'));
      await tester.pumpAndSettle();
      expect(repo.lastDefaultId, 'addr-2');
    },
  );

  testWidgets(
    'EditAddressScreen renders grouped form cards cleanly on 320px width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const user = UserEntity(
        id: 'u-1',
        fullName: 'Nguyễn Minh Anh',
        phone: '0912345678',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_FakeAuthRepo(user)),
          ],
          child: const MaterialApp(home: EditAddressScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thêm địa chỉ mới'), findsOneWidget);
      expect(find.text('Thông tin người đặt'), findsOneWidget);
      expect(find.text('Loại địa chỉ'), findsOneWidget);
      expect(find.text('Nhà'), findsOneWidget);
      expect(find.text('Công ty'), findsOneWidget);
      expect(find.text('Khác'), findsOneWidget);
      expect(find.text('Lưu địa chỉ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
