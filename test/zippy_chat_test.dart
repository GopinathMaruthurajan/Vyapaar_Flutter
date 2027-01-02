import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/app/router.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/core/theme/app_theme.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'risk_fixtures.dart';

const _zippy = 'https://test-zippy.bijlipay.co.in/';

class _Server implements HttpClientAdapter {
  final calls = <String>[];
  int tokenStatus = 200;
  String tokenBody = '{"status":"OK","message":"success","data":"aa.bb.cc"}';

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    calls.add('${o.method} ${o.path}');
    final isToken = o.path == 'txn/zippy-token';
    return ResponseBody.fromString(
      isToken ? tokenBody : '{"status":"OK","data":{"content":[],"last":true}}',
      isToken ? tokenStatus : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _WebPlatform extends WebViewPlatform {
  final loads = <String>[];
  final scripts = <String>[];
  bool cacheCleared = false;
  late _Delegate delegate;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _Controller(params, this);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      delegate = _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _Widget(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.web) : super.implementation();
  final _WebPlatform web;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async => web.loads.add(params.uri.toString());
  @override
  Future<void> runJavaScript(String javaScript) async => web.scripts.add(javaScript);
  @override
  Future<void> clearCache() async => web.cacheCleared = true;
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  late PageEventCallback started, finished;
  late WebResourceErrorCallback error;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async => started = onPageStarted;
  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async => finished = onPageFinished;
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async => error = onWebResourceError;

  void fail({required bool mainFrame}) =>
      error(WebResourceError(errorCode: -2, description: 'offline', isForMainFrame: mainFrame));
}

class _Widget extends PlatformWebViewWidget {
  _Widget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: Key('web'));
}

Future<void> _settle(WidgetTester tester) async {
  // Not pumpAndSettle: the loader animation never ends.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late _Server server;
  late _WebPlatform web;
  late ProviderContainer container;

  String location() => container.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  /// The whole app on the Support tab, with the chat open.
  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({PrefKeys.isOnboardingCompleted: true, PrefKeys.loggedIn: true});
    FlutterSecureStorage.setMockInitialValues({PrefKeys.accessKey: 'token'});
    final client = ApiClient(
      baseUrl: 'https://example.test/',
      token: () => 'token',
      deviceToken: () => '',
      dio: Dio()..httpClientAdapter = server,
    );
    Dio riskDio() =>
        Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = FakeRiskServer();
    final storage = await AppStorage.create();
    container = ProviderContainer(
      overrides: [
        appStorageProvider.overrideWithValue(storage),
        vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
        riskTokenManagerProvider.overrideWith((ref) => RiskTokenManager(ref, tokenDio: riskDio())),
        riskApiProvider.overrideWith((ref) => RiskApi(ref.watch(riskTokenManagerProvider), dio: riskDio())),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (_, ref, _) => MaterialApp.router(theme: AppTheme.light, routerConfig: ref.watch(routerProvider)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 4)); // splash → home
    container.read(routerProvider).go(Routes.support);
    await _settle(tester);
    await tester.tap(find.byTooltip('Chat with us'));
    await _settle(tester);
  }

  setUp(() {
    server = _Server();
    web = _WebPlatform();
    WebViewPlatform.instance = web;
  });

  testWidgets('logs the merchant in with a fresh token each time and cleans up on close', (tester) async {
    await openChat(tester);
    expect(server.calls, contains('POST txn/zippy-token'));
    expect(web.loads, ['$_zippy#oauth_token=aa.bb.cc']);
    expect(find.text('Chat Support'), findsOneWidget);

    web.delegate.started('https://elsewhere.test/');
    expect(web.scripts, isEmpty, reason: 'the token must not reach another site');
    web.delegate.started(web.loads.single);
    expect(web.scripts, ['window.ZIPPY_OAUTH_TOKEN = "aa.bb.cc";']);

    await tester.tapAt(const Offset(200, 20)); // outside the sheet
    await _settle(tester);
    expect(find.text('Chat Support'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await _settle(tester);
    expect(find.text('Chat Support'), findsNothing);
    expect(web.loads.last, 'about:blank');
    expect(web.cacheCleared, isTrue);
    expect(location(), Routes.support);

    await tester.tap(find.byTooltip('Chat with us'));
    await _settle(tester);
    expect(server.calls.where((c) => c == 'POST txn/zippy-token'), hasLength(2));
  });

  for (final (name, status, body) in [
    ('the token call fails', 500, '{"message":"boom"}'),
    ('the reply has no token', 200, '{"status":"OK","data":" "}'),
  ]) {
    testWidgets('opens Zippy without auto-login when $name', (tester) async {
      server
        ..tokenStatus = status
        ..tokenBody = body;
      await openChat(tester);
      expect(web.loads, [_zippy]);
      web.delegate.started(_zippy);
      expect(web.scripts, isEmpty);
    });
  }

  testWidgets('a page that fails to load shows Retry, which fetches a new token', (tester) async {
    await openChat(tester);
    web.delegate.fail(mainFrame: false);
    await tester.pump();
    expect(find.text('Retry'), findsNothing, reason: 'a failed image or script is not a failed chat');

    web.delegate.fail(mainFrame: true);
    web.delegate.finished(_zippy); // Android reports this after the error too
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(find.text('Retry'), findsNothing);
    expect(web.loads, hasLength(2));
    expect(server.calls.where((c) => c == 'POST txn/zippy-token'), hasLength(2));
  });

  testWidgets('a tab in the sheet closes the chat and opens that tab', (tester) async {
    await openChat(tester);
    await tester.tap(find.text('Report').hitTestable());
    await _settle(tester);
    expect(find.text('Chat Support'), findsNothing);
    expect(location(), Routes.reports);
  });

  testWidgets('the tabs make way for the keyboard', (tester) async {
    await openChat(tester);
    expect(find.text('Report').hitTestable(), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await _settle(tester);
    expect(find.text('Report').hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an expired session closes the chat through logout', (tester) async {
    server
      ..tokenStatus = 401
      ..tokenBody = '{}';
    final loggedOut = expectLater(unauthorizedEvents.stream, emits(null));
    await openChat(tester);
    await loggedOut;
    expect(web.loads, isEmpty);

    container.read(routerProvider).go(Routes.loginWithPref); // what main.dart does on that event
    await _settle(tester);
    expect(find.text('Chat Support'), findsNothing);
  });
}
