import 'package:flutter/foundation.dart';

import '../../core/config/env.dart';

class ZippyConfig {
  ZippyConfig._();

  static const _debugToken = String.fromEnvironment('ZIPPY_DEBUG_TOKEN');

  /// Manually minted JWT for demos, passed with `--dart-define=ZIPPY_DEBUG_TOKEN=…`. Used only when
  /// the backend token call fails, and ignored outside debug builds of the staging flavor.
  static String? get debugToken => kDebugMode && Env.isStaging && _debugToken.isNotEmpty ? _debugToken : null;

  /// The token travels in the URL fragment, which is never sent to the server and which Zippy wipes
  /// from history on load. Without a token Zippy shows its own mobile + OTP login.
  static Uri chatUri(String? jwt) {
    final base = Uri.parse(Env.zippyUrl);
    return jwt == null ? base : base.replace(fragment: 'oauth_token=$jwt');
  }

  static bool isZippyPage(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.hasAuthority && uri.origin == Uri.parse(Env.zippyUrl).origin;
  }
}
