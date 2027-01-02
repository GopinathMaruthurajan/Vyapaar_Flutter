import 'dart:convert';

import '../../core/storage/app_storage.dart';
import '../models/json.dart';
import '../models/merchant_user.dart';

/// Lets a tester see the app as one of the dummy Managers while staying logged in as the Owner, and
/// then try being deactivated or deleted. Logging out ends it, because that clears the preferences.
class MockManagerView {
  const MockManagerView(this._storage);

  final AppStorage _storage;

  static const _prefUser = 'MOCK_VIEW_AS_USER';
  static const _prefBlock = 'MOCK_BLOCK_REASON';

  MerchantUser? get user {
    final saved = _storage.getString(_prefUser);
    return saved.isEmpty ? null : MerchantUser.fromJson(asJson(jsonDecode(saved)));
  }

  /// INACTIVE or DELETED once the tester has chosen to be blocked.
  String? get blockReason {
    final reason = _storage.getString(_prefBlock);
    return reason.isEmpty ? null : reason;
  }

  Future<void> start(MerchantUser user) => _storage.put(_prefUser, jsonEncode(user.toJson()));
  Future<void> backToOwner() => _storage.remove(_prefUser);
  Future<void> block({required bool deleted}) => _storage.put(_prefBlock, deleted ? 'DELETED' : 'INACTIVE');
}
