import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/main.dart';

void main() {
  testWidgets('app starts without errors and keeps the saved device token', (tester) async {
    SharedPreferences.setMockInitialValues({PrefKeys.deviceToken: 'saved-fcm-token'});
    FlutterSecureStorage.setMockInitialValues({});
    final storage = await AppStorage.create();
    final container = ProviderContainer(overrides: [appStorageProvider.overrideWithValue(storage)]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const VyapaarApp()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4)); // past the splash delay

    expect(tester.takeException(), isNull);
    expect(container.read(deviceTokenProvider), 'saved-fcm-token');
  });
}
