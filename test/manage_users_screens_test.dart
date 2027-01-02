import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/app/routes.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/core/theme/app_theme.dart';
import 'package:vyapaar/data/api/vyapaar_api.dart';
import 'package:vyapaar/data/mock/mock_user_store.dart';
import 'package:vyapaar/data/models/auth_profile.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/data/session.dart';
import 'package:vyapaar/features/auth/login_screen.dart';
import 'package:vyapaar/features/home/home_data.dart';
import 'package:vyapaar/features/home/home_screen.dart';
import 'package:vyapaar/features/manage_users/add_edit_user_screen.dart';
import 'package:vyapaar/features/manage_users/manage_users_screen.dart';
import 'package:vyapaar/features/manage_users/user_details_screen.dart';
import 'package:vyapaar/features/profile/profile_screen.dart';
import 'package:vyapaar/features/transactions/transactions_screen.dart';

import 'risk_fixtures.dart';

/// Answers user calls from the in-memory store and everything else with empty data.
class _Backend implements HttpClientAdapter {
  final store = MockUserStore();
  final requests = <String>[];
  Map<String, dynamic> profile = {};
  bool pinSet = true;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    final data = o.data is Map ? jsonEncode(o.data) : '';
    requests.add('${o.method} ${o.path} $data');
    final segments = o.uri.pathSegments;
    final at = segments.indexOf('merchant-users');
    final MockReply reply;
    if (at >= 0) {
      reply = store.handle(
        o.method,
        segments.sublist(at + 1),
        body: data.isEmpty ? const {} : jsonDecode(data) as Map<String, dynamic>,
        ownerMobile: '9999999999',
        ownerName: 'Shop',
      );
    } else if (o.path.contains('auth/user/profile')) {
      reply = mockOk(profile);
    } else if (o.path.contains('auth/verify-user')) {
      reply = mockOk({'pinSet': pinSet});
    } else {
      reply = mockOk(<String, dynamic>{});
    }
    return ResponseBody.fromString(
      jsonEncode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _profile({String? role, List<String> tids = const [], List<String> vpas = const []}) => {
  'merchantName': 'Shop',
  'mobileNo': '9999999999',
  'role': role,
  'userName': role == null ? null : 'Ravi',
  'accessType': role == null ? null : 'SELECTED',
  'email': 'owner@shop.in',
  'tidList': [
    for (final t in tids) {'tid': t, 'mid': 'M1'},
  ],
  'vpaList': [
    for (final v in vpas) {'vpa': v},
  ],
};

Dio _riskDio() =>
    Dio(BaseOptions(baseUrl: 'https://risk.test/v1/merchant/risk/'))..httpClientAdapter = FakeRiskServer();

void main() {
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

  Future<(_Backend, ProviderContainer)> pump(WidgetTester tester, Widget home, {Map<String, dynamic>? profile}) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('PonnamKarthik/fluttertoast'),
      (_) async => true,
    );
    tester.view.physicalSize = const Size(1080, 2700);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({PrefKeys.mobileNo: '9999999999'});
    FlutterSecureStorage.setMockInitialValues({PrefKeys.accessKey: 'token'});
    final storage = (await tester.runAsync(AppStorage.create))!;
    final backend = _Backend()..profile = profile ?? {};
    final client = ApiClient(
      baseUrl: 'https://example.test/',
      token: () => storage.accessToken,
      deviceToken: () => '',
      dio: Dio()..httpClientAdapter = backend,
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
    if (profile != null) c.read(profileProvider.notifier).set(ProfileData.fromJson(profile));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Material(child: home),
        ),
        GoRoute(path: Routes.manageUsers, builder: (_, _) => const ManageUsersScreen()),
        GoRoute(
          path: Routes.userDetails,
          builder: (_, s) => UserDetailsScreen(userId: s.extra! as String),
        ),
        GoRoute(
          path: Routes.editUser,
          builder: (_, s) => AddEditUserScreen(userId: s.extra as String?),
        ),
        GoRoute(path: Routes.verifyOtp, builder: (_, _) => const Text('OTP PAGE')),
        GoRoute(path: Routes.loginPin, builder: (_, _) => const Text('PIN PAGE')),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await settle(tester);
    return (backend, c);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> endToasts(WidgetTester tester) => tester.pump(const Duration(seconds: 6));

  testWidgets('Owner adds, edits, deactivates and deletes a Manager', (tester) async {
    final (backend, _) = await pump(
      tester,
      const ManageUsersScreen(),
      profile: _profile(tids: ['T1', 'T2'], vpas: ['shop@axis']),
    );
    expect(find.textContaining('No users added yet'), findsOneWidget);
    expect(find.text('0 of 10 users added'), findsOneWidget);

    // Add: every rule is shown, then a valid user with one terminal
    await tap(tester, find.text('+ ADD USER'));
    await tap(tester, find.text('Selected terminals'));
    await tap(tester, find.text('ADD USER'));
    expect(find.text('Enter a valid name'), findsOneWidget);
    expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
    expect(find.text('Select at least one Terminal ID or VPA'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('userName')), 'Ravi  Kumar ');
    await tester.enterText(find.byKey(const Key('userMobile')), '9876543210');
    await tap(tester, find.text('Select Terminal IDs / VPAs'));
    expect(find.text('Terminal IDs (2)'), findsOneWidget);
    await tap(tester, find.text('T2'));
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, find.text('DONE'));
    expect(find.byType(InputChip), findsOneWidget);
    await tap(tester, find.text('ADD USER'));

    final post = backend.requests.singleWhere((r) => r.startsWith('POST'));
    expect(post, contains('"name":"Ravi Kumar"'));
    expect(post, contains('"tidList":["T2"]'));
    expect(find.text('1 of 10 users added'), findsOneWidget);
    expect(find.text('Access: T2'), findsOneWidget);

    // Edit: give access to everything; the number cannot change
    await tap(tester, find.text('Ravi Kumar'));
    expect(find.text('9876543210'), findsOneWidget);
    await tap(tester, find.text('EDIT'));
    expect(tester.widget<TextField>(find.byKey(const Key('userMobile'))).enabled, isFalse);
    await tap(tester, find.text('All terminals'));
    await tap(tester, find.text('SAVE'));
    final put = backend.requests.singleWhere((r) => r.startsWith('PUT'));
    expect(put, isNot(contains('mobileNo')));
    expect(put, contains('"tidList":[]'));
    expect(find.text('All terminals'), findsOneWidget);

    // Deactivate, cancelling first
    await tap(tester, find.text('DEACTIVATE'));
    await tap(tester, find.text('CANCEL'));
    expect(find.text('Active'), findsOneWidget);
    await tap(tester, find.text('DEACTIVATE'));
    await tap(tester, find.text('DEACTIVATE').last);
    expect(find.text('Inactive'), findsOneWidget);
    expect(find.text('ACTIVATE'), findsOneWidget);

    // Delete goes back to the list
    await tap(tester, find.text('DELETE USER'));
    await tap(tester, find.text('DELETE'));
    expect(find.text('Manage Users'), findsOneWidget);
    expect(find.textContaining('No users added yet'), findsOneWidget);
    await endToasts(tester);
  });

