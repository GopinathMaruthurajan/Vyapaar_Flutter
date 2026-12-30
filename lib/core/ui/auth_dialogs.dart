import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

Future<bool> showUnrecognizedNumberDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _AuthDialog(
      title: 'Oops! Unrecognized Number',
      message: 'This number is not registered. Please sign up to create an account',
      actions: [
        _DialogButton(label: 'Cancel', primary: false, onTap: () => Navigator.pop(ctx, false)),
        _DialogButton(label: 'Sign Up', primary: true, onTap: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return result ?? false;
}

Future<void> showInvalidNumberDialog(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (ctx) => _AuthDialog(
    title: 'Invalid Number',
    message: 'Mobile number entered is incorrect. Please contact Bijlipay customer service',
    actions: [_DialogButton(label: 'OK', primary: true, onTap: () => Navigator.pop(ctx))],
  ),
);

bool isUserNotFound(String message) => message.toLowerCase().contains('user not found');
bool isPhoneIncorrect(String message) => message.toLowerCase().contains('phone number entered is incorrect');

class _AuthDialog extends StatelessWidget {
  const _AuthDialog({required this.title, required this.message, required this.actions});

  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    // Android dialog_unrecognized_number_layout: orange "!" badge beside the title,
    // left-aligned grey message, right-aligned buttons.
    return Dialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 19),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.vividTangelo, shape: BoxShape.circle),
                  child: const Text(
                    '!',
                    style: TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.sonicSilver,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 12), a],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({required this.label, required this.primary, required this.onTap});

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: primary ? AppColors.appThemeDark : AppColors.white,
          foregroundColor: primary ? AppColors.white : AppColors.appThemeDark,
          side: primary ? null : const BorderSide(color: AppColors.appThemeDark, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 13),
        ),
        child: Text(label.toUpperCase()),
      ),
    );
  }
}
