import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class VoiceSettingsBridge {
  VoiceSettingsBridge._();

  static const _channel = MethodChannel('com.bijlipay.merchant/voice_settings');

  static Future<void> sync({required bool enabled, required String language}) async {
    if (!Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('setVoiceSettings', {'enabled': enabled, 'language': language});
    } on MissingPluginException {
      // Extension/channel not set up yet in Xcode — harmless.
    } catch (e) {
      debugPrint('Voice settings sync failed: $e');
    }
  }
}
