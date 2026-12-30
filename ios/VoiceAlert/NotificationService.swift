import AVFoundation
import UserNotifications

/// Speaks QR payment alerts on iOS ("250 rupees received on Bijlipay").
///
/// iOS doesn't let an app run text-to-speech in the background, so this Notification Service
/// Extension renders the sentence to an audio file and attaches it as the notification's sound.
/// Rules match lib/core/voice/payment_voice.dart (and Android `Application.speakOut`).
///
/// Needs (see README → "iOS payment voice alert"):
/// * the push to carry `"mutable-content": 1` in its APNs payload
/// * App Group `group.com.bijlipay.merchant` on both Runner and VoiceAlert targets
final class NotificationService: UNNotificationServiceExtension {
  private static let appGroup = "group.com.bijlipay.merchant"  // same as Runner/AppDelegate.swift
  private static let enabledKey = "voice_enabled"
  private static let languageKey = "voice_language"

  private var contentHandler: ((UNNotificationContent) -> Void)?
  private var content: UNMutableNotificationContent?
  private let synthesizer = AVSpeechSynthesizer()
  private var audioFile: AVAudioFile?

  override func didReceive(
    _ request: UNNotificationRequest,
    withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
  ) {
    self.contentHandler = contentHandler
    guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else {
      return contentHandler(request.content)
    }
    self.content = content

    let shared = UserDefaults(suiteName: Self.appGroup)
    guard shared?.bool(forKey: Self.enabledKey) == true,
          let message = content.userInfo["message"] as? String,
          var utterance = PaymentUtterance.make(
            message: message, language: shared?.string(forKey: Self.languageKey) ?? ""),
          let soundsDir = Self.soundsDirectory()
    else { return finish() }

    // No Tamil/Hindi voice installed on this iPhone → say it in English rather than garble it.
    var voice = AVSpeechSynthesisVoice(language: utterance.locale)
    if voice == nil, let english = PaymentUtterance.make(message: message, language: "english") {
      utterance = english
      voice = AVSpeechSynthesisVoice(language: english.locale)
    }

    Self.removeOldSounds(in: soundsDir)
    let fileName = "payment_\(Int(Date().timeIntervalSince1970 * 1000)).caf"
    let url = soundsDir.appendingPathComponent(fileName)

    let speech = AVSpeechUtterance(string: utterance.text)
    speech.voice = voice

    synthesizer.write(speech) { [weak self] buffer in
      guard let self, let pcm = buffer as? AVAudioPCMBuffer else { return }
      if pcm.frameLength == 0 {  // end of speech
        self.audioFile = nil
        self.content?.sound = UNNotificationSound(named: UNNotificationSoundName(fileName))
        self.finish()
        return
      }
      do {
        if self.audioFile == nil {
          self.audioFile = try AVAudioFile(
            forWriting: url, settings: pcm.format.settings,
            commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
        }
        try self.audioFile?.write(from: pcm)
      } catch {
        self.finish()  // fall back to the default sound
      }
    }
  }

  override func serviceExtensionTimeWillExpire() {
    finish()
  }

  private func finish() {
    guard let handler = contentHandler, let content else { return }
    contentHandler = nil
    handler(content)
  }

  /// iOS looks for custom notification sounds in <App Group>/Library/Sounds.
  private static func soundsDirectory() -> URL? {
    guard let group = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup) else { return nil }
    let dir = group.appendingPathComponent("Library/Sounds", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Keep the folder small: drop clips older than an hour.
  private static func removeOldSounds(in dir: URL) {
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(
      at: dir, includingPropertiesForKeys: [.creationDateKey]) else { return }
    let cutoff = Date().addingTimeInterval(-3600)
    for file in files {
      let created = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate
      if let created, created < cutoff { try? fm.removeItem(at: file) }
    }
  }
}

/// Swift twin of `paymentUtterance` in lib/core/voice/payment_voice.dart — keep in sync.
enum PaymentUtterance {
  static func make(message: String, language: String) -> (locale: String, text: String)? {
    guard !message.isEmpty, !message.contains("Settlement"),
          message.lowercased().contains("vpa"),
          let start = message.range(of: "INR"),
          let end = message.range(of: "successful"),
          start.upperBound <= end.lowerBound
    else { return nil }

    let amount = message[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces)
    let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
    let rupees = parts.first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    guard !rupees.isEmpty else { return nil }
    var paise = 0
    if parts.count > 1 {
      let p = String(parts[1]).trimmingCharacters(in: .whitespaces)
      paise = Int(String((p + "00").prefix(2))) ?? 0
    }
    let whole = paise == 0

    switch language.lowercased() {
    case "english":
      return ("en-IN", whole
        ? "\(rupees) rupees received on Bijlipay"
        : "\(rupees) rupees and \(paise) paise received on Bijlipay")
    case "tamil":
      return ("ta-IN", whole
        ? "\(rupees) ரூபாய் Bijlipay வில் பெறப்பட்ட பணம்"
        : "\(rupees) ரூபாய் மற்றும் \(paise) பைசா Bijlipay வில் பெறப்பட்ட பணம்")
    case "hindi":
      return ("hi-IN", whole
        ? "Bijlipay पर \(rupees) रुपये प्राप्त हुए"
        : "Bijlipay पर \(rupees) रुपये और \(paise) पैसे प्राप्त हुए")
    default:
      return nil
    }
  }
}
