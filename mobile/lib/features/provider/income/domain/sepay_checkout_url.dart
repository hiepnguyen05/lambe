/// Only open the hosted checkout page issued for the current top-up.
///
/// Local USB development uses an explicit HTTPS public origin because its API
/// base URL points at localhost. Deployed HTTPS APIs can use their own origin.
bool isTrustedSePayCheckout(
  Uri url, {
  required String topUpId,
  required String apiBaseUrl,
  String publicCheckoutOrigin = '',
}) {
  final configured = publicCheckoutOrigin.trim();
  final trusted = Uri.tryParse(configured.isEmpty ? apiBaseUrl : configured);
  if (trusted == null ||
      trusted.scheme != 'https' ||
      trusted.host.isEmpty ||
      trusted.userInfo.isNotEmpty ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.origin != trusted.origin ||
      url.hasQuery ||
      url.hasFragment ||
      topUpId.isEmpty) {
    return false;
  }
  return url.path == '/api/payments/sepay/checkout/$topUpId';
}
