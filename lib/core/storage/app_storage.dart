import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pref_keys.dart';

class AppStorage {
  AppStorage(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;
  String _accessToken = '';

  static Future<AppStorage> create() async {
    final storage = AppStorage(await SharedPreferences.getInstance(), const FlutterSecureStorage());
    storage._accessToken = await storage._secure.read(key: PrefKeys.accessKey) ?? '';
    return storage;
  }

  String get accessToken => _accessToken;
  bool get isLoggedIn => _prefs.getBool(PrefKeys.loggedIn) ?? false;
  bool get isOnboardingCompleted => _prefs.getBool(PrefKeys.isOnboardingCompleted) ?? false;

  Future<void> setAccessToken(String token) async {
    _accessToken = token;
    await _secure.write(key: PrefKeys.accessKey, value: token);
  }

  Future<String?> readSecure(String key) => _secure.read(key: key);
  Future<void> writeSecure(String key, String value) => _secure.write(key: key, value: value);

  /// Re-reads preferences that the background push handler may have changed.
  Future<void> reload() => _prefs.reload();

  String getString(String key, [String def = '']) => _prefs.getString(key) ?? def;
  bool getBool(String key, [bool def = false]) => _prefs.getBool(key) ?? def;
  int getInt(String key, [int def = 0]) => _prefs.getInt(key) ?? def;

  Future<void> put(String key, Object value) async {
    assert(!PrefKeys.secureKeys.contains(key), 'Use writeSecure for $key');
    switch (value) {
      case String v:
        await _prefs.setString(key, v);
      case bool v:
        await _prefs.setBool(key, v);
      case int v:
        await _prefs.setInt(key, v);
      case double v:
        await _prefs.setDouble(key, v);
      default:
        throw ArgumentError('This type cannot be saved into Preferences');
    }
  }

  Future<void> remove(String key) async {
    if (PrefKeys.secureKeys.contains(key)) {
      if (key == PrefKeys.accessKey) _accessToken = '';
      await _secure.delete(key: key);
    } else {
      await _prefs.remove(key);
    }
  }

  Future<void> wipeExcept(Set<String> keep) async {
    for (final key in _prefs.getKeys()) {
      if (!keep.contains(key)) await _prefs.remove(key);
    }
    for (final key in PrefKeys.secureKeys) {
      if (!keep.contains(key)) await remove(key);
    }
  }
}

final appStorageProvider = Provider<AppStorage>(
  (ref) => throw UnimplementedError('appStorageProvider must be overridden'),
);
