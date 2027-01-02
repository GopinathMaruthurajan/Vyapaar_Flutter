import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/network/session_guard.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../models/json.dart';
import '../models/merchant_user.dart';
import '../user_session.dart';
import 'mock_data.dart';
import 'mock_manager_view.dart';
import 'mock_user_store.dart';

/// Stands in for the User Management parts of the backend until they exist. Added only when
/// `Env.userMgmtMock` is true, which it never is in production.
class UserManagementMockInterceptor extends Interceptor {
  UserManagementMockInterceptor(this._storage);

  final AppStorage _storage;
  late final _view = MockManagerView(_storage);
  late final _store = MockUserStore((name) => MockData.users(name, UserSession(null, _storage)));
  bool _pinSaved = false;

  static const _loginPaths = ['/auth/verify-user', '/auth/otp/', '/auth/update-password', '/auth/signin'];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final reply = _replyTo(options);
    if (reply == null) return handler.next(options);
    handler.resolve(Response<dynamic>(requestOptions: options, statusCode: reply.status, data: reply.body));
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final status = response.statusCode ?? 0;
    final path = response.requestOptions.uri.path;
    final body = response.data;
    if (status >= 200 && status < 300 && body is Map<String, dynamic>) {
      final user = _view.user;
      if (path.endsWith('/auth/user/profile') && user != null) toManagerProfile(body, user);
      if (path.endsWith('/txn/tickets/get-tickets-list') && user == null) _addTicket(body, response.requestOptions);
    }
    handler.next(response);
  }

  MockReply? _replyTo(RequestOptions o) {
    final blockReason = _view.blockReason;
    if (blockReason != null) return _blocked(blockReason);
    final segments = o.uri.pathSegments;
    final users = segments.indexOf('merchant-users');
    if (users < 0) return _login(o);
    return _store.handle(
      o.method,
      [...segments.skip(users + 1).where((s) => s.isNotEmpty)],
      body: asJson(o.data),
      ownerMobile: _storage.getString(PrefKeys.mobileNo),
      ownerName: _storage.getString(PrefKeys.merchantName),
    );
  }

  /// Replies for the dummy login numbers in [MockData]; null for every real number.
  MockReply? _login(RequestOptions o) {
    final path = o.uri.path;
    if (!_loginPaths.any(path.contains)) return null;
    final sent = '${o.uri}${o.data is Map ? jsonEncode(o.data) : ''}';
    if (sent.contains(MockData.numberDeactivated)) return _blocked('INACTIVE');
    if (sent.contains(MockData.numberDeleted)) return _blocked('DELETED');
    if (!sent.contains(MockData.numberWithoutPin)) return null;
    if (path.endsWith('/auth/verify-user')) return mockOk({'pinSet': _pinSaved});
    if (path.endsWith('/auth/update-password')) {
      _pinSaved = true;
      return mockOk(null, message: 'PIN set successfully');
    }
    if (path.endsWith('/auth/signin')) {
      return (status: 400, body: {'status': 'FAILED', 'message': 'Dummy number: the first login test ends here'});
    }
    return mockOk(null, message: 'Dummy OTP: enter any 6 digits');
  }

  MockReply _blocked(String reason) {
    final merchant = _storage.getString(PrefKeys.merchantName);
    return (
      status: 403,
      body: {
        'status': 'FAILED',
        'code': SessionGuard.codeUserBlocked,
        'data': {'reason': reason, 'merchantName': merchant.isEmpty ? 'Dummy Merchant' : merchant},
      },
    );
  }

  static void _addTicket(Json json, RequestOptions o) {
    if (o.uri.queryParameters['page'] != '1') return;
    final data = json['data'];
    final content = data is Map ? data['content'] : null;
    if (content is! List) return;
    content.add(<String, dynamic>{
      'id': -1,
      'createdAt': '2026-12-20T10:15:00',
      'ticketNumber': 'DUMMY-1',
      'ticketTitle': 'Dummy ticket from a Manager',
      'ticketDetails': 'Dummy ticket for testing the Raised by line',
      'tid': 'DUMMY001',
      'status': 'Open',
      'raisedBy': {'name': 'Ravi Kumar', 'role': UserSession.roleManager},
    });
  }

  /// Turns the Owner's profile into [user]'s. Dummy terminals are left out: the real server does
  /// not know them.
  static void toManagerProfile(Json json, MerchantUser user) {
    final data = json['data'];
    if (data is! Map) return;
    data
      ..['role'] = user.role
      ..['userName'] = user.name
      ..['mobileNo'] = user.mobileNo
      ..['accessType'] = user.accessType;
    for (final k in ['email', 'merchantAddress', 'accountNo', 'bankName', 'branch', 'ifscCode']) {
      data.remove(k);
    }
    if (user.hasAllAccess) return;
    List<dynamic> keep(Object? list, String key, List<String> allowed) => [
      if (list is List)
        for (final e in list)
          if (e is Map && allowed.contains(e[key])) e,
    ];
    data['tidList'] = keep(data['tidList'], 'tid', user.tidList);
    data['vpaList'] = keep(data['vpaList'], 'vpa', user.vpaList);
  }
}
