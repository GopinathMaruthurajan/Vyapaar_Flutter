import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_result.dart';
import '../core/ui/feedback.dart';
import 'api/vyapaar_api.dart';
import 'models/merchant_user.dart';
import 'models/requests.dart';

class MerchantUsersState {
  const MerchantUsersState({
    this.users,
    this.limit = MerchantUsers.defaultLimit,
    this.loadFailed = false,
    this.busy = false,
  });

  /// Null until the first successful load.
  final List<MerchantUser>? users;
  final int limit;
  final bool loadFailed;

  /// A full-screen load or a change is running.
  final bool busy;

  bool get isFull => (users?.length ?? 0) >= limit;

  MerchantUser? user(String id) => users?.where((u) => u.id == id).firstOrNull;

  MerchantUsersState copyWith({List<MerchantUser>? users, int? limit, bool? loadFailed, bool? busy}) =>
      MerchantUsersState(
        users: users ?? this.users,
        limit: limit ?? this.limit,
        loadFailed: loadFailed ?? this.loadFailed,
        busy: busy ?? this.busy,
      );
}

/// The Owner's Managers, shared by My Account and the Manage Users screens.
class MerchantUsersNotifier extends Notifier<MerchantUsersState> {
  bool _changing = false;

  VyapaarApi get _api => ref.read(vyapaarApiProvider);

  @override
  MerchantUsersState build() => const MerchantUsersState();

  /// [silent] loads without the full-screen progress or an error toast, for the count on My Account.
  Future<void> load({bool silent = false}) async {
    if (!silent) state = state.copyWith(busy: true);
    final r = await _api.merchantUsers();
    if (!ref.mounted) return; // logged out meanwhile
    switch (r) {
      case ApiSuccess(:final data):
        state = state.copyWith(users: data.users, limit: data.limit, loadFailed: false);
      case ApiFailure(:final message):
        state = state.copyWith(loadFailed: true);
        if (!silent && !r.isUnauthorized) AppToast.error(message);
    }
    if (!silent) state = state.copyWith(busy: false);
  }

  Future<bool> add(MerchantUserRequest request) =>
      _change((users, user) => [...users, ?user], () => _api.addMerchantUser(request));

  Future<bool> update(String id, MerchantUserRequest request) =>
      _change((users, user) => _replace(users, id, user), () => _api.updateMerchantUser(id, request));

  Future<bool> setActive(String id, {required bool active}) =>
      _change((users, user) => _replace(users, id, user), () => _api.setMerchantUserActive(id, active: active));

  Future<bool> delete(String id) =>
      _change((users, _) => [...users.where((u) => u.id != id)], () => _api.deleteMerchantUser(id));

  static List<MerchantUser> _replace(List<MerchantUser> users, String id, MerchantUser? user) => [
    for (final u in users) u.id == id && user != null ? user : u,
  ];

  /// Runs a change, applies the reply to the list, then reloads so every screen shows what the
  /// server now holds. Ignored while another change is running, so a double tap sends one request.
  Future<bool> _change(
    List<MerchantUser> Function(List<MerchantUser> users, MerchantUser? user) apply,
    Future<ApiResult<MerchantUser?>> Function() request,
  ) async {
    if (_changing) return false;
    _changing = true;
    state = state.copyWith(busy: true);
    final r = await request();
    if (!ref.mounted) return false;
    _changing = false;
    final users = state.users;
    switch (r) {
      case ApiSuccess(:final data):
        state = state.copyWith(busy: false, users: users == null ? null : apply(users, data));
        load(silent: true).ignore();
        return true;
      case ApiFailure(:final message):
        state = state.copyWith(busy: false);
        if (!r.isUnauthorized) AppToast.error(message);
        return false;
    }
  }
}

final merchantUsersProvider = NotifierProvider<MerchantUsersNotifier, MerchantUsersState>(MerchantUsersNotifier.new);
