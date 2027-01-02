# Vyapaar (Flutter)

Flutter rewrite of the Bijlipay Vyapaar merchant app (`../VyapaarApp`), targeting Android and iOS.
App id / bundle id: `com.bijlipay.merchant.flu` (`.flu` identifies the Flutter app).
This is a distinct app identity from `com.bijlipay.merchant`; it will install separately and
cannot update the existing native app.

## Run

Environment (Android flavor equivalent) is passed with `--dart-define-from-file`:

```bash
flutter run --dart-define-from-file=env/staging.json
flutter run --dart-define-from-file=env/production.json
```

iOS builds need a Mac with Xcode: `flutter build ipa --dart-define-from-file=env/production.json`.

## Layout

| Path | Android equivalent |
|---|---|
| `lib/core/network/api_client.dart` | `RetrofitFactory` + `ApiManager.call` |
| `lib/data/api/vyapaar_api.dart` | `ApiHelper` (all endpoints) |
| `lib/data/models/` | `data/request`, `data/response` |
| `lib/core/storage/app_storage.dart` | `PreferenceHelper` (token + PIN in Keychain/Keystore) |
| `lib/core/theme/` | `values/colors.xml`, Montserrat fonts |
| `lib/app/routes.dart`, `router.dart` | `navigation/mobile_navigation.xml` |
| `lib/features/zippy/` | `ui/zippy/` (chatbot sheet; `ZIPPY_URL` in `env/*.json`) |
| `lib/features/manage_users/` | `ui/manage_users/` (Owner adds Managers) |
| `lib/data/user_session.dart` | `data/UserSession` (Owner or Manager, assigned TIDs / VPAs) |
| `lib/core/network/session_guard.dart` | `remote/SessionGuard` (blocked users, token renewal) |
| `lib/features/<screen>/` | `ui/<screen>/` |

API calls return `ApiResult` (`ApiSuccess` / `ApiFailure`); nothing is toasted automatically —
screens decide what to show.

### User management and its dummy backend

The proposed API is in `docs/user-management-api.md`; the backend does not have it yet. Until then
`USER_MGMT_MOCK` in `env/staging.json` answers those calls inside the app (data is lost on restart).
It must stay `"false"` in `env/production.json`. In a staging build:

- Log in as 9000000001 (no PIN yet), 9000000002 (deactivated) or 9000000003 (deleted).
- Open a user and tap **TEST: VIEW APP AS THIS MANAGER**; **TEST OPTIONS** on My Account goes back
  to the Owner or simulates being deactivated or deleted.

How to remove it is described in `lib/data/mock/mock_data.dart`.

## Status

- [x] Phase 1 — foundation (config, theme, storage, networking, models, routing, splash)
- [x] Phase 2 — auth flows (onboarding, maintenance, login, saved login, PIN, register, forgot PIN, OTP, set/reset PIN, email OTP dialog)
- [x] Phase 3 — app shell (top bar + 5 tabs), home, profile, add TID/VPA, my device, QR scanner
- [x] Phase 4 — transactions (POS + Static QR lists, filters, totals, xlsx export, charge slip, static-QR detail)
- [x] Phase 5 — reports (transaction/settlement lists, request report, PDF/Excel download) & risk hold
- [x] Phase 6 — notifications (Risk Hold / Settlement tabs) & support (issue tickets + report-an-issue form)
- [x] Phase 7 — QR scan, Firebase (push, analytics, Crashlytics, Remote Config force update) — Android wired; iOS needs the steps below

### Firebase setup

Register new Firebase apps for the `.flu` identifiers. The Android build requires its updated
`google-services.json`; on iOS, push/analytics/crash reports/update check remain unavailable until
the new app's `GoogleService-Info.plist` is added.

1. Firebase console → project `merchant-91b0e` → add an **iOS app** with bundle ID `com.bijlipay.merchant.flu`.
2. Download `GoogleService-Info.plist` → drag into `ios/Runner/` in Xcode (target *Runner*, "Copy items if needed").
3. Apple Developer → Keys → create an **APNs key** (.p8) → upload it in Firebase → Project settings → Cloud Messaging → Apple app configuration.
4. Xcode → Runner → *Signing & Capabilities* → add **Push Notifications** and **Background Modes → Remote notifications**.
5. Once the app is on the App Store, put its numeric id in `env/production.json` → `APP_STORE_ID` (force-update link).

