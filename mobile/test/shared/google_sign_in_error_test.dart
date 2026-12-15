import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mobile/features/shared/auth/data/datasources/firebase_auth_identity_datasource.dart';
import 'package:mobile/features/shared/auth/domain/exceptions/auth_flow_exception.dart';

class _FakeFirebaseAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFacebookAuth implements FacebookAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGoogleSignIn implements GoogleSignIn {
  final GoogleSignInException exception;

  _FakeGoogleSignIn(this.exception);

  @override
  Future<GoogleSignInAccount> authenticate({
    List<String> scopeHint = const <String>[],
  }) async {
    throw exception;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Google sign-in returns null when user cancels', () async {
    final ds = FirebaseAuthIdentityDataSource(
      firebaseAuth: _FakeFirebaseAuth(),
      facebookAuth: _FakeFacebookAuth(),
      googleSignIn: _FakeGoogleSignIn(
        const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
      ),
    );

    expect(await ds.signInWithGoogle(), isNull);
  });

  test(
    'Google sign-in throws AuthenticationFailure for configuration or SDK errors',
    () async {
      final ds = FirebaseAuthIdentityDataSource(
        firebaseAuth: _FakeFirebaseAuth(),
        facebookAuth: _FakeFacebookAuth(),
        googleSignIn: _FakeGoogleSignIn(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.clientConfigurationError,
            description: 'Missing SHA-1 fingerprint',
          ),
        ),
      );

      await expectLater(
        ds.signInWithGoogle(),
        throwsA(
          isA<AuthenticationFailure>().having(
            (e) => e.message,
            'message',
            'Missing SHA-1 fingerprint',
          ),
        ),
      );
    },
  );
}

