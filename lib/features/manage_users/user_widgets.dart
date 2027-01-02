import 'package:flutter/material.dart';

import '../../app/app_shell.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';

// Shared pieces of the Manage Users screens (Android styles_manage_users.xml).

const umValue = TextStyle(fontSize: 13, height: 1.5, fontWeight: FontWeight.w500, color: AppColors.onyx);
const umHint = TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w500, color: AppColors.sonicSilver);

/// Logo bar, "‹ title" and the page, without the bottom bar.
class UserPage extends StatelessWidget {
  const UserPage({super.key, required this.title, required this.child, this.busy = false});

  final String title;
  final Widget child;
  final bool busy;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.white,
    appBar: const BrandAppBar(),
    body: SafeArea(
      top: false,
      child: LoadingOverlay(
        loading: busy,
        child: SubPage(title: title, background: AppColors.white, child: child),
      ),
    ),
  );
}

class UmLabel extends StatelessWidget {
  const UmLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.onyx),
    ),
  );
}

class UmError extends StatelessWidget {
  const UmError(this.text, {super.key});
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            text!,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.bostonUniversityRed),
          ),
        );
}

InputDecoration umInput(String hint, {bool enabled = true, Widget? prefixIcon}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
    prefixIcon: prefixIcon,
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: enabled ? AppColors.white : AppColors.brightGray,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    enabledBorder: border(AppColors.gainsboro),
    disabledBorder: border(AppColors.gainsboro),
    focusedBorder: border(AppColors.appThemeDark),
  );
}

const umInputText = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx);

class UmButton extends StatelessWidget {
  const UmButton(this.label, {super.key, required this.onPressed, this.outlined = false, this.color});

  final String label;
  final VoidCallback? onPressed;
  final bool outlined;

  /// Text colour of an outlined button.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const text = TextStyle(fontFamily: 'Montserrat', fontSize: 13, fontWeight: FontWeight.w700);
    const size = Size(0, 48);
    final child = Text(label, textAlign: TextAlign.center);
    return outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: color ?? AppColors.appThemeDark,
              side: const BorderSide(color: AppColors.appThemeDark),
              minimumSize: size,
              shape: shape,
              textStyle: text,
            ),
            child: child,
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.appThemeDark,
              foregroundColor: AppColors.white,
              disabledBackgroundColor: AppColors.sonicSilver,
              disabledForegroundColor: AppColors.white,
              minimumSize: size,
              shape: shape,
              textStyle: text,
            ),
            child: child,
          );
  }
}

class UserStatusBadge extends StatelessWidget {
  const UserStatusBadge({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: active ? AppColors.laSalleGreen : AppColors.sonicSilver,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      active ? 'Active' : 'Inactive',
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.white),
    ),
  );
}
