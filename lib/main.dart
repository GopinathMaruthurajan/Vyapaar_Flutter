import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'app/router.dart';
import 'core/firebase/firebase_setup.dart';
import 'core/firebase/push_service.dart';
import 'core/network/api_client.dart';
import 'core/storage/app_storage.dart';
import 'core/theme/app_theme.dart';
import 'core/ui/feedback.dart';
import 'data/session.dart';
import 'features/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dates are parsed/printed in English like Android's Locale.ENGLISH; en_US needs no locale-data load.
  Intl.defaultLocale = 'en_US';
  await initFirebase(); // no-op (and no crash) until the Firebase config files are added
  final storage = await AppStorage.create();

  runApp(ProviderScope(overrides: [appStorageProvider.overrideWithValue(storage)], child: const VyapaarApp()));
}

class VyapaarApp extends ConsumerStatefulWidget {
  const VyapaarApp({super.key});

  @override
  ConsumerState<VyapaarApp> createState() => _VyapaarAppState();
}

class _VyapaarAppState extends ConsumerState<VyapaarApp> {
  StreamSubscription<void>? _unauthorized;

  @override
  void initState() {
    super.initState();
    // 401 on any authenticated call → log out (Android MainActivity.logoutListener).
    _unauthorized = unauthorizedEvents.stream.listen((_) async {
      await ref.read(sessionServiceProvider).logout();
      AppToast.error('User has been logged out');
      ref.read(routerProvider).go(startRoute(ref.read(appStorageProvider)));
    });

    // Start push after the first frame: it updates providers (FCM token), which Riverpod
    // forbids while the widget tree is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(pushServiceProvider).start());
  }

  @override
  void dispose() {
    _unauthorized?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Bijlipay Vyapaar New',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