Android needs a Firebase Android app registered with package name `com.bijlipay.merchant.flu`.
Download its updated `google-services.json` and replace `android/app/google-services.json`;
the current file is registered for the native app's package and will not match this Flutter app.
- [x] Phase 8 — payment voice alerts: Android done (flutter_tts); iOS extension code ready, needs the Xcode steps below

### iOS payment voice alert (on the Mac)

Code is in `ios/VoiceAlert/` (Swift extension) and `ios/Runner/AppDelegate.swift` (settings bridge).

1. Xcode → File → New → Target → **Notification Service Extension**, name `VoiceAlert`,
   bundle ID `com.bijlipay.merchant.flu.VoiceAlert`, language Swift. Don't activate the scheme.
2. Delete the generated `NotificationService.swift` / `Info.plist`, and add the files from
   `ios/VoiceAlert/` to the VoiceAlert target instead.
3. Signing & Capabilities → add **App Groups** → `group.com.bijlipay.merchant` on **both** Runner and VoiceAlert
   (VoiceAlert can use `ios/VoiceAlert/VoiceAlert.entitlements`).
4. Set VoiceAlert's deployment target to the same as Runner.

**Backend change required:** payment pushes to iOS devices must include `"mutable-content": 1`
in the APNs payload (FCM: `apns.payload.aps.mutable-content = 1`) and keep the text in the
`message` data key, e.g. `Transaction Amount of INR 250.50 successful in vpa: shop@axis`.
Without `mutable-content` iOS shows the notification but never runs the extension, so nothing is spoken.

Note: if the iPhone has no Tamil/Hindi voice installed, the extension speaks the English
sentence instead. Check Tamil on a real device (Settings → Accessibility → Spoken Content → Voices).
- [ ] Phase 9 — store release: icon, launch screen, app name and Android signing set up; store steps below

## Release checklist

**Both**
- [ ] Bump `version:` in `pubspec.yaml` — the `+N` build number must be higher than the live Android
      versionCode (native app source is at 52) and is also what the Remote Config force-update check compares.
- [ ] Test against staging on real Android + iPhone: login, home, transactions, charge slip share,
      report download, ticket with attachment, push tap, voice alert (QR payment).
- [ ] Backend: `mutable-content: 1` on iOS payment pushes (see voice alert section).

**Android (Play Store — publish as a separate Flutter app listing)**
- [ ] Create `android/key.properties` pointing at the native app's **existing upload keystore**
      (see comment in `android/app/build.gradle.kts`). A different key = Play rejects the upload.
- [ ] `flutter build appbundle --release --dart-define-from-file=env/production.json`
- [ ] Upload `build/app/outputs/bundle/release/app-release.aab` to an internal-testing track first.

**iOS (new App Store listing, on the Mac)**
- [ ] Apple Developer Program membership; App ID `com.bijlipay.merchant.flu` with Push + App Groups.
- [ ] Firebase iOS app + `GoogleService-Info.plist` + APNs key (Firebase section above).
- [ ] VoiceAlert extension target (voice alert section above).
- [ ] Replace the app icon with a 1024×1024 master (`flutter_launcher_icons.yaml`), then
      `dart run flutter_launcher_icons`.
- [ ] App Store Connect: create the app, privacy questionnaire (camera, photos, crash data,
      analytics), screenshots, privacy-policy URL, demo merchant login for App Review.
- [ ] `flutter build ipa --release --dart-define-from-file=env/production.json` → upload via
      Xcode Organizer or Transporter → TestFlight → submit.
- [ ] After approval, set `APP_STORE_ID` in `env/production.json` for the force-update link.

Vector drawables (`res/drawable/*.xml`) are converted to SVG per screen as each phase needs them;
raster images are already in `assets/images/`.
