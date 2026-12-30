import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/firebase/push_routing.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/data/models/auth_profile.dart';
import 'package:vyapaar/data/risk/risk_activity.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/data/risk/risk_filter.dart';
import 'package:vyapaar/data/risk/risk_models.dart';
import 'package:vyapaar/data/risk/risk_push.dart';
import 'package:vyapaar/data/session.dart';
import 'package:vyapaar/features/risk_hold/risk_case_args.dart';
import 'package:vyapaar/features/risk_hold/risk_case_screen.dart';
import 'package:vyapaar/features/risk_hold/risk_hold_screen.dart';
import 'package:vyapaar/features/risk_hold/risk_widgets.dart';

import 'risk_fixtures.dart';

Future<(ProviderContainer, FakeRiskServer)> _container({
  bool unauthorizedOnce = false,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  FlutterSecureStorage.setMockInitialValues({});
  final storage = await AppStorage.create();
  final server = FakeRiskServer(unauthorizedOnce: unauthorizedOnce);
  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(storage),
      riskTokenManagerProvider.overrideWith((ref) => RiskTokenManager(ref, tokenDio: _dio(server))),
      riskApiProvider.overrideWith((ref) => RiskApi(ref.watch(riskTokenManagerProvider), dio: _dio(server))),
    ],
  );
  addTearDown(container.dispose);
  return (container, server);
}

Dio _dio(FakeRiskServer s) => Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = s;

ProfileData _profile() => ProfileData.fromJson({
  'tidList': [
    {'tid': '16778559', 'mid': '037345000065675'},
    {'tid': '40578667', 'mid': 'M2'},
  ],
});

