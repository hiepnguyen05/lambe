import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/income/domain/sepay_checkout_url.dart';

void main() {
  const topUpId = '3cb05c36-704e-449c-8b31-58ed758fd042';
  const path = '/api/payments/sepay/checkout/$topUpId';
  const localApi = 'http://localhost:5000/api';
  const checkoutOrigin = 'https://lambe.example.test';

  bool allowed(
    String url, {
    String api = localApi,
    String origin = checkoutOrigin,
  }) {
    return isTrustedSePayCheckout(
      Uri.parse(url),
      topUpId: topUpId,
      apiBaseUrl: api,
      publicCheckoutOrigin: origin,
    );
  }

  test('allows the configured HTTPS checkout for local USB connections', () {
    expect(allowed('$checkoutOrigin$path'), isTrue);
  });

  test('allows checkout on the HTTPS API origin without an override', () {
    expect(
      allowed('$checkoutOrigin$path', api: '$checkoutOrigin/api', origin: ''),
      isTrue,
    );
  });

  test('rejects a different host, insecure scheme, path, or top-up ID', () {
    for (final url in [
      'https://lambe.example.test.evil.test$path',
      'https://other.example.test$path',
      'http://lambe.example.test$path',
      'https://lambe.example.test@other.example.test$path',
      '$checkoutOrigin/api/payments/sepay/checkout/another-id',
      '$checkoutOrigin$path?redirect=https://other.example.test',
      '$checkoutOrigin$path#other',
    ]) {
      expect(allowed(url), isFalse, reason: url);
    }
  });
}
