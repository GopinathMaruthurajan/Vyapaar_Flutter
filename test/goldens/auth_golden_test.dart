// Screenshot tests for the auth screens at the reference phone size (720×1600 px @1.85x, like the reference phone).
// Regenerate after intentional UI changes: flutter test test/goldens --update-goldens
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/theme/app_theme.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/features/auth/login_screen.dart';
import 'package:vyapaar/features/auth/request_otp_screen.dart';

class _UserNotFound implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async =>
      ResponseBody.fromString('{"status":"BAD_REQUEST","message":"User not found"}', 400, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });

  @override
  void close({bool force = false}) {}
}

Future<void> _fonts() async {
  final loader = FontLoader('Montserrat');
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    if (!f.path.contains('italic')) loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(720, 1600);
  tester.view.devicePixelRatio = 1.85; // density measured from the reference screenshots
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final storage = await AppStorage.create();
  final client = ApiClient(
    baseUrl: 'https://example.test/',
    token: () => '',
    deviceToken: () => '',
    dio: Dio()..httpClientAdapter = _UserNotFound(),
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      appStorageProvider.overrideWithValue(storage),
      vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => screen)]),
    ),
  ));
  await tester.pump();
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
}

void main() {
  setUpAll(_fonts);

  testWidgets('login', (t) async {
    await _pump(t, const LoginScreen());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('login.png'));
  });

  testWidgets('sign up', (t) async {
    await _pump(t, const RequestOtpScreen.register());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('signup.png'));
  });

  testWidgets('forgot pin', (t) async {
    await _pump(t, const RequestOtpScreen.forgotPin());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('forgot_pin.png'));
  });

  testWidgets('unrecognized number dialog', (t) async {
    await _pump(t, const LoginScreen());
    await t.enterText(find.byType(TextField), '9566222249');
    await t.pump();
    await t.tap(find.text('CONTINUE'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('login_unrecognized.png'));
  });
}