void main() {
  group('response handling', () {
    test('2xx body → success; empty envelope → empty with message; non-2xx → error', () async {
      final (c, _) = await _container();
      final api = c.read(riskApiProvider);

      final detail = await api.caseDetail('RH1');
      expect(detail, isA<RiskSuccess<RiskCaseDetail>>());
      final d = (detail as RiskSuccess<RiskCaseDetail>).data;
      expect(d.isChargeback, isTrue);
      final step2 = d.timeline.firstWhere((s) => s.stepType == 'DOCUMENT_COLLECTION');
      expect(step2.documents!.single.attachments.single.fileName, 'invoice_oct.pdf');
      expect(step2.documents!.single.uploadAllowed, isTrue);
      expect(d.header!.maxHoldDays, 90);
      expect(d.outcome, isNull, reason: 'missing blocks stay null instead of crashing');

      final empty = await api.reminderPopup();
      expect(empty, isA<RiskEmpty<RiskReminderPopup>>());
      expect((empty as RiskEmpty).code, 'NO_PENDING_REMINDER');

      final error = await api.caseDetail('MISSING');
      expect(error, isA<RiskError<RiskCaseDetail>>());
      expect((error as RiskError).message, 'Risk case not found');
      expect((error as RiskError).httpCode, 404);
    });

    test('paise and dates format like Android', () {
      expect(riskAmount(620000), '6,200.00');
      expect(riskAmount(12345678), '1,23,456.78');
      final d = DateTime(2026, 10, 29, 13, 3);
      expect(riskDay(d), '29th Oct 2026');
      expect(riskDay(DateTime(2025, 4, 23)), '23rd Apr 2025');
      expect(riskDay(DateTime(2025, 4, 11)), '11th Apr 2025');
      expect(riskTime(d), '01:03 PM');
      expect(prettifyCode('CARD_HOLDER_DECLARATION'), 'Card Holder Declaration');
    });

    test('idempotency keys are UUID v4 and unique', () {
      final a = newIdempotencyKey();
      expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(newIdempotencyKey(), isNot(a));
    });
  });

  group('risk token', () {
    test('generated once for the profile MID and reused while valid', () async {
      final (c, server) = await _container();
      c.read(profileProvider.notifier).set(_profile());
      final api = c.read(riskApiProvider);
      await api.reminderPopup();
      await api.reminderPopup();
      expect(server.tokensIssued, 1);
      expect(server.calls.first, 'POST dev/token');
      expect(server.auth, everyElement('Bearer tok1'));
      expect(c.read(riskTokenManagerProvider).merchantId(), '037345000065675');
    });

    test('401 regenerates the token once, retries, and never logs the merchant out', () async {
      final (c, server) = await _container(unauthorizedOnce: true);
      c.read(profileProvider.notifier).set(_profile());
      var loggedOut = false;
      final sub = unauthorizedEvents.stream.listen((_) => loggedOut = true);
      addTearDown(sub.cancel);

      final r = await c.read(riskApiProvider).caseDetail('RH1');
      await Future<void>.delayed(Duration.zero);
      expect(r, isA<RiskSuccess<RiskCaseDetail>>());
      expect(server.tokensIssued, 2);
      expect(server.auth, ['Bearer tok1', 'Bearer tok2']);
      expect(loggedOut, isFalse);
    });

    test('picking a TID with another MID renews the token and is remembered', () async {
      final (c, server) = await _container();
      c.read(profileProvider.notifier).set(_profile());
      final tokens = c.read(riskTokenManagerProvider);
      await tokens.selectMerchant('037345000065675', tid: '16778559');
      expect(server.tokensIssued, 1);
      await tokens.selectMerchant('037345000065675', tid: '16778559');
      expect(server.tokensIssued, 1, reason: 'same MID keeps the token');
      await tokens.selectMerchant('M2', tid: '40578667');
      expect(server.tokensIssued, 2);
      expect(tokens.selectedTid(), '40578667');
      expect(tokens.selectedMid(), 'M2');
      expect(c.read(appStorageProvider).getString(RiskPrefKeys.selectedTid), '40578667');
    });

    test('expired token is regenerated', () async {
      final past = DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch;
      final (c, server) = await _container(
        prefs: {
          RiskPrefKeys.token: 'old',
          RiskPrefKeys.tokenType: 'Bearer',
          RiskPrefKeys.expiresAt: past,
          RiskPrefKeys.tokenMerchantId: 'M2',
          RiskPrefKeys.selectedMid: 'M2',
        },
      );
      await c.read(riskApiProvider).reminderPopup();
      expect(server.tokensIssued, 1);
      expect(server.auth.single, 'Bearer tok1');
    });
  });

  group('cases', () {
    test('allCases loads every page; groups merge per date, newest first', () async {
      final (c, server) = await _container();
      final r = await c.read(riskApiProvider).allCases(status: 'ACTION_PENDING');
      expect(server.calls.where((x) => x.startsWith('GET cases')).length, 2);
      final groups = mergeRiskGroups((r as RiskSuccess<RiskCaseListResponse>).data.groups);
      expect(groups.map((g) => g.date), ['2026-11-04', '2026-04-20', '2026-04-10']);
      expect(groups[1].cases.map((x) => x.caseId), ['RH2', 'RH3']);
    });

    test('list query: holdType ALL, 0-based page, size 50, filter params', () async {
      final (c, server) = await _container();
      final now = DateTime(2026, 11, 4);
      const f = RiskCaseFilter(queues: {RiskQueue.yetToAction}, dateRange: RiskDateRange.last7);
      await c.read(riskApiProvider).cases(queue: f.queue, fromDate: f.fromDate(now), toDate: f.toDate(now));
      expect(
        server.calls.last,
        'GET cases?holdType=ALL&queue=YET_TO_ACTION&fromDate=2026-10-29&toDate=2026-11-04&page=0&size=50',
      );
    });

    test('filter: one queue is sent, both or none are not; count per group', () {
      expect(const RiskCaseFilter(queues: {RiskQueue.pendingWithBijlipay}).queue, 'PENDING_WITH_BIJLIPAY');
      expect(const RiskCaseFilter(queues: {RiskQueue.yetToAction, RiskQueue.pendingWithBijlipay}).queue, isNull);
      expect(RiskCaseFilter.none.queue, isNull);
      expect(const RiskCaseFilter(queues: {RiskQueue.yetToAction}, dateRange: RiskDateRange.today).count, 2);
      final now = DateTime(2026, 11, 4);
      expect(const RiskCaseFilter(dateRange: RiskDateRange.last30).fromDate(now), '2026-10-06');
      final custom = RiskCaseFilter(
        dateRange: RiskDateRange.custom,
        customFrom: DateTime(2026, 10, 1),
        customTo: DateTime(2026, 10, 9),
      );
      expect((custom.fromDate(), custom.toDate()), ('2026-10-01', '2026-10-09'));
    });

    test('terminalId: the Home TID is sent on cases, reminder and notifications; none when not picked', () async {
      final (c, server) = await _container(prefs: {RiskPrefKeys.selectedTid: '16778559'});
      final api = c.read(riskApiProvider);
      await api.cases();
      await api.reminderPopup();
      await api.notifications();
      final calls = server.calls.where((x) => !x.startsWith('POST dev/token')).toList();
      expect(calls[0], startsWith('GET cases?terminalId=16778559&holdType=ALL'));
      expect(calls[1], 'GET reminder-popup?terminalId=16778559');
      expect(calls[2], 'GET notifications?terminalId=16778559&page=0&size=50');

      final (c2, server2) = await _container();
      await c2.read(riskApiProvider).reminderPopup();
      expect(server2.calls.last, 'GET reminder-popup', reason: 'no TID saved: all TIDs of the MID');
    });
  });

  group('step documents (Android ce035c8)', () {
    test('a step without its own documents takes documents.requested[] with the same stepNo', () {
      final d = RiskCaseDetail.fromJson({
        'documents': {
          'requested': [
            {'documentCode': 'INVOICE', 'documentName': 'Invoice', 'stepNo': 2},
            {'documentCode': 'ID_PROOF', 'documentName': 'ID Proof', 'stepNo': 4},
          ],
        },
        'timeline': [
          {'stepNo': 2, 'stepType': 'DOCUMENT_COLLECTION', 'description': 'Upload documents'},
          {'stepNo': 4, 'stepType': 'ADDITIONAL_DOCUMENTS_REQUIRED', 'description': 'More documents needed'},
        ],
      });
      expect(d.documents!.requested.map((x) => x.stepNo), [2, 4]);
      expect(d.timeline.every((s) => s.documents == null), isTrue);
    });
  });

  group('uploads', () {
    test('rejects wrong type, oversize and too many files before sending', () async {
      final (c, server) = await _container();
      final api = c.read(riskApiProvider);
      RiskUploadFile f(String name, String mime, int size) =>
          RiskUploadFile(name: name, bytes: Uint8List(size), mimeType: mime);

      final type = await api.uploadAttachments('RH1', documentCode: 'INVOICE', files: [f('a.gif', 'image/gif', 10)]);
      expect((type as RiskError).code, 'FILE_TYPE_NOT_SUPPORTED');
      final size = await api.uploadAttachments(
        'RH1',
        documentCode: 'INVOICE',
        files: [f('big.pdf', 'application/pdf', 5 * 1024 * 1024 + 1)],
      );
      expect((size as RiskError).code, 'FILE_SIZE_EXCEEDED');
      final many = await api.uploadAttachments(
        'RH1',
        documentCode: 'INVOICE',
        files: List.generate(6, (i) => f('$i.png', 'image/png', 10)),
      );
      expect((many as RiskError).code, 'TOO_MANY_FILES');
      expect(server.calls, isEmpty, reason: 'nothing is sent when a local check fails');
    });

    test('request settlement and refund carry an Idempotency-Key', () async {
      final (c, server) = await _container();
      final keys = <String?>[];
      final dio = _dio(server)
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              keys.add(o.headers['Idempotency-Key'] as String?);
              h.next(o);
            },
          ),
        );
      final api = RiskApi(c.read(riskTokenManagerProvider), dio: dio);
      await api.requestSettlement('RH1');
      await api.cardHolderRefund('RH1', reasonCode: 'DUPLICATE', attachmentIds: ['A1']);
      expect(keys, hasLength(2));
      expect(keys.toSet(), hasLength(2));
      expect(server.calls, containsAll(['POST cases/RH1/request-settlement', 'POST cases/RH1/card-holder-refund']));
    });
  });

  group('push routing', () {
    test('risk push opens the case from caseId or deepLink, else the list', () {
      final byId = routeForPush({'category': 'RISK', 'caseId': 'RH1'});
      expect(byId?.route, Routes.riskCase);
      expect((byId?.extra as RiskCaseArgs).caseId, 'RH1');
      final byLink = routeForPush({'category': 'risk', 'deepLink': 'bijlipayvyapaar://risk/cases/CB%201'});
      expect((byLink?.extra as RiskCaseArgs).caseId, 'CB 1');
      expect(routeForPush({'category': 'RISK'})?.route, Routes.riskHold);
      expect(routeForPush({'redirectTo': 'transaction'})?.route, Routes.transactions);
    });

    test('other key spellings and link forms, without category (Android RiskPush)', () {
      for (final data in [
        {'case_id': 'RH1'},
        {'riskCaseId': 'RH1'},
        {'deep_link': 'bijlipay://risk/case/RH1'},
        {'link': 'https://x.test/Cases/RH1?x=1'},
        {'caseId': ' ', 'deepLink': 'bijlipayvyapaar://risk/cases/RH1'},
      ]) {
        final args = routeForPush(data)?.extra as RiskCaseArgs?;
        expect(args?.caseId, 'RH1', reason: '$data');
        expect(args?.source, RiskActivitySource.push);
      }
      expect(riskCaseIdOf({'link': 'x://case/50%'}), '50%', reason: 'a stray % must not throw');
      expect(riskNotificationIdOf({'notification_id': 'N1'}), 'N1');
      const link = {'deepLink': 'bijlipayvyapaar://risk/cases/RH00000076?nid=NTF00000590'};
      expect((riskCaseIdOf(link), riskNotificationIdOf(link)), ('RH00000076', 'NTF00000590'));
      expect(isRiskPush({'notificationId': 'N1', 'message': 'Received Rs 100'}), isFalse);
    });
  });

  group('data-only pushes', () {
    const push = {
      'category': 'RISK',
      'caseId': 'RH1',
      'notificationType': 'LAST_DAY_REMINDER',
      'title': 'Last day',
      'body': 'Upload documents today',
    };

    test('title and body come from data; one id per case', () {
      final shown = pushDisplay(push);
      expect((shown.title, shown.body), ('Last day', 'Upload documents today'));
      expect(shown.id, pushDisplay({'caseId': 'RH1'}).id);
      expect(shown.id, isNot(pushDisplay({'caseId': 'RH2'}).id));
      expect(pushDisplay({'message': 'Received Rs 100'}), (
        id: 0,
        title: 'Bijlipay Vyapaar New',
        body: 'Received Rs 100',
      ));
    });

    test('the app shows them in the background, but never repeats what the system shows', () {
      expect(needsAppDisplay(push, hasNotificationBlock: false), isTrue);
      expect(needsAppDisplay(push, hasNotificationBlock: true), isFalse);
      expect(needsAppDisplay({'message': 'INR 5 successful in vpa'}, hasNotificationBlock: false), isFalse);
    });

    test('logout removes the device token even though login wiped the stored copy', () async {
      final (c, server) = await _container();
      c.read(profileProvider.notifier).set(_profile());
      await c.read(appStorageProvider).setAccessToken('t');
      c.read(deviceTokenProvider.notifier).set('fcm1');
      await c.read(sessionServiceProvider).logout();
      expect(server.calls, contains('DELETE device-token'));
    });
  });

  group('screens', () {
    Future<FakeRiskServer> pump(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(1080, 6000); // tall enough that the whole timeline is built
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      late FakeRiskServer server;
      late ProviderContainer c;
      await tester.runAsync(() async => (c, server) = await _container());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(home: screen),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      return server;
    }

    testWidgets('list shows grouped cards with status, ETA and days left', (tester) async {
      final server = await pump(tester, const RiskHoldScreen());
      expect(server.calls.where((x) => x.startsWith('GET cases')).first, contains('page=0'));
      expect(find.text('Risk Hold & Chargeback'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('₹6,200.00'), findsOneWidget);
      expect(find.text('4 Days Left'), findsOneWidget);
      expect(find.text('ETA'), findsOneWidget, reason: 'In Review shows the ETA instead of days left');
      expect(find.text('Chargeback'), findsOneWidget);
      expect(find.text('Upload Document'), findsWidgets);
    });

    testWidgets('details: documents placed under their step by stepNo when steps have none', (tester) async {
      await pump(tester, const RiskCaseScreen(args: RiskCaseArgs(caseId: 'RH5')));
      final step2 = tester.getTopLeft(find.text('Upload documents')).dy;
      final invoice = tester.getTopLeft(find.textContaining('Invoice', findRichText: true)).dy;
      final step4 = tester.getTopLeft(find.text('More documents needed')).dy;
      final idProof = tester.getTopLeft(find.textContaining('ID Proof', findRichText: true)).dy;
      expect(invoice, greaterThan(step2));
      expect(invoice, lessThan(step4), reason: 'Invoice (stepNo 2) stays under Documents');
      expect(idProof, greaterThan(step4), reason: 'ID Proof (stepNo 4) moves under step 4');
    });

    testWidgets('details: RISK_DETAIL_VIEWED once with the source; reloads when a push names the case', (tester) async {
      final server = await pump(
        tester,
        const RiskCaseScreen(args: RiskCaseArgs(caseId: 'RH1', source: RiskActivitySource.support)),
      );
      int loads() => server.calls.where((x) => x == 'GET cases/RH1').length;
      expect(loads(), 1);
      Future<void> push(String id) async {
        riskCaseChanges.add(id);
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await push('OTHER');
      expect(loads(), 1);
      await push('rh1');
      expect(loads(), 2);
      expect(server.activities, hasLength(1));
      expect(server.activities.single, containsPair('eventType', 'RISK_DETAIL_VIEWED'));
      expect(server.activities.single, containsPair('source', 'SUPPORT'));
      expect(server.activities.single, containsPair('caseId', 'RH1'));
      expect(server.activities.single, containsPair('platform', 'ANDROID'));
    });

    testWidgets('details: an expired case still uploads and submits; optional and closure steps', (tester) async {
      await pump(tester, const RiskCaseScreen(args: RiskCaseArgs(caseId: 'RH6')));
      expect(find.text('Upload').hitTestable(), findsNWidgets(3));
      expect(find.text('Time limit is over'), findsOneWidget, reason: 'expired note');
      RiskFilledButton settle() => tester.widget(find.widgetWithText(RiskFilledButton, 'REQUEST SETTLEMENT'));
      expect(settle().onPressed, isNotNull);
      expect(settle().faded, isTrue, reason: 'mandatory Invoice is missing');
      expect(
        tester.widget<RiskOutlinedButton>(find.widgetWithText(RiskOutlinedButton, 'CARD HOLDER REFUND')).onPressed,
        isNull,
      );
      expect(find.text('Invoice *', findRichText: true), findsOneWidget);
      expect(find.text('ID Proof (Optional)', findRichText: true), findsOneWidget);
      expect(find.text('Other', findRichText: true), findsOneWidget, reason: 'mandatory not sent: no tag');
      expect(find.text('120 days completed'), findsOneWidget);
      expect(find.widgetWithText(RiskStepNumber, '4'), findsNothing, reason: 'closure shows the settled icon');
    });

    testWidgets('details: uploadEnabled=false closes uploads; settlement tap shows disabledReason', (tester) async {
      final toasts = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('PonnamKarthik/fluttertoast'),
        (call) async {
          if (call.method == 'showToast') toasts.add('${(call.arguments as Map)['msg']}');
          return true;
        },
      );
      await pump(tester, const RiskCaseScreen(args: RiskCaseArgs(caseId: 'RH7')));
      expect(find.text('Document upload window has closed'), findsOneWidget);
      expect(find.text('Upload').hitTestable(), findsNothing);
      expect(find.text('Bank Statement (6 months)', findRichText: true), findsOneWidget, reason: 'master-data name');
      final settle = find.widgetWithText(RiskFilledButton, 'REQUEST SETTLEMENT');
      expect(tester.widget<RiskFilledButton>(settle).faded, isTrue);
      await tester.tap(settle);
      await tester.pump(const Duration(seconds: 5));
      expect(toasts, ['Upload Invoice to continue']);
    });

    testWidgets('details: banner, mandatory marks, rejected box, timeline order, actions', (tester) async {
      await pump(
        tester,
        const RiskCaseScreen(
          args: RiskCaseArgs(caseId: 'RH1', tid: '16778559'),
        ),
      );
      expect(find.text('4 Days Left'), findsOneWidget);
      expect(find.textContaining('Chargeback requested', findRichText: true), findsOneWidget);
      expect(find.textContaining('Transaction of Rs. 6,200.00/- on 29th Oct 2026 at 01:03 PM'), findsOneWidget);
      // Step 2 text comes from the DOCUMENT_COLLECTION step, "4 days left" in red.
      final daysLeft = find.textContaining('You have 4 days left to upload the documents', findRichText: true);
      expect(daysLeft, findsOneWidget);
      final spans = (tester.widget<RichText>(daysLeft).text as TextSpan).toPlainText();
      expect(spans, 'You have 4 days left to upload the documents');
      // opsRemarks "reason - remarks" split; reason chip carries the rejection day.
      expect(find.text('Not clear (1st Nov 2026)'), findsOneWidget);
      expect(find.text('Slip unreadable'), findsOneWidget);
      expect(find.text('slip_old.jpg'), findsOneWidget, reason: 'rejected file stays visible');
      expect(find.text('invoice_oct.pdf'), findsOneWidget);
      expect(find.text('CARD HOLDER REFUND'), findsOneWidget);
      expect(find.text('REQUEST SETTLEMENT'), findsOneWidget);

      // Steps sorted by stepNo; each step draws its own documents.
      final invoice = tester.getTopLeft(find.text('invoice_oct.pdf')).dy;
      final rejected = tester.getTopLeft(find.textContaining('Documents rejected by Risk team')).dy;
      final slip = tester.getTopLeft(find.textContaining('Charge Slip', findRichText: true)).dy;
      final additional = tester.getTopLeft(find.textContaining('Additional documents requested')).dy;
      final declaration = tester.getTopLeft(find.textContaining('Card Holder Declaration', findRichText: true)).dy;
      expect(invoice, lessThan(rejected));
      expect(rejected, lessThan(slip));
      expect(slip, lessThan(additional));
      expect(declaration, greaterThan(additional));
    });
  });
}
