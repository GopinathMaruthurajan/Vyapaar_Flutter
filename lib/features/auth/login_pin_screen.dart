import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/validators.dart';
import '../../data/session.dart';

class LoginPinScreen extends ConsumerStatefulWidget {
  const LoginPinScreen.afterNumber({super.key, required String this.mobileNo}) : saved = false;
  const LoginPinScreen.saved({super.key}) : mobileNo = null, saved = true;

  final String? mobileNo;
  final bool saved;

  @override
  ConsumerState<LoginPinScreen> createState() => _LoginPinScreenState();
}

class _LoginPinScreenState extends ConsumerState<LoginPinScreen> {
  final _pin = TextEditingController();
  bool _busy = false;

  late final AppStorage _storage = ref.read(appStorageProvider);
  late final String _mobile = widget.mobileNo ?? _storage.getString(PrefKeys.mobileNo);

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final error = Validators.phone(_mobile) ?? Validators.pin(_pin.text);
    if (error != null) return AppToast.error(error);

    setState(() => _busy = true);
    final result = await ref.read(sessionServiceProvider).login(_mobile, _pin.text);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess():
        context.go(Routes.home);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _pin.text.length == 4 && !_busy;
    final pinForm = [
      PinField(controller: _pin, enabled: !_busy, onChanged: (_) => setState(() {})),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onTap: _busy ? null : () => context.push(Routes.forgotPin),
          child: const Text('Forgot PIN?', style: AuthText.link),
        ),
      ),
      const SizedBox(height: 32),
      PrimaryButton(label: 'Login', enabled: ready, onPressed: _login),
    ];

    if (!widget.saved) {
      return AuthScaffold(
        loading: _busy,
        title: 'Pin',
        onBack: () => context.pop(),
        children: [
          const SizedBox(height: 24),
          const Text('Enter your PIN to login', style: AuthText.body),
          const SizedBox(height: 24),
          ...pinForm,
        ],
      );
    }

    final name = _storage.getString(PrefKeys.merchantName);
    return AuthScaffold(
      loading: _busy,
      showLogo: true,
      footer: LinkText(prefix: 'Don’t have login? ', link: 'Sign Up', onTap: () => context.go(Routes.login)),
      children: [
        const SizedBox(height: 24),
        // "Hello " regular, merchant name bold — as Android's CustomTypefaceSpan.
        Text.rich(
          TextSpan(
            style: AuthText.headline.copyWith(fontWeight: FontWeight.w400),
            children: [
              const TextSpan(text: 'Hello '),
              TextSpan(
                text: '$name!',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Enter your PIN to get started', style: AuthText.subtitle),
        const SizedBox(height: 16),
        // Masked saved number; edit icon goes back to the number screen.
        InputDecorator(
          decoration: authFieldDecoration(
            'Mobile Number',
            suffixIcon: IconButton(
              icon: const Icon(Icons.edit_outlined, color: AppColors.appThemeDark),
              onPressed: _busy ? null : () => context.go(Routes.login),
            ),
          ),
          child: Text(
            maskPhoneNumber(_mobile),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx),
          ),
        ),
        const SizedBox(height: 16),
        ...pinForm,
      ],
    );
  }
}
