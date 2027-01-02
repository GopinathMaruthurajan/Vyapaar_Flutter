// Screenshot ("golden") tests for the redesigned screens, rendered with real fonts and sample
// data. Regenerate after intentional UI changes:
//   flutter test test/goldens --update-goldens
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/app/router.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/core/theme/app_theme.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/features/risk_hold/risk_case_args.dart';
import 'package:vyapaar/features/transactions/detail_args.dart';
import 'package:vyapaar/features/transactions/txn_widgets.dart' show totalClock;

import '../risk_fixtures.dart';

const _profile = '{"status":"OK","data":{"merchantName":"Vasanth & Co","mobileNo":"9876543210",'
    '"email":"test.user@gmail.com","merchantAddress":"1st Floor, Lorem Ipsum Dolor Sit,\\nChennai - 600 001.",'
    '"accountNo":"123456789012456","bankName":"Indian Overseas Bank","branch":"Texco Srinagar Colony Chennai",'
    '"ifscCode":"IOBA0001643","language":"English","speakOutEnable":true,'
    '"tidList":[{"tid":"BEQ18843","mid":"M1"},{"tid":"BEQ18845","mid":"M1"}],'
    '"vpaList":[{"vpa":"vasanth@okicici"}]}}';

const _monoProfile = '{"status":"OK","data":{"merchantName":"Skilworth Technologies Private Ltd",'
    '"mobileNo":"9876543210","tidList":[{"tid":"BEQ13756","mid":"M1"}],"vpaList":[]}}';

bool monoProfile = false;

const _managerProfile = '{"status":"OK","data":{"merchantName":"Vasanth & Co","mobileNo":"9876543211",'
    '"role":"MANAGER","userName":"Ravi Kumar","accessType":"SELECTED",'
    '"tidList":[{"tid":"BEQ18843","mid":"M1"}],"vpaList":[]}}';

bool managerProfile = false;

const _users = '{"status":"OK","data":{"limit":10,"users":['
    '{"id":"1","name":"Ravi Kumar","mobileNo":"9876500001","role":"MANAGER","accessType":"ALL",'
    '"status":"ACTIVE","addedOn":"2026-12-01T11:20:00","addedBy":"Vasanth & Co"},'
    '{"id":"2","name":"Priya Sharma","mobileNo":"9876500002","role":"MANAGER","accessType":"SELECTED",'
    '"tidList":["BEQ18843","BEQ18845"],"vpaList":["vasanth@okicici"],'
    '"status":"INACTIVE","addedOn":"2026-12-02T11:20:00","addedBy":"Vasanth & Co"}]}}';

const _summary = '{"status":"OK","data":{'
    '"tid":[{"todaySum":258234,"todayCount":12,"yesterdaySum":344159,"yesterdayCount":20}],'
    '"staticQR":[{"todaySum":8234,"todayCount":4,"yesterdaySum":10959,"yesterdayCount":6}],'
    '"lastFiveTxnAmount":['
    '{"terminalId":"BEQ18845","mti":"0200","txnType":"00","txnResponseCode":"05","bin":"411111",'
    '"txnAmount":"1499","txnTime":"222700","responseReceivedTime":"14 Oct 2026 10.27 PM"},'
    '{"terminalId":"BEQ18851","mti":"0200","txnType":"00","txnResponseCode":"00","bin":"999999",'
    '"txnAmount":"245000","txnTime":"222500","responseReceivedTime":"14 Oct 2026 10.25 PM"}],'
    '"lastFiveTxnAmountForQr":[{"customerVpa":"vasanth@okicici","transactionAmount":"56500",'
    '"gatewayResponseCode":"00","transactionTimestamp":"2026-10-14T22:30:00+05:30"}]}}';

