import 'package:intl/intl.dart';

import '../models/json.dart';
import '../models/merchant_user.dart';

typedef MockReply = ({int status, Json body});

MockReply mockOk(Object? data, {String message = 'OK'}) =>
    (status: 200, body: {'status': 'SUCCESS', 'message': message, 'data': data});

/// In-memory users with the BRD's server-side rules. Data is lost on restart.
class MockUserStore {
  MockUserStore([this._startWith]);

  static const limit = 10;

  /// Adding this number shows the "registered with another merchant" error.
  static const otherMerchantNumber = '9000000000';

  final List<MerchantUser> Function(String ownerName)? _startWith;

  // Kept per Owner, so logging in as another merchant does not show someone else's users.
  final _usersByOwner = <String, List<MerchantUser>>{};
  int _nextId = 1;

  MockReply handle(
    String method,
    List<String> path, {
    Json body = const {},
    required String ownerMobile,
    required String ownerName,
  }) {
    final users = _usersByOwner.putIfAbsent(ownerMobile, () => [...?_startWith?.call(ownerName)]);
    if (path.isEmpty) {
      return switch (method) {
        'GET' => mockOk({
          'limit': limit,
          'users': [for (final u in users) u.toJson()],
        }),
        'POST' => _add(users, body, ownerMobile, ownerName),
        _ => _unsupported,
      };
    }

    final index = users.indexWhere((u) => u.id == path.first);
    if (index < 0) return _error(404, 'NOT_FOUND', 'This user no longer exists');
    MockReply change(Json changes) {
      users[index] = MerchantUser.fromJson({...users[index].toJson(), ...changes});
      return mockOk(users[index].toJson());
    }

    switch ((method, path.elementAtOrNull(1))) {
      case ('PUT', null):
        if (!_hasAccess(body)) return _noAccess;
        return change({
          for (final k in ['name', 'accessType', 'tidList', 'vpaList']) k: body[k],
        });
      case ('POST', 'deactivate'):
        return change({'status': MerchantUser.statusInactive});
      case ('POST', 'activate'):
        return change({'status': MerchantUser.statusActive});
      case ('DELETE', null):
        return mockOk(users.removeAt(index).toJson());
      default:
        return _unsupported;
    }
  }

  MockReply _add(List<MerchantUser> users, Json body, String ownerMobile, String ownerName) {
    final mobile = strOr(body, 'mobileNo');
    if (users.length >= limit) {
      return _error(400, 'USER_LIMIT_REACHED', 'You can add up to $limit users. Delete a user to add a new one');
    }
    if (mobile == ownerMobile) {
      return _error(400, 'OWNER_NUMBER', 'This is your registered number. Please use another number');
    }
    if (users.any((u) => u.mobileNo == mobile)) {
      return _error(400, 'DUPLICATE_USER', 'This number is already added as a user');
    }
    if (mobile == otherMerchantNumber) {
      return _error(
        400,
        'REGISTERED_ELSEWHERE',
        'This number is already registered with Bijlipay. Please use another number',
      );
    }
    if (!_hasAccess(body)) return _noAccess;
    final user = MerchantUser.fromJson({
      ...body,
      'id': '${_nextId++}',
      'role': 'MANAGER',
      'status': MerchantUser.statusActive,
      'addedOn': DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(DateTime.now()),
      'addedBy': ownerName,
    });
    users.add(user);
    return mockOk(user.toJson());
  }

  static bool _hasAccess(Json body) =>
      body['accessType'] == MerchantUser.accessAll ||
      stringList(body['tidList']).isNotEmpty ||
      stringList(body['vpaList']).isNotEmpty;

  static final _noAccess = _error(400, 'NO_ACCESS_SELECTED', 'Select at least one Terminal ID or VPA');
  static final _unsupported = _error(405, 'METHOD_NOT_ALLOWED', 'Not supported');

  static MockReply _error(int status, String code, String message) =>
      (status: status, body: {'status': 'FAILED', 'code': code, 'message': message});
}
