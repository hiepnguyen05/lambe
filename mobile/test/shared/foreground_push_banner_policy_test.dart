import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/shared/notifications/presentation/push_notification_coordinator.dart';

void main() {
  test('never enables foreground bottom SnackBar banners for any push type', () {
    for (final data in const [
      {'entityType': 'ORDER', 'event': 'ORDER_REQUESTED'},
      {'entityType': 'ORDER', 'event': 'ORDER_ACCEPTED'},
      {'entityType': 'ORDER', 'event': 'ORDER_ADD_ON_REQUESTED'},
      {'entityType': 'ORDER', 'event': 'ORDER_ADD_ON_ACCEPTED'},
      {'entityType': 'CHAT'},
      {'entityType': 'FEED_NOTICE'},
    ]) {
      expect(PushNotificationCoordinator.shouldShowForegroundBanner(data), isFalse);
    }
  });
}
