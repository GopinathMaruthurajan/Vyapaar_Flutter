import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_colors.dart';

class AppToast {
  AppToast._();

  static void error(String message) => _show(message, AppColors.bostonUniversityRed);
  static void success(String message) => _show(message, AppColors.laSalleGreen);

  static void _show(String message, Color bg) {
    if (message.isEmpty) return;
    Fluttertoast.showToast(msg: message, backgroundColor: bg, textColor: AppColors.white);
  }
}

class LoadingOverlay extends StatelessWidget {
  const LoadingOverlay({super.key, required this.loading, required this.child});

  final bool loading;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (loading)
          const Positioned.fill(
            child: ColoredBox(
              color: AppColors.black90,
              child: Center(child: SizedBox(width: 120, height: 120, child: _Loader())),
            ),
          ),
      ],
    );
  }
}

class _Loader extends StatelessWidget {
  const _Loader();

  @override
  Widget build(BuildContext context) => Lottie.asset('assets/lottie/loader.json');
}
