import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/firebase/push_routing.dart';
import 'package:vyapaar/core/firebase/update_checker.dart';

void main() {
  group('routeForPush (Android handleNotificationNavigation)', () {
    test('Transaction → Transaction tab (case-insensitive)', () {
      expect(routeForPush({'redirectTo': 'transaction'})?.route, Routes.transactions);
    });

    test('Settlement → report screen with the file URL', () {
      final r = routeForPush({'redirectTo': 'Settlement', 'settlementUrl': 'https://x.test/s.pdf'});
      expect(r?.route, Routes.requestReport);
      expect(r?.extra, 'https://x.test/s.pdf');
    });

    test('payment / unknown pushes open nothing', () {
      expect(routeForPush({'message': 'Received Rs 100'}), isNull);
      expect(routeForPush({'redirectTo': 'Other'}), isNull);
    });
  });

  group('UpdateChecker.needsUpdate (Android ForceUpdateChecker)', () {
    test('only when mandatory and remote code is newer', () {
      expect(UpdateChecker.needsUpdate(mandatory: true, remoteCode: '52', buildNumber: 51), isTrue);
      expect(UpdateChecker.needsUpdate(mandatory: true, remoteCode: '51', buildNumber: 51), isFalse);
      expect(UpdateChecker.needsUpdate(mandatory: false, remoteCode: '99', buildNumber: 51), isFalse);
      expect(UpdateChecker.needsUpdate(mandatory: true, remoteCode: 'junk', buildNumber: 51), isFalse);
    });
  });
}
