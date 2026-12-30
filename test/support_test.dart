import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/theme/app_colors.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/features/notifications/notifications_screen.dart';
import 'package:vyapaar/features/support/create_ticket_sheet.dart';
import 'package:vyapaar/features/support/support_screen.dart';

import 'risk_fixtures.dart';

class _Adapter implements HttpClientAdapter {
  final calls = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? body, Future<void>? _) async {
    calls.add('${o.method} ${o.path}${o.data == null ? '' : ' ${o.data}'}');
    final json = o.path.startsWith('txn/notification/Settlement')
        ? '{"status":"OK","data":{"content":[{"id":7,"notificationTitle":"Hold placed",'
              '"notificationReason":"Card TID 1","notificationDate":1715300000000,'
              '"notificationData":{}}],"last":true}}'
        : '{"status":"OK","message":"Done","data":{"content":[],"last":true}}';
    return ResponseBody.fromString(
      json,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('paper-roll issues take no attachment', () {
    expect(issueAllowsAttachment('Paper Roll Request'), isFalse);
    expect(issueAllowsAttachment('need PAPERROLL'), isFalse);
    expect(issueAllowsAttachment('Device not working'), isTrue);
  });

  test('ticket status colours', () {
    expect(ticketStatusColor('Completed'), AppColors.laSalleGreen);
    expect(ticketStatusColor('Pending'), AppColors.bostonUniversityRed);
    expect(ticketStatusColor('Merged with #12'), AppColors.vividTangelo);
    expect(ticketStatusColor('Unknown'), AppColors.vividTangelo, reason: 'stable default, no recycled colour');
  });

  testWidgets('notifications: Risk Hold tab from the risk server, Settlement deletes and clears', (tester) async {
    final adapter = _Adapter();
    final client = ApiClient(
      baseUrl: 'https://example.test/',
      token: () => 't',
      deviceToken: () => '',
      dio: Dio()..httpClientAdapter = adapter,
    );
    final risk = FakeRiskServer();
    Dio riskDio() => Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = risk;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final storage = await AppStorage.create();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          vyapaarApiProvider.overrideWithValue(VyapaarApi(client, client)),
          riskTokenManagerProvider.overrideWith((ref) => RiskTokenManager(ref, tokenDio: riskDio())),
          riskApiProvider.overrideWith((ref) => RiskApi(ref.watch(riskTokenManagerProvider), dio: riskDio())),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Risk Hold: GET notifications on the risk server; Clear All is hidden on this tab.
    expect(risk.calls, contains('GET notifications?page=0&size=50'));
    expect(find.text('Documents required'), findsOneWidget);
    expect(find.text('View Risk'), findsOneWidget);
    expect(find.text('Clear All').hitTestable(), findsNothing);
    expect(adapter.calls.where((c) => c.contains('txn/notification/RiskHold')), isEmpty);

    await tester.tap(find.text('Settlement'));
    await tester.pumpAndSettle();
    expect(adapter.calls.first, startsWith('GET txn/notification/Settlement'));
    expect(find.text('Clear All').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(adapter.calls, contains('GET txn/notification/7/1'));

    await tester.tap(find.text('Clear All').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear All').last); // confirm
    await tester.pumpAndSettle();
    expect(adapter.calls, contains('POST txn/notification-bulk-update/Settlement {notificationIds: []}'));
  });
}
