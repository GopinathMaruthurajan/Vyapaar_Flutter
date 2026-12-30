import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Mirrors Profile → "QR Sticker Voice Out" into the App Group so the
    // VoiceAlert notification extension can read it (see lib/core/voice/voice_settings_bridge.dart).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VoiceSettings") {
      let channel = FlutterMethodChannel(
        name: "com.bijlipay.merchant/voice_settings",
        binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "setVoiceSettings",
              let args = call.arguments as? [String: Any] else {
          result(FlutterMethodNotImplemented)
          return
        }
        let shared = UserDefaults(suiteName: VoiceShared.appGroup)
        shared?.set(args["enabled"] as? Bool ?? false, forKey: VoiceShared.enabledKey)
        shared?.set(args["language"] as? String ?? "", forKey: VoiceShared.languageKey)
        result(nil)
      }
    }
  }
}

/// Keys shared with the VoiceAlert extension (same values in VoiceAlert/NotificationService.swift).
enum VoiceShared {
  static let appGroup = "group.com.bijlipay.merchant"
  static let enabledKey = "voice_enabled"
  static let languageKey = "voice_language"
}
