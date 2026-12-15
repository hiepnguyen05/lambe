import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/error/app_failure.dart';
import 'package:mobile/core/routing/app_router.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';

void main() {
  group('authGuardRedirect', () {
    test('redirects protected deep links to /splash while auth is loading', () {
      const loading = AsyncValue<UserEntity?>.loading();

      expect(authGuardRedirect(loading, '/feed/posts/123'), '/splash');
      expect(authGuardRedirect(loading, '/provider/orders/ord-1'), '/splash');
      expect(authGuardRedirect(loading, '/profile'), '/splash');
      expect(authGuardRedirect(loading, '/splash'), isNull);
      expect(authGuardRedirect(loading, '/auth'), isNull);
      expect(authGuardRedirect(loading, '/auth/otp'), isNull);
    });

    test('redirects protected routes to /auth on auth error', () {
      final error = AsyncValue<UserEntity?>.error(
        const ServerFailure('Auth check failed'),
        StackTrace.empty,
      );

      expect(authGuardRedirect(error, '/feed/posts/123'), '/auth');
      expect(authGuardRedirect(error, '/home'), '/auth');
      expect(authGuardRedirect(error, '/auth'), isNull);
      expect(authGuardRedirect(error, '/auth/link-phone'), isNull);
    });

    test('allows NetworkFailure fallback only on home shells, blocks deep links', () {
      final networkError = AsyncValue<UserEntity?>.error(
        const NetworkFailure('Offline'),
        StackTrace.empty,
      );

      expect(authGuardRedirect(networkError, '/home'), isNull);
      expect(authGuardRedirect(networkError, '/provider/home'), isNull);
      expect(authGuardRedirect(networkError, '/provider/orders/1'), '/auth');
      expect(authGuardRedirect(networkError, '/appointments/1'), '/auth');
    });

    test('keeps signed-in user even when profile action errored with previous value', () {
      const user = UserEntity(id: 'u-1');
      final actionError = AsyncValue<UserEntity?>.error(
        const ServerFailure('Save failed'),
        StackTrace.empty,
      ).copyWithPrevious(const AsyncValue.data(user));

      expect(authGuardRedirect(actionError, '/profile/edit'), isNull);
    });
  });
}