  testWidgets('ADD USER is disabled at the limit', (tester) async {
    final (backend, _) = await pump(tester, const SizedBox());
    for (var i = 0; i < 10; i++) {
      backend.store.handle(
        'POST',
        [],
        body: {'name': 'User', 'mobileNo': '987654321$i', 'accessType': 'ALL'},
        ownerMobile: '9999999999',
        ownerName: 'Shop',
      );
    }
    tester.element(find.byType(SizedBox).first).push(Routes.manageUsers);
    await settle(tester);
    expect(find.text('10 of 10 users added'), findsOneWidget);
    expect(find.textContaining('You can add up to 10 users'), findsOneWidget);
    await tap(tester, find.text('+ ADD USER'));
    expect(find.text('Full Name'), findsNothing);
  });

  group('Home', () {
    testWidgets('Manager sees their name, both cards and no owner-only actions', (tester) async {
      await pump(
        tester,
        const HomeScreen(),
        profile: _profile(role: 'MANAGER', tids: ['T1']),
      );
      expect(find.text('RAVI'), findsOneWidget);
      expect(find.text('Shop · Manager'), findsOneWidget);
      expect(find.text('No VPA assigned'), findsOneWidget);
      expect(find.text('My Device'), findsNothing);
      await endToasts(tester);
    });

    testWidgets('with nothing assigned no summary is requested', (tester) async {
      final (backend, _) = await pump(tester, const HomeScreen(), profile: _profile(role: 'MANAGER'));
      expect(find.text(MerchantIds.nothingAssigned), findsOneWidget);
      expect(backend.requests.where((r) => r.contains('summary')), isEmpty);
      await endToasts(tester);
    });

    testWidgets('changed access loads the newly assigned terminal', (tester) async {
      final (backend, c) = await pump(
        tester,
        const HomeScreen(),
        profile: _profile(role: 'MANAGER', tids: ['T1']),
      );
      backend.requests.clear();
      c.read(profileProvider.notifier).set(ProfileData.fromJson(_profile(role: 'MANAGER', tids: ['T2'])));
      await settle(tester);
      final summaries = backend.requests.where((r) => r.contains('summary')).toList();
      expect(summaries, hasLength(1));
      expect(find.text('T1'), findsNothing);
      expect(find.text('T2'), findsWidgets);
      await endToasts(tester);
    });
  });

