import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/theme/app_theme.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/data/models/auth_profile.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/data/session.dart';
import 'package:vyapaar/features/home/home_screen.dart';

import 'risk_fixtures.dart';

const _longTid = 'TID-WITH-A-VERY-LONG-NAME-0002';

class _SummaryServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    final request = '${o.uri} ${jsonEncode(o.data)}';
    final bad = request.contains('BAD');
    final body = {
      'status': bad ? 'ERROR' : 'OK',
      'message': 'Failed',
      'data': bad
          ? null
          : {
              'tid': [
                {'todaySum': request.contains('T1') ? 123 : 0, 'yesterdaySum': 0},
              ],
              'lastFiveTxnAmount': [
                if (request.contains('T1'))
                  {
                    'terminalId': 'T1', 'mti': '0100', 'txnType': '00', 'txnResponseCode': '00',
                    'txnAmount': '1500', 'txnTime': '100000', 'responseReceivedTime': '01 May 2024 10.00 AM',
                  },
              ],
            },
    };
    return ResponseBody.fromString(jsonEncode(body), bad ? 500 : 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Dio _riskDio() => Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = FakeRiskServer();

void main() {
  // Real font: the placeholder test font is wider and overflows the cards.
  setUpAll(() async {
    final font = FontLoader('Montserrat');
    for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
      if (!f.path.contains('italic')) font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await font.load();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpHome(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('PonnamKarthik/fluttertoast'),
      (_) async => true,
    );
    tester.view.physicalSize = const Size(1170, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final storage = (await tester.runAsync(AppStorage.create))!;
    final client = ApiClient(
      baseUrl: 'https://example.test/',
      token: () => 'token',
      deviceToken: () => '',
      dio: Dio()..httpClientAdapter = _SummaryServer(),
    );
    final c = ProviderContainer(
      overrides: [
        appStorageProvider.overrideWithValue(storage),
        vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
        riskTokenManagerProvider.overrideWith((ref) => RiskTokenManager(ref, tokenDio: _riskDio())),
        riskApiProvider.overrideWith((ref) => RiskApi(ref.watch(riskTokenManagerProvider), dio: _riskDio())),
      ],
    );
    addTearDown(c.dispose);
    c.read(profileProvider.notifier).set(
      ProfileData.fromJson({
        'tidList': [
          for (final t in ['T1', _longTid, 'BAD']) {'tid': t, 'mid': 'M1'},
        ],
        'vpaList': [
          {'vpa': 'shop@axis'},
        ],
      }),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(theme: AppTheme.light, home: const Scaffold(body: HomeScreen())),
      ),
    );
    await settle(tester);
  }

  Finder amount(String text) => find.textContaining(text, findRichText: true);

  Future<void> pick(WidgetTester tester, String current, String next) async {
    await tester.tap(find.text(current).first);
    await settle(tester);
    await tester.tap(find.text(next).last);
    await settle(tester);
  }

  testWidgets('a TID without transactions keeps the section with "No Record Found"', (tester) async {
    await pumpHome(tester);
    expect(amount('123'), findsOneWidget);
    expect(find.text('No Record Found'), findsNothing);

    await pick(tester, 'T1', _longTid);
    expect(find.text('Recent Transactions'), findsOneWidget);
    expect(find.text('No Record Found'), findsOneWidget);
    expect(amount('123'), findsNothing);
  });

  testWidgets("a failed summary clears the previous TID's figures", (tester) async {
    await pumpHome(tester);
    await pick(tester, 'T1', 'BAD');
    expect(amount('123'), findsNothing);
    expect(find.text('No Record Found'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the toast time out
  });

  testWidgets('the TID dropdown widens to show the longest TID in full, on screen', (tester) async {
    await pumpHome(tester);
    final field = tester.getSize(find.ancestor(of: find.text('T1').first, matching: find.byType(InputDecorator)));
    await tester.tap(find.text('T1').first);
    await settle(tester);
    final row = find.ancestor(of: find.text(_longTid), matching: find.byType(InkWell)).first;
    expect(tester.getSize(row).width, greaterThan(field.width));
    expect(tester.getRect(row).right, lessThanOrEqualTo(390));
    expect(tester.renderObject<RenderParagraph>(find.text(_longTid)).didExceedMaxLines, isFalse);
  });
}
