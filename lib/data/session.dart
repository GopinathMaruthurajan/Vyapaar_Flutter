import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../core/network/api_result.dart';
import '../core/storage/app_storage.dart';
import '../core/storage/pref_keys.dart';
import '../core/voice/voice_settings_bridge.dart';
import 'api/vyapaar_api.dart';
import 'models/auth_profile.dart';
import 'models/requests.dart';
import 'risk/risk_api.dart';

final profileProvider = NotifierProvider<ProfileNotifier, ProfileData?>(ProfileNotifier.new);

class ProfileNotifier extends Notifier<ProfileData?> {
  @override
  ProfileData? build() => null;

  void set(ProfileData? profile) => state = profile;
}

class SessionService {
  SessionService(this._ref);

  final Ref _ref;

  VyapaarApi get _api => _ref.read(vyapaarApiProvider);
  AppStorage get _storage => _ref.read(appStorageProvider);

  Future<ApiResult<ProfileData>> login(String mobileNo, String pin) async {
    await _storage.wipeExcept({PrefKeys.isOnboardingCompleted});

    final login = await _api.login(LoginRequest(mobileNo: mobileNo.trim(), password: pin));
    switch (login) {
      case ApiFailure(:final code, :final message, :final body):
        return ApiFailure(code: code, message: message, body: body);
      case ApiSuccess(:final data):
        if (data.accessToken.isEmpty) {
          return const ApiFailure(code: HttpCode.ioException, message: HttpMessage.ioException);
        }
        await _storage.setAccessToken(data.accessToken);
        await _storage.put(PrefKeys.loggedIn, true);
    }
    return refreshProfile();
  }

  Future<ApiResult<ProfileData>> refreshProfile() async {
    final result = await _api.profile();
    if (result case ApiSuccess(data: final p)) {
      _ref.read(profileProvider.notifier).set(p);
      final s = _storage;
      await Future.wait([
        s.put(PrefKeys.tidList, p.tidList.toString()),
        s.put(PrefKeys.vpaList, p.vpaList.toString()),
        s.put(PrefKeys.merchantName, p.merchantName),
        s.put(PrefKeys.mobileNo, p.mobileNo),
        s.put(PrefKeys.email, p.email),
        s.put(PrefKeys.merchantAddress, p.merchantAddress),
        s.put(PrefKeys.accountNo, p.accountNo),
        s.put(PrefKeys.bankName, p.bankName),
        s.put(PrefKeys.branch, p.branch),
        s.put(PrefKeys.ifscCode, p.ifscCode),
        s.put(PrefKeys.language, p.language),
        s.put(PrefKeys.speakOutEnable, p.speakOutEnable),
        VoiceSettingsBridge.sync(enabled: p.speakOutEnable, language: p.language),
      ]);
    }
    return result;
  }

  Future<void> logout() async {
    // Stop risk pushes to this device first, but never hold logout up for more than 3 s.
    // The live token first: login wipes the stored copy.
    final live = _ref.read(deviceTokenProvider);
    final fcmToken = live.isNotEmpty ? live : _storage.getString(PrefKeys.deviceToken);
    if (fcmToken.isNotEmpty && _storage.accessToken.isNotEmpty) {
      await _ref
          .read(riskApiProvider)
          .unregisterDeviceToken(fcmToken)
          .timeout(const Duration(seconds: 3), onTimeout: () {})
          .catchError((Object _) {});
    }
    await _storage.wipeExcept({PrefKeys.merchantName, PrefKeys.mobileNo, PrefKeys.isOnboardingCompleted});
    _ref.read(profileProvider.notifier).set(null);
  }
}

final sessionServiceProvider = Provider<SessionService>(SessionService.new);