  group('Transactions', () {
    testWidgets('a removed terminal is no longer requested', (tester) async {
      final (backend, c) = await pump(
        tester,
        const TransactionsScreen(),
        profile: _profile(role: 'MANAGER', tids: ['T1']),
      );
      backend.requests.clear();
      c.read(profileProvider.notifier).set(ProfileData.fromJson(_profile(role: 'MANAGER', tids: ['T2'])));
      await settle(tester);
      expect(backend.requests, isNotEmpty);
      expect(backend.requests.where((r) => r.contains('T1')), isEmpty);
      await endToasts(tester);
    });

    testWidgets('nothing assigned shows why and requests nothing', (tester) async {
      final (backend, _) = await pump(tester, const TransactionsScreen(), profile: _profile(role: 'MANAGER'));
      expect(find.text(MerchantIds.nothingAssigned), findsOneWidget);
      expect(backend.requests.where((r) => r.contains('txn/')), isEmpty);
    });
  });

  group('My Account', () {
    testWidgets('Owner sees Manage Users with the count', (tester) async {
      await pump(tester, const ProfileScreen(), profile: _profile(tids: ['T1']));
      expect(find.text('Manage Users'), findsOneWidget);
      expect(find.text('0/10'), findsOneWidget);
      await endToasts(tester);
    });

    testWidgets('Manager sees their access but no merchant details', (tester) async {
      final (backend, _) = await pump(
        tester,
        const ProfileScreen(),
        profile: _profile(role: 'MANAGER', tids: ['T1'], vpas: ['a@b']),
      );
      expect(find.text('T1\na@b'), findsOneWidget);
      for (final hidden in ['Manage Users', 'Email', 'Address', 'Bank Details', 'TEST OPTIONS']) {
        expect(find.text(hidden), findsNothing, reason: hidden);
      }
      expect(backend.requests.where((r) => r.contains('merchant-users')), isEmpty);
      await endToasts(tester);
    });
  });

  testWidgets('a number without a PIN goes to OTP instead of the PIN page', (tester) async {
    final (backend, _) = await pump(tester, const LoginScreen());
    backend.pinSet = false;
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.pump();
    await tap(tester, find.text('CONTINUE'));
    expect(find.text('OTP PAGE'), findsOneWidget);
    await endToasts(tester);
  });
}
