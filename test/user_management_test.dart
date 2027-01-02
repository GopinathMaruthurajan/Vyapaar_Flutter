import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/network/api_result.dart';
import 'package:vyapaar/core/network/session_guard.dart';
import 'package:vyapaar/core/storage/app_storage.dart';
import 'package:vyapaar/core/storage/pref_keys.dart';
import 'package:vyapaar/data/mock/mock_manager_view.dart';
import 'package:vyapaar/data/mock/mock_user_store.dart';
import 'package:vyapaar/data/mock/user_management_mock.dart';
import 'package:vyapaar/data/models/auth_profile.dart';
import 'package:vyapaar/data/models/merchant_user.dart';
import 'package:vyapaar/data/risk/risk_api.dart';
import 'package:vyapaar/data/user_session.dart';
import 'package:vyapaar/features/manage_users/terminal_picker.dart';
import 'package:vyapaar/features/manage_users/user_validator.dart';

// Ported from Android UserManagementTest.kt, plus the session guard running against a fake server.

typedef _Reply = (int, Object?);

class _Server implements HttpClientAdapter {
  _Server(this.reply);
  final FutureOr<_Reply> Function(RequestOptions o) reply;
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    requests.add('${o.path} ${o.headers['Authorization'] ?? ''}'.trim());
    final (status, body) = await reply(o);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UserValidator', () {
    test('name needs 3 to 50 letters or spaces', () {
      for (final n in ['Ravi', 'Ravi Kumar', '  Ravi   Kumar ', 'a' * 50, 'ரவி குமார்']) {
        expect(UserValidator.nameError(n), isNull, reason: n);
      }
      for (final n in ['', 'Al', 'Ravi1', 'Ravi-K', '   ', 'a' * 51]) {
        expect(UserValidator.nameError(n), UserValidator.invalidName, reason: n);
      }
      expect(UserValidator.cleanName('  Ravi   Kumar '), 'Ravi Kumar');
    });

    test("mobile must be valid, not the owner's and not already added", () {
      const users = [MerchantUser(id: '1', mobileNo: '9876543210', status: 'INACTIVE')];
      String? check(String m) => UserValidator.mobileError(m, ownerMobile: '9999999999', users: users);
      for (final m in ['', '987654321', '5876543210', '98765432101']) {
        expect(check(m), UserValidator.invalidMobile, reason: m);
      }
      expect(check('9999999999'), UserValidator.ownNumber);
      expect(check('9876543210'), UserValidator.duplicateNumber);
      expect(check('6876543210'), isNull);
    });

