import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/auth_profile.dart';
import '../data/risk/risk_activity.dart';
import '../features/auth/login_pin_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/otp_flow.dart';
import '../features/auth/request_otp_screen.dart';
import '../features/auth/set_pin_screen.dart';
import '../features/auth/verify_otp_screen.dart';
import '../features/home/home_screen.dart';
import '../features/maintenance/maintenance_screen.dart';
import '../features/manage_users/add_edit_user_screen.dart';
import '../features/manage_users/manage_users_screen.dart';
import '../features/manage_users/user_details_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/reports/request_report_screen.dart';
import '../features/risk_hold/risk_case_args.dart';
import '../features/risk_hold/risk_case_screen.dart';
import '../features/risk_hold/risk_hold_screen.dart';
import '../features/scanner/qr_scanner_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/support/support_screen.dart';
import '../features/transactions/charge_slip_screen.dart';
import '../features/transactions/detail_args.dart';
import '../features/transactions/static_qr_detail_screen.dart';
import '../features/transactions/transactions_screen.dart';
import 'app_shell.dart';
import 'routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  GoRoute over(String path, Widget Function(GoRouterState s) build) =>
      GoRoute(path: path, parentNavigatorKey: rootNavigatorKey, builder: (_, s) => build(s));

  StatefulShellBranch tab(String path, Widget screen, [List<GoRoute> inner = const []]) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (_, _) => screen, routes: inner)],
  );

  GoRoute page(String path, Widget Function(GoRouterState s) build) => GoRoute(path: path, builder: (_, s) => build(s));

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),

      // ---- Start-up & auth (phase 2)
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: Routes.maintenance,
        builder: (_, s) => MaintenanceScreen(initial: s.extra as MaintenanceData?),
      ),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: Routes.loginPin,
        builder: (_, s) => LoginPinScreen.afterNumber(mobileNo: s.extra! as String),
      ),
      GoRoute(path: Routes.loginWithPref, builder: (_, _) => const LoginPinScreen.saved()),
      GoRoute(path: Routes.register, builder: (_, _) => const RequestOtpScreen.register()),
      GoRoute(path: Routes.forgotPin, builder: (_, _) => const RequestOtpScreen.forgotPin()),
      GoRoute(
        path: Routes.verifyOtp,
        builder: (_, s) => VerifyOtpScreen(args: s.extra! as OtpFlowArgs),
      ),
      GoRoute(
        path: Routes.setPin,
        builder: (_, s) => SetPinScreen(args: s.extra! as OtpFlowArgs),
      ),

      // ---- Logged-in shell: 5 bottom tabs (Android bottom_nav_menu.xml)
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          tab(Routes.home, const HomeScreen()),
          tab(Routes.transactions, const TransactionsScreen(), [
            page('detail', (s) => ChargeSlipScreen(args: s.extra! as PosDetailArgs)),
            page('static-qr', (s) => StaticQrDetailScreen(args: s.extra! as StaticQrDetailArgs)),
          ]),
          tab(Routes.reports, const ReportsScreen(), [
            page('request', (s) => RequestReportScreen(settlementUrl: s.extra as String?)),
          ]),
          tab(Routes.profile, const ProfileScreen()),
          tab(Routes.support, const SupportScreen()),
        ],
      ),

      // ---- Full-screen pages over the shell
      over(Routes.qrScanner, (_) => const QrScannerScreen()),
      over(Routes.notifications, (_) => const NotificationsScreen()),
      over(Routes.riskHold, (s) => RiskHoldScreen(source: s.extra as RiskActivitySource? ?? RiskActivitySource.quickLink)),
      over(Routes.manageUsers, (_) => const ManageUsersScreen()),
      over(Routes.userDetails, (s) => UserDetailsScreen(userId: s.extra! as String)),
      over(Routes.editUser, (s) => AddEditUserScreen(userId: s.extra as String?)),
      over(Routes.riskCase, (s) => RiskCaseScreen(args: s.extra! as RiskCaseArgs)),
    ],
  );
});
