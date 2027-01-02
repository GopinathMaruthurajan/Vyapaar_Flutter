import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/routes.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_push.dart';
import '../network/api_client.dart';
import '../network/session_guard.dart';
import '../storage/app_storage.dart';
import '../storage/pref_keys.dart';
import '../voice/payment_voice.dart';
import 'firebase_setup.dart';
import 'push_routing.dart';

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Silent push: the Owner deactivated or deleted this user. Never shown as a notification.
  if (SessionGuard.isBlockedPush(message.data)) {
    try {
      DartPluginRegistrant.ensureInitialized();
      await SessionGuard(await AppStorage.create()).handlePush(message.data);
    } catch (e) {
      debugPrint('Background block failed: $e'); // the next API reply blocks instead
    }
    return;
  }
  if (!Platform.isAndroid) return;
  if (needsAppDisplay(message.data, hasNotificationBlock: message.notification != null)) {
    try {
      DartPluginRegistrant.ensureInitialized();
      final local = FlutterLocalNotificationsPlugin();
      await _initLocal(local);
      await _show(local, message);
    } catch (e) {
      debugPrint('Background notification failed: $e'); // still speak below
    }
  }
  await speakPaymentAlert(message.data['message'] as String?);
}

const _channel = AndroidNotificationChannel('Bijlipay Vyapaar', 'Default Channel');

Future<void> _initLocal(FlutterLocalNotificationsPlugin local, {void Function(NotificationResponse)? onTap}) async {
  await local.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: DarwinInitializationSettings(),
    ),
    onDidReceiveNotificationResponse: onTap,
  );
  await local
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(_channel);
}

Future<void> _show(FlutterLocalNotificationsPlugin local, RemoteMessage m) {
  final text = pushDisplay(m.data, title: m.notification?.title, body: m.notification?.body);
  return local.show(
    id: text.id,
    title: text.title,
    body: text.body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        icon: 'ic_notification',
        autoCancel: true,
        styleInformation: BigTextStyleInformation(text.body),
      ),
    ),
    payload: jsonEncode(m.data),
  );
}

Map<String, dynamic>? pendingPush;

class PushService {
  PushService(this._ref, this._router);

  final Ref _ref;
  final GoRouter _router;
  final _local = FlutterLocalNotificationsPlugin();

  Future<void> start() async {
    if (!firebaseReady) return;
    final fcm = FirebaseMessaging.instance;
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    await _initLocal(_local, onTap: (r) => _open(_decode(r.payload)));
    // Before the permission prompt and the token call: Home may be up by the time those finish.
    await _readLaunchPush(fcm);

    await fcm.requestPermission();
    // iOS shows the system banner itself while the app is open; Android needs a local notification.
    await fcm.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);

    // Token → X-DEVICE-TOKEN header (Android `MainActivity.firebaseToken`).
    final token = await fcm.getToken().catchError((_) => null);
    if (token != null) await _saveToken(token);
    fcm.onTokenRefresh.listen(_saveToken);

    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));
  }

  Future<void> _readLaunchPush(FirebaseMessaging fcm) async {
    var data = (await fcm.getInitialMessage())?.data;
    if (data == null && Platform.isAndroid) {
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) data = _decode(launch!.notificationResponse?.payload);
    }
    if (data != null && routeForPush(data) != null) pendingPush = data;
  }

  /// Drops the push token so pushes already registered for a blocked user stop arriving.
  Future<void> renewToken() async {
    if (!firebaseReady) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _saveToken(token);
    } catch (e) {
      debugPrint('Push token renewal failed: $e');
    }
  }

  void openPending() {
    final data = pendingPush;
    pendingPush = null;
    if (data != null) _open(data);
  }

  Future<void> _saveToken(String token) async {
    _ref.read(deviceTokenProvider.notifier).set(token);
    final storage = _ref.read(appStorageProvider);
    await storage.put(PrefKeys.deviceToken, token);
    // Risk pushes go to the token registered with the risk server (only while logged in).
    if (storage.isLoggedIn && storage.accessToken.isNotEmpty) {
      unawaited(_ref.read(riskApiProvider).registerDeviceToken(token));
    }
  }

  void _trackRiskClick(Map<String, dynamic> data) {
    if (!isRiskPush(data)) return;
    unawaited(
      _ref
          .read(riskApiProvider)
          .activity(
            RiskActivityEvent.notificationClicked,
            RiskActivitySource.push,
            caseId: riskCaseIdOf(data),
            notificationId: riskNotificationIdOf(data),
          ),
    );
  }

  Future<void> _showForeground(RemoteMessage m) async {
    if (SessionGuard.isBlockedPush(m.data)) return _ref.read(sessionGuardProvider).handlePush(m.data);
    final caseId = riskCaseIdOf(m.data);
    if (caseId != null) riskCaseChanges.add(caseId); // an open case reloads itself
    if (!Platform.isAndroid) return; // iOS: banner + spoken sound come from the system/extension
    unawaited(speakPaymentAlert(m.data['message'] as String?));
    await _show(_local, m);
  }

  void _open(Map<String, dynamic> data) {
    final target = routeForPush(data);
    if (target == null) return;
    final storage = _ref.read(appStorageProvider);
    if (!storage.isLoggedIn || storage.accessToken.isEmpty) {
      pendingPush = data; // handled after login
      return;
    }
    _trackRiskClick(data);
    openPushRoute(_router, target);
  }

  static Map<String, dynamic> _decode(String? payload) {
    try {
      return payload == null ? {} : Map<String, dynamic>.from(jsonDecode(payload) as Map);
    } catch (e) {
      debugPrint('Bad notification payload: $e');
      return {};
    }
  }
}

final pushServiceProvider = Provider<PushService>((ref) => PushService(ref, ref.read(routerProvider)));

void openPushRoute(GoRouter router, ({String route, Object? extra}) target) {
  if (target.route == Routes.transactions) {
    router.go(target.route);
  } else {
    router.push(target.route, extra: target.extra);
  }
}