    test('selected access needs one terminal or VPA', () {
      expect(UserValidator.accessError(all: false, tids: [], vpas: []), UserValidator.selectOne);
      expect(UserValidator.accessError(all: true, tids: [], vpas: []), isNull);
      expect(UserValidator.accessError(all: false, tids: ['T1'], vpas: []), isNull);
      expect(UserValidator.accessError(all: false, tids: [], vpas: ['a@b']), isNull);
    });
  });

  group('TerminalPicker', () {
    TerminalPicker picker() =>
        TerminalPicker(tids: ['T1', 'T2', 'X3'], vpas: ['t@bank'], selected: (tids: ['T2'], vpas: []));

    test('search filters rows but keeps the selection and count', () {
      final p = picker()..query = ' t1 ';
      final rows = p.rows();
      expect(rows, hasLength(2));
      expect((rows[0] as PickerHeader).count, 3);
      expect((rows[1] as PickerItem).value, 'T1');
      expect(p.count, 1);
      p.query = 'zzz';
      expect(p.rows(), isEmpty);
      expect(p.selection.tids, ['T2']);
    });

    test('select all covers items hidden by the search', () {
      final p = picker()
        ..query = 'T1'
        ..selectAll(true);
      expect(p.allSelected, isTrue);
      expect(p.count, 4);
      p.toggle('t@bank', isVpa: true);
      expect(p.allSelected, isFalse);
      expect(p.selection.vpas, isEmpty);
      p.selectAll(false);
      expect(p.count, 0);
    });

    test('lists an assigned TID the merchant no longer has, so it can be unticked', () {
      final p = TerminalPicker(tids: ['T1'], vpas: [], selected: (tids: ['OLD', 'T1'], vpas: []));
      expect(p.rows().whereType<PickerItem>().map((r) => r.value), ['T1', 'OLD']);
      p.toggle('OLD', isVpa: false);
      expect(p.selection.tids, ['T1']);
    });
  });

  group('Profile and role', () {
    test('profile without a role is the Owner and keeps bank details', () {
      final e = UserSession.profileEntries(
        ProfileData.fromJson({
          'mobileNo': '9',
          'email': 'a@b.c',
          'accountNo': '123',
          'tidList': [
            {'tid': 'T1'},
            {'tid': 'T2'},
          ],
        }),
      );
      expect(UserSession.isManagerRole(e[PrefKeys.userRole]), isFalse);
      expect(e[PrefKeys.accountNo], '123');
      expect(e[PrefKeys.tidList], '[T1, T2]');
      expect(e[PrefKeys.vpaList], '[]');
    });

    test("a Manager's profile never stores merchant details", () {
      final e = UserSession.profileEntries(
        ProfileData.fromJson({
          'role': 'MANAGER',
          'userName': 'Ravi',
          'email': 'a@b.c',
          'accountNo': '123',
          'bankName': 'B',
        }),
      );
      expect(e[PrefKeys.userName], 'Ravi');
      for (final k in [PrefKeys.email, PrefKeys.accountNo, PrefKeys.bankName, PrefKeys.merchantAddress]) {
        expect(e[k], isNull, reason: k);
      }
    });

    test('saved lists are read back', () {
      expect(UserSession.parseList('[T1, a@b]'), ['T1', 'a@b']);
      expect(UserSession.parseList('[]'), isEmpty);
      expect(UserSession.parseList(''), isEmpty);
    });

    test('risk calls use an assigned TID only', () {
      expect(RiskTokenManager.assignedTid('T2', ['T1', 'T2']), 'T2');
      expect(RiskTokenManager.assignedTid('OLD', ['T1', 'T2']), 'T1');
      expect(RiskTokenManager.assignedTid('OLD', []), '');
    });
  });

  group('Blocked replies and pushes', () {
    test('blocked replies are recognised and others are not', () {
      final blocked = SessionGuard.parseBlocked(
        '{"code":"USER_BLOCKED","data":{"reason":"DELETED","merchantName":"Vasanth"}}',
      )!;
      expect(blocked.deleted, isTrue);
      expect(blocked.merchantName, 'Vasanth');
      expect(SessionGuard.parseBlocked('{"code":"USER_BLOCKED","data":{"reason":"INACTIVE"}}')!.deleted, isFalse);
      expect(SessionGuard.parseBlocked('{"code":"USER_BLOCKED"}'), isNotNull);
      expect(SessionGuard.parseBlocked(utf8.encode('{"code":"USER_BLOCKED"}')), isNotNull);
      for (final body in [null, '', '<html>', '[]', '{"code":"OTHER"}', '{"code":{}}']) {
        expect(SessionGuard.parseBlocked(body), isNull, reason: '$body');
      }
    });

    test('block push only applies to the logged-in user', () {
      final push = {'type': 'USER_BLOCKED', 'mobileNo': '9876543210', 'reason': 'INACTIVE'};
      expect(SessionGuard.parseBlockedPush(push, '9876543210')!.deleted, isFalse);
      expect(SessionGuard.parseBlockedPush(push, '9876543211'), isNull);
      expect(SessionGuard.parseBlockedPush({...push}..remove('mobileNo'), ''), isNull);
      expect(SessionGuard.parseBlockedPush({...push, 'type': 'RISK'}, '9876543210'), isNull);
    });
  });

  group('SessionGuard', () {
    late AppStorage storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        PrefKeys.isOnboardingCompleted: true,
        PrefKeys.mobileNo: '9876543210',
        PrefKeys.merchantName: 'Shop',
      });
      FlutterSecureStorage.setMockInitialValues({PrefKeys.accessKey: 'old', PrefKeys.refreshKey: 'r1'});
      storage = await AppStorage.create();
    });

    (ApiClient, _Server, _Server) client(
      FutureOr<_Reply> Function(RequestOptions) api, {
      FutureOr<_Reply> Function(RequestOptions)? refresh,
    }) {
      final server = _Server(api);
      final auth = _Server(refresh ?? (_) => (200, {'access_token': 'new', 'refresh_token': 'r2'}));
      final c = ApiClient(
        baseUrl: 'https://example.test/',
        token: () => storage.accessToken,
        deviceToken: () => '',
        guard: SessionGuard(storage, refreshDio: Dio()..httpClientAdapter = auth),
        dio: Dio()..httpClientAdapter = server,
      );
      return (c, server, auth);
    }

    Future<ApiResult<Object?>> get(ApiClient c) => c.send((d) => d.get<dynamic>('x'), (j) => j);

    _Reply newTokenOnly(RequestOptions o) =>
        o.headers['Authorization'] == 'Bearer new' ? (200, {'ok': true}) : (401, {});

    const blocked = {
      'code': 'USER_BLOCKED',
      'data': {'reason': 'DELETED'},
    };

    test('an expired token is renewed once for parallel requests, which are then repeated', () async {
      final (c, _, auth) = client(newTokenOnly);
      final results = await Future.wait([get(c), get(c), get(c)]);
      expect(results, everyElement(isA<ApiSuccess<Object?>>()));
      expect(auth.requests, hasLength(1));
      expect(storage.accessToken, 'new');
      expect(await storage.readSecure(PrefKeys.refreshKey), 'r2');
    });

    test('a rejected refresh token logs out; a failing server does not', () async {
      var loggedOut = 0;
      final sub = unauthorizedEvents.stream.listen((_) => loggedOut++);
      addTearDown(sub.cancel);

      final (down, _, _) = client(newTokenOnly, refresh: (_) => (503, {}));
      expect(await get(down), isA<ApiFailure<Object?>>());
      await pumpEventQueue();
      expect(loggedOut, 0);

      final (rejected, _, _) = client(newTokenOnly, refresh: (_) => (401, {}));
      expect((await get(rejected) as ApiFailure).isUnauthorized, isTrue);
      await pumpEventQueue();
      expect(loggedOut, 1);
    });

    test('a blocked reply wipes the user and is reported once, without a toast message', () async {
      var events = 0;
      final sub = blockedEvents.stream.listen((_) => events++);
      addTearDown(sub.cancel);
      final (c, _, _) = client((_) => (403, blocked));

      expect((await get(c) as ApiFailure).message, isEmpty);
      await pumpEventQueue();
      expect(events, 1);
      expect(storage.accessToken, isEmpty);
      expect(storage.getString(PrefKeys.mobileNo), isEmpty);
      expect(storage.isOnboardingCompleted, isTrue);

      final guard = SessionGuard(storage);
      final pending = guard.takePendingBlock()!;
      expect(pending.deleted, isTrue);
      expect(pending.merchantName, 'Shop');
      expect(guard.takePendingBlock(), isNull);
    });

    test('dummy backend: view as a Manager, then get deactivated', () async {
      final (c, server, _) = client(
        (_) => (
          200,
          {
            'data': {
              'mobileNo': '9',
              'tidList': [
                {'tid': 'T1'},
                {'tid': 'T2'},
              ],
            },
          },
        ),
      );
      c.dio.interceptors.add(UserManagementMockInterceptor(storage));
      Future<ApiResult<ProfileData>> profile() => c.send(
        (d) => d.get<dynamic>('auth/user/profile'),
        (j) => ProfileData.fromJson((j as Map)['data'] as Map<String, dynamic>),
      );

      final users = await c.send((d) => d.get<dynamic>('auth/merchant-users'), (j) => (j as Map)['data'] as Map);
      expect((users as ApiSuccess<Map>).data['users'], hasLength(5));
      expect(server.requests, isEmpty, reason: 'user calls never leave the app');

      final view = MockManagerView(storage);
      await view.start(const MerchantUser(id: '1', name: 'Ravi', role: 'MANAGER', tidList: ['T2']));
      final manager = (await profile() as ApiSuccess<ProfileData>).data;
      expect(manager.userName, 'Ravi');
      expect(manager.tidList.map((t) => t.tid), ['T2']);

      await view.block(deleted: false);
      expect(await profile(), isA<ApiFailure<ProfileData>>());
      expect(storage.accessToken, isEmpty);
      expect(view.blockReason, isNull, reason: 'the login page must work again');
      expect(SessionGuard(storage).takePendingBlock()!.deleted, isFalse);
    });

    test('a late blocked reply to an earlier session leaves the current one alone', () async {
      final (c, _, _) = client((_) async {
        await storage.setAccessToken('someone-else');
        return (403, blocked);
      });
      await get(c);
      expect(storage.accessToken, 'someone-else');
    });
  });

  group('Staging mock', () {
    late MockUserStore store;
    setUp(() => store = MockUserStore());

    MockReply call(String method, List<String> path, [Map<String, dynamic> body = const {}]) =>
        store.handle(method, path, body: body, ownerMobile: '9999999999', ownerName: 'Vasanth & Co');
    MockReply add(String mobile, {List<String> tids = const ['T1']}) => call('POST', [], {
      'name': 'Ravi',
      'mobileNo': mobile,
      'accessType': 'SELECTED',
      'tidList': tids,
      'vpaList': <String>[],
    });
    MerchantUser user(MockReply r) => MerchantUser.fromJson(r.body['data'] as Map<String, dynamic>);

    test("applies the BRD's server rules", () {
      expect(add('9999999999').body['code'], 'OWNER_NUMBER');
      expect(add(MockUserStore.otherMerchantNumber).body['code'], 'REGISTERED_ELSEWHERE');
      expect(add('9876543210', tids: []).body['code'], 'NO_ACCESS_SELECTED');
      expect(add('9876543210').status, 200);
      expect(add('9876543210').body['code'], 'DUPLICATE_USER');
    });

    test('limits users to ten, counting inactive ones', () {
      final first = [for (var i = 0; i < 10; i++) user(add('987654321$i'))].first;
      call('POST', [first.id, 'deactivate']);
      expect(add('9876543220').body['code'], 'USER_LIMIT_REACHED');
      call('DELETE', [first.id]);
      expect(add('9876543220').status, 200);
    });

    test('edits, changes status and deletes', () {
      final id = user(add('9876543210')).id;
      final edited = user(
        call('PUT', [id], {'name': 'New', 'accessType': 'ALL', 'tidList': <String>[], 'vpaList': <String>[]}),
      );
      expect(edited.name, 'New');
      expect(edited.mobileNo, '9876543210');
      expect(edited.hasAllAccess, isTrue);
      expect(user(call('POST', [id, 'deactivate'])).isActive, isFalse);
      expect(user(call('POST', [id, 'activate'])).isActive, isTrue);
      expect(call('DELETE', [id]).status, 200);
      expect(call('DELETE', [id]).status, 404);
    });

    test("profile shows only the Manager's own terminals", () {
      ProfileData viewAs(MerchantUser u) {
        final json = jsonDecode(
          '{"data":{"mobileNo":"9","accountNo":"123","tidList":[{"tid":"T1"},{"tid":"T2"}],"vpaList":[{"vpa":"a@b"}]}}',
        ) as Map<String, dynamic>;
        UserManagementMockInterceptor.toManagerProfile(json, u);
        return ProfileData.fromJson(json['data'] as Map<String, dynamic>);
      }

      final some = viewAs(const MerchantUser(id: '1', role: 'MANAGER', tidList: ['T2', 'DUMMY001']));
      expect(UserSession.isManagerRole(some.role), isTrue);
      expect(some.tidList.map((t) => t.tid), ['T2']);
      expect(some.vpaList, isEmpty);
      expect(some.accountNo, isEmpty);
      expect(viewAs(const MerchantUser(id: '2', role: 'MANAGER', accessType: 'ALL')).tidList, hasLength(2));
    });
  });
}
