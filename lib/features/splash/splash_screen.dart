import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';

String startRoute(AppStorage s) {
  final onboarded = s.isOnboardingCompleted;
  if (s.isLoggedIn && s.accessToken.isNotEmpty) {
    return onboarded ? Routes.home : Routes.onboarding;
  }
  final hasSavedUser = s.getString(PrefKeys.mobileNo).isNotEmpty && s.getString(PrefKeys.merchantName).isNotEmpty;
  if (hasSavedUser) return Routes.loginWithPref;
  return onboarded ? Routes.login : Routes.onboarding;
}

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (mounted) context.go(startRoute(ref.read(appStorageProvider)));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Image.asset('assets/images/ic_splash_logo.png', width: 220)));
  }
}