String _posList() {
  final now = DateTime.now();
  String day(DateTime d, String t) => '${DateFormat('dd MMM yyyy').format(d)} $t';
  final y = now.subtract(const Duration(days: 1));
  Map<String, Object> row(String card, String bin, String time, num amt, String code,
          {String mti = '0200', String type = '00', num add = 0, required String when}) =>
      {
        'maskedCardNumber': card, 'bin': bin, 'txnTime': time, 'txnAmount': amt, 'txnResponseCode': code,
        'mti': mti, 'txnType': type, 'txnAdditionalAmount': add, 'responseReceivedTime': when,
        'terminalId': 'BEQ18843', 'rRNumber': '123',
      };
  final rows = [
    row('4111XXXXXXXX1245', '411111', '103012', 1030, '00', when: day(now, '10.30 AM')),
    row('3782XXXXXXX2268', '999999', '103644', 245121, '00', when: day(now, '10.36 AM')),
    row('4111XXXXXXXX2879', '411111', '103824', 0, '00', type: '02', add: 45121.59, when: day(now, '10.38 AM')),
    row('6521XXXXXXXX9991', '652150', '104058', 999, '05', when: day(y, '10.40 AM')),
    row('5500XXXXXXXX7533', '550000', '110002', 148500, '05', when: day(y, '11.00 AM')),
    row('arun@oksbi', '', '110502', 500, '00', mti: '0100', when: day(y, '11.05 AM')),
  ];
  return '{"status":"OK","data":{"content":${_json(rows)},"totalElements":10,"last":true}}';
}

String _json(Object o) => const JsonCodecLite().encode(o);

class JsonCodecLite {
  const JsonCodecLite();
  String encode(Object? o) => switch (o) {
        null => 'null',
        num n => '$n',
        bool b => '$b',
        String s => '"${s.replaceAll('"', r'\"')}"',
        List l => '[${l.map(encode).join(',')}]',
        Map m => '{${m.entries.map((e) => '${encode(e.key)}:${encode(e.value)}').join(',')}}',
        _ => '"$o"',
      };
}

const _chargeSlip = '{"status":"OK","data":[{"merchant_NAME":"BIJLIPAY Skillworth Technologies Limited",'
    '"location":"S No7 GR FL GTB NGR DL","txn_DATE":"03/05/2025","txn_TIME":"123652","mid":"532475006540030",'
    '"tid":"TID70042","batch_NUMBER":"000001","invoice_NUMBER":"000003","txn_TYPE":"SALE",'
    '"card_MASKED":"************1245","mode":"CHIP","card_TYPE":"VISA","application_NAME":"VISA",'
    '"application_ID":"A0000000025010801","txn_CERTIFICATE":"052B5820B7FC0E68","tvr":"0200118000","tsi":"F800",'
    '"rrn":"422509829791","auth_CODE":"123456","txn_AMOUNT_SALE":"000000103000","bank_LOGO_ID":"BIJLI",'
    '"receipt_FOOTER1":"AEIPS23VER2.0","card_HOLDER_NAME":"","application_VERSION":"1.0.87"}]}';

const _reports = '{"status":"OK","data":{"content":['
    '{"tid":"TID14453","fromDate":"01-10-2024","toDate":"15-10-2024","fileExist":true,"fileType":"excel"},'
    '{"tid":"","vpa":"staticqr@axisbank","fromDate":"01-10-2024","toDate":"31-10-2024","fileExist":true},'
    '{"tid":"TID12458","fromDate":"01-09-2024","toDate":"30-09-2024","fileExist":false}],"last":true}}';

class _FakeServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    final p = o.path;
    final body = p.startsWith('auth/user/profile')
        ? (managerProfile ? _managerProfile : monoProfile ? _monoProfile : _profile)
        : p.startsWith('auth/merchant-users')
        ? _users
        : p.startsWith('txn/fetch-transaction-summary')
            ? _summary
            : p.startsWith('txn/get-pos-transaction-pageable')
                ? _posList()
                : p.startsWith('txn/get-pos-transaction-amount')
                    ? '{"status":"OK","data":{"amount":291651.59}}'
                    : p.startsWith('txn/getQrTransaction-pageable')
                        ? '{"status":"OK","data":{"content":[],"totalElements":9,"last":true}}'
                        : p.startsWith('txn/get-chargeslip-data')
                            ? _chargeSlip
                            : p.startsWith('txn/getSettlementReportData')
                                ? _reports
                                    : '{"status":"OK","data":0}';
    return ResponseBody.fromString(body, 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _loadFonts() async {
  final loader = FontLoader('Montserrat');
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    if (!f.path.contains('italic')) loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await loader.load();
  // Material icons for the icon glyphs.
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

Dio _riskDio() => Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = FakeRiskServer();

Future<void> _pumpApp(WidgetTester tester, String location, {Object? extra}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  Intl.defaultLocale = 'en_US';
  SharedPreferences.setMockInitialValues({
    PrefKeys.isOnboardingCompleted: true,
    PrefKeys.loggedIn: true,
    PrefKeys.mobileNo: '9876543210',
    PrefKeys.merchantName: 'Vasanth & Co',
  });
  FlutterSecureStorage.setMockInitialValues({PrefKeys.accessKey: 'token'});
  final storage = await AppStorage.create();
  final client = ApiClient(
    baseUrl: 'https://example.test/',
    token: () => 'token',
    deviceToken: () => '',
    dio: Dio()..httpClientAdapter = _FakeServer(),
  );
  final container = ProviderContainer(overrides: [
    appStorageProvider.overrideWithValue(storage),
    vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
    riskTokenManagerProvider.overrideWith((ref) => RiskTokenManager(ref, tokenDio: _riskDio())),
    riskApiProvider.overrideWith((ref) => RiskApi(ref.watch(riskTokenManagerProvider), dio: _riskDio())),
  ]);
  addTearDown(container.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (_, ref, _) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: ref.watch(routerProvider),
      ),
    ),
  ));
  await tester.pump(const Duration(seconds: 4)); // splash → home
  container.read(routerProvider).go(location, extra: extra);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  // Image.asset decodes asynchronously; finish decoding before the screenshot.
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
}

