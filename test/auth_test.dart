import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/core/utils/validators.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/features/auth/login_screen.dart';
import 'package:vyapaar/features/splash/splash_screen.dart';

Future<AppStorage> _storage(Map<String, Object> prefs, {String token = ''}) async {
  SharedPreferences.setMockInitialValues(prefs);
  FlutterSecureStorage.setMockInitialValues({if (token.isNotEmpty) PrefKeys.accessKey: token});
  return AppStorage.create();
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final String body;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    paths.add(o.path);
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('startRoute (Android SplashFragment rules)', () {
    test('first launch → onboarding', () async {
      expect(startRoute(await _storage({})), Routes.onboarding);
    });
    test('onboarded, no saved user → login', () async {
      expect(startRoute(await _storage({PrefKeys.isOnboardingCompleted: true})), Routes.login);
    });
    test('saved name + mobile → saved-login screen', () async {
      final s = await _storage({
        PrefKeys.isOnboardingCompleted: true,
        PrefKeys.mobileNo: '9876543210',
        PrefKeys.merchantName: 'Shop',
      });
      expect(startRoute(s), Routes.loginWithPref);
    });
    test('logged in with token → home', () async {
      final s = await _storage(
        {PrefKeys.isOnboardingCompleted: true, PrefKeys.loggedIn: true},
        token: 'abc',
      );
      expect(startRoute(s), Routes.home);
    });
    test('logged-in flag without token is treated as logged out', () async {
      final s = await _storage({PrefKeys.isOnboardingCompleted: true, PrefKeys.loggedIn: true});
      expect(startRoute(s), Routes.login);
    });
  });

  group('AppStorage', () {
    test('token goes to secure storage, logout keeps name/mobile/onboarding', () async {
      final s = await _storage({
        PrefKeys.isOnboardingCompleted: true,
        PrefKeys.mobileNo: '9876543210',
        PrefKeys.merchantName: 'Shop',
        PrefKeys.email: 'a@b.c',
      });
      await s.setAccessToken('tok');
      expect(await s.readSecure(PrefKeys.accessKey), 'tok');

      await s.wipeExcept({PrefKeys.merchantName, PrefKeys.mobileNo, PrefKeys.isOnboardingCompleted});
      expect(s.accessToken, isEmpty);
      expect(await s.readSecure(PrefKeys.accessKey), isNull);
      expect(s.getString(PrefKeys.email), isEmpty);
      expect(s.getString(PrefKeys.mobileNo), '9876543210');
      expect(s.isOnboardingCompleted, isTrue);
    });
  });

  group('Validators', () {
    test('phone', () {
      expect(Validators.phone(''), Validators.invalidPhone);
      expect(Validators.phone('12345'), Validators.invalidPhoneLength);
      expect(Validators.phone('98765abcde'), Validators.invalidPhoneLength);
      expect(Validators.phone('9876543210'), isNull);
    });
    test('pin match', () {
      expect(Validators.pinMatch('1234', ''), Validators.invalidPin);
      expect(Validators.pinMatch('1234', '4321'), Validators.pinMismatch);
      expect(Validators.pinMatch('1234', '1234'), isNull);
    });
    test('mask', () => expect(maskPhoneNumber('9876543210'), '******3210'));
  });

  group('LoginScreen', () {
    Future<_Adapter> pump(WidgetTester tester, _Adapter adapter) async {
      final storage = await _storage({PrefKeys.isOnboardingCompleted: true});
      final client = ApiClient(
        baseUrl: 'https://example.test/',
        token: () => '',
        deviceToken: () => '',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const LoginScreen()),
        GoRoute(path: Routes.loginPin, builder: (_, s) => Text('PIN for ${s.extra}')),
        GoRoute(path: Routes.register, builder: (_, _) => const Text('REGISTER')),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      return adapter;
    }

    testWidgets('Continue is disabled until 10 digits, then verifies and opens PIN screen',
        (tester) async {
      final adapter = await pump(tester, _Adapter(200, '{"status":"OK","message":"ok"}'));

      await tester.enterText(find.byType(TextField), '98765');
      await tester.pump();
      await tester.tap(find.text('CONTINUE'));
      await tester.pump();
      expect(adapter.paths, isEmpty, reason: 'disabled below 10 digits');

      await tester.enterText(find.byType(TextField), '9876543210');
      await tester.pump();
      await tester.tap(find.text('CONTINUE'));
      await tester.pumpAndSettle();

      expect(adapter.paths, ['auth/verify-user']);
      expect(find.text('PIN for 9876543210'), findsOneWidget);
    });

    testWidgets('"User not found" shows the unrecognized-number dialog → Sign Up', (tester) async {
      await pump(tester, _Adapter(400, '{"status":"BAD_REQUEST","message":"User not found"}'));

      await tester.enterText(find.byType(TextField), '9876543210');
      await tester.pump();
      await tester.tap(find.text('CONTINUE'));
      await tester.pumpAndSettle();

      expect(find.text('Oops! Unrecognized Number'), findsOneWidget);
      await tester.tap(find.text('SIGN UP'));
      await tester.pumpAndSettle();
      expect(find.text('REGISTER'), findsOneWidget);
    });
  });
}
