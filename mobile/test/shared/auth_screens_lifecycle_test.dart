import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/network/upload_payload.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/auth/presentation/screens/auth_screen.dart';
import 'package:mobile/features/shared/auth/presentation/screens/complete_registration_screen.dart';
import 'package:mobile/features/shared/auth/presentation/screens/otp_screen.dart';

class _IdleAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async => null;

  @override
  Future<void> sendOtp(
    String phone, {
    required bool isLinking,
    required PhoneCodeSent onCodeSent,
    required PhoneVerificationCompleted onAutoVerified,
    required PhoneVerificationFailed onError,
  }) async {}

  @override
  Future<UserEntity> verifyOtp(
    String verificationId,
    String smsCode, {
    required bool isLinking,
  }) => throw UnimplementedError();

  @override
  Future<UserEntity?> loginWithGoogle() async => null;

  @override
  Future<UserEntity?> loginWithFacebook() async => null;

  @override
  Future<UserEntity> loginWithFirebase(String idToken) =>
      throw UnimplementedError();

  @override
  Future<UserEntity> completeRegistration(
    String registrationToken,
    String fullName,
  ) => throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<UserEntity> updateProfile({String? fullName, String? gender}) =>
      throw UnimplementedError();

  @override
  Future<UserEntity> uploadAvatar(UploadPayload upload) =>
      throw UnimplementedError();
}

void main() {
  testWidgets(
    'OtpScreen cancels autofocus delay timer cleanly when unmounted early',
    (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const OtpScreen(phone: '+84901234567'),
          ),
          GoRoute(
            path: '/done',
            builder: (_, __) => const Scaffold(body: Text('Done')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_IdleAuthRepo()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();

      // Pop / unmount before the 300ms autofocus delay fires.
      router.go('/done');
      await tester.pumpAndSettle();

      // Advance past 300ms — no FocusNode assertion or dangling timer should exist.
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CompleteRegistrationScreen disposes name TextEditingController on unmount',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_IdleAuthRepo()),
          ],
          child: const MaterialApp(
            home: CompleteRegistrationScreen(registrationToken: 'reg-1'),
          ),
        ),
      );
      await tester.pump();

      final textField = tester.widget<TextField>(find.byType(TextField));
      final controller = textField.controller!;

      await tester.pumpWidget(const SizedBox());
      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );

  testWidgets(
    'AuthScreen enables CTA for valid phone and ignores auth errors while OtpScreen is on top',
    (tester) async {
      final repo = _OtpErrorAuthRepo();
      final router = GoRouter(
        initialLocation: '/auth',
        routes: [
          GoRoute(
            path: '/auth',
            builder: (_, __) => const AuthScreen(),
            routes: [
              GoRoute(
                path: 'otp',
                builder: (_, state) =>
                    OtpScreen(phone: state.extra as String? ?? '+84901234567'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '0901234567');
      await tester.pump();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();

      expect(find.byType(OtpScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.pumpAndSettle();

      // Only the active OtpScreen displays the invalid-code error dialog, not AuthScreen behind it.
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text('Mã xác thực không chính xác, vui lòng thử lại.'),
        findsOneWidget,
      );
    },
  );
}

class _OtpErrorAuthRepo extends _IdleAuthRepo {
  @override
  Future<void> sendOtp(
    String phone, {
    required bool isLinking,
    required PhoneCodeSent onCodeSent,
    required PhoneVerificationCompleted onAutoVerified,
    required PhoneVerificationFailed onError,
  }) async {
    onCodeSent('ver-1');
  }

  @override
  Future<UserEntity> verifyOtp(
    String verificationId,
    String smsCode, {
    required bool isLinking,
  }) async {
    throw Exception('invalid-verification-code');
  }
}