void main() {
  setUpAll(_loadFonts);
  setUp(() => totalClock = () => DateTime(2026, 10, 16));

  testWidgets('home', (tester) async {
    await _pumpApp(tester, Routes.home);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('home.png'));
  });

  testWidgets('home mono', (tester) async {
    monoProfile = true;
    addTearDown(() => monoProfile = false);
    await _pumpApp(tester, Routes.home);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('home_mono.png'));
  });

  testWidgets('transactions', (tester) async {
    await _pumpApp(tester, Routes.transactions);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('transactions.png'));
  });

  testWidgets('charge slip', (tester) async {
    await _pumpApp(tester, Routes.transactionDetail,
        extra: const PosDetailArgs(tid: 'TID70042', rrn: '422509829791', status: 'Success', txnType: '00'));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('charge_slip.png'));
  });

  testWidgets('static qr detail', (tester) async {
    await _pumpApp(tester, Routes.staticQrTransactionDetail,
        extra: const StaticQrDetailArgs(
          dateAndTime: '2025-02-20T10:30:12+05:30',
          transactionId: 'GTZ223774815005',
          amount: '1030',
          creditVpa: 'staticbpdcb.a000000000010010@axisbank',
          customerVpa: 'surya.mech137-2@okhdfcbank',
          rrn: '505110293847',
        ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('static_qr_detail.png'));
  });

  testWidgets('reports', (tester) async {
    await _pumpApp(tester, Routes.reports);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('reports.png'));
  });

  testWidgets('request report', (tester) async {
    await _pumpApp(tester, Routes.requestReport);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('request_report.png'));
  });

  testWidgets('notifications', (tester) async {
    await _pumpApp(tester, Routes.notifications);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('notifications.png'));
  });

  testWidgets('risk hold', (tester) async {
    await _pumpApp(tester, Routes.riskHold);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('risk_hold.png'));
  });

  testWidgets('risk case details', (tester) async {
    await _pumpApp(tester, Routes.riskCase, extra: const RiskCaseArgs(caseId: 'RH1', tid: '16778559'));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('risk_case.png'));
    // Let the RISK_DETAIL_VIEWED request (sent on open) finish.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  });

  testWidgets('profile', (tester) async {
    await _pumpApp(tester, Routes.profile);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('profile.png'));
  });

  for (final (name, route, extra) in [
    ('manage_users', Routes.manageUsers, null),
    ('user_details', Routes.userDetails, '2'),
    ('edit_user', Routes.editUser, '2'),
  ]) {
    testWidgets(name, (tester) async {
      await _pumpApp(tester, route, extra: extra);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
    });
  }

  for (final (name, route) in [('home_manager', Routes.home), ('profile_manager', Routes.profile)]) {
    testWidgets(name, (tester) async {
      managerProfile = true;
      addTearDown(() => managerProfile = false);
      await _pumpApp(tester, route);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
    });
  }

  testWidgets('onboarding', (tester) async {
    await _pumpApp(tester, Routes.onboarding);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('onboarding.png'));
  });
}
