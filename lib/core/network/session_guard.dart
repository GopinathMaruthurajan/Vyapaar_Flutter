import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../storage/app_storage.dart';
import '../storage/pref_keys.dart';
import '../voice/voice_settings_bridge.dart';

/// Fired after the session of a blocked user has been wiped.
final blockedEvents = StreamController<void>.broadcast();

/// Why and where a Manager was blocked, as sent by the server.
class BlockedUser {
  const BlockedUser({required this.deleted, required this.merchantName});

  final bool deleted;
  final String merchantName;
}

/// Ends the session when the Owner deactivates or deletes this user, and renews access tokens.
class SessionGuard {
  SessionGuard(this._storage, {Dio? refreshDio}) : _refreshDio = refreshDio ?? Dio() {
    // Plain client: the refresh call must not go through ApiClient's own 401 handling.
    _refreshDio.options
      ..baseUrl = Env.baseUrl
      ..connectTimeout = const Duration(seconds: 30)
      ..receiveTimeout = const Duration(seconds: 30)
      ..validateStatus = (_) => true;
  }

  static const codeUserBlocked = 'USER_BLOCKED';
  static const _refreshPath = 'auth/refresh';

  final AppStorage _storage;
  final Dio _refreshDio;
  Future<String?>? _refreshing;

  // ------------------------------------------------------------- blocking

  /// The block carried by an error reply, or null for any other reply.
  static BlockedUser? parseBlocked(Object? body) {
    final json = _decode(body);
    if (json is! Map || json['code'] != codeUserBlocked) return null;
    final data = json['data'];
    return _blockedFrom(data is Map ? data : const <String, dynamic>{});
  }

  static bool isBlockedPush(Map<String, dynamic> data) => data['type'] == codeUserBlocked;

  /// The block carried by a silent push, or null when it is another push or for another user.
  static BlockedUser? parseBlockedPush(Map<String, dynamic> data, String loggedInMobile) {
    if (!isBlockedPush(data)) return null;
    if (loggedInMobile.trim().isEmpty || data['mobileNo'] != loggedInMobile) return null;
    return _blockedFrom(data);
  }

  static BlockedUser _blockedFrom(Map<dynamic, dynamic> j) =>
      BlockedUser(deleted: '${j['reason']}'.toUpperCase() == 'DELETED', merchantName: '${j['merchantName'] ?? ''}');

  /// Error replies may arrive as JSON, as text, or as bytes (file downloads).
  static Object? _decode(Object? body) {
    try {
      return switch (body) {
        String s => jsonDecode(s),
        List<int> b => jsonDecode(utf8.decode(b)),
        _ => body,
      };
    } on FormatException {
      return null;
    }
  }

  /// Blocks the user when [body] says so. Returns whether it did say so.
  ///
  /// [sentAuth] is the Authorization header of the request. A late answer to a session that has
  /// since ended or been replaced must not end the current one.
  Future<bool> handleReply(Object? body, {required String? sentAuth}) async {
    final blocked = parseBlocked(body);
    if (blocked == null) return false;
    if (sentAuth == null || sentAuth == bearer(_storage.accessToken)) await block(blocked);
    return true;
  }

  /// As [handleReply] for the risk server, whose token is not the user's own.
  Future<void> handleRiskReply(Object? body) async {
    final blocked = parseBlocked(body);
    if (blocked != null && _storage.accessToken.isNotEmpty) await block(blocked);
  }

  /// Ends the session when a silent push says this user was blocked.
  Future<void> handlePush(Map<String, dynamic> data) async {
    final blocked = parseBlockedPush(data, _storage.getString(PrefKeys.mobileNo));
    if (blocked != null && _storage.accessToken.isNotEmpty) await block(blocked);
  }

  /// Wipes everything about the user. Login then tells them why, see [takePendingBlock].
  Future<void> block(BlockedUser user) async {
    final merchant = [
      user.merchantName.trim(),
      _storage.getString(PrefKeys.merchantName).trim(),
      'the merchant',
    ].firstWhere((m) => m.isNotEmpty);

    // The token first: from here on late replies count as stale.
    await _storage.remove(PrefKeys.accessKey);
    await _storage.wipeExcept({PrefKeys.isOnboardingCompleted});
    await _storage.put(PrefKeys.pendingBlockMerchant, merchant);
    await _storage.put(PrefKeys.pendingBlockDeleted, user.deleted);
    await VoiceSettingsBridge.sync(enabled: false, language: '');
    blockedEvents.add(null);
  }

  /// Picks up a block that the background push handler saved while the app was not in front.
  Future<void> checkBackgroundBlock() async {
    await _storage.reload();
    if (_storage.getString(PrefKeys.pendingBlockMerchant).isEmpty || _storage.accessToken.isEmpty) return;
    await _storage.remove(PrefKeys.accessKey);
    blockedEvents.add(null);
  }

  /// The block the user has not been told about yet; only the first call returns it.
  BlockedUser? takePendingBlock() {
    final merchant = _storage.getString(PrefKeys.pendingBlockMerchant);
    if (merchant.isEmpty) return null;
    final deleted = _storage.getBool(PrefKeys.pendingBlockDeleted);
    unawaited(_storage.remove(PrefKeys.pendingBlockMerchant));
    unawaited(_storage.remove(PrefKeys.pendingBlockDeleted));
    return BlockedUser(deleted: deleted, merchantName: merchant);
  }

  // -------------------------------------------------------- token renewal

  static String bearer(String token) => 'Bearer $token';

  /// A token to repeat a request with after a 401, or null when the user must log in again.
  /// Throws a [DioException] when the server cannot be reached, so that does not log anyone out.
  Future<String?> renewToken(String sentAuth) async {
    final current = _storage.accessToken;
    if (current.isEmpty) return null;
    if (sentAuth != bearer(current)) return current; // another request has already renewed it
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _refresh() async {
    final refreshToken = await _storage.readSecure(PrefKeys.refreshKey) ?? '';
    if (refreshToken.isEmpty) return null;
    final res = await _refreshDio.post<dynamic>(_refreshPath, data: {'refresh_token': refreshToken});
    final status = res.statusCode ?? 0;
    if (status >= 500) {
      throw DioException(requestOptions: res.requestOptions, response: res, message: 'Token refresh failed: $status');
    }
    if (status < 200 || status >= 300) {
      final blocked = parseBlocked(res.data);
      if (blocked != null && _storage.accessToken.isNotEmpty) await block(blocked);
      return null;
    }
    final json = _decode(res.data);
    if (json is! Map) return null;
    final access = json['access_token'];
    final next = json['refresh_token'];
    if (access is! String || access.isEmpty) return null;
    // The user may have logged out while the call was running.
    if (await _storage.readSecure(PrefKeys.refreshKey) != refreshToken) return null;
    await _storage.setAccessToken(access);
    if (next is String && next.isNotEmpty) await _storage.writeSecure(PrefKeys.refreshKey, next);
    debugPrint('Access token renewed');
    return access;
  }
}

final sessionGuardProvider = Provider<SessionGuard>((ref) => SessionGuard(ref.watch(appStorageProvider)));
