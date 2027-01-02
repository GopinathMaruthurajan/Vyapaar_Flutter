import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/network/session_guard.dart';
import '../../core/ui/auth_dialogs.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/validators.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/common.dart';
import '../../data/models/requests.dart';
import 'blocked_dialog.dart';
import 'otp_flow.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // A block that arrived while the app was closed is explained here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showPendingBlockDialog(context, ref.read(sessionGuardProvider));
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final error = Validators.phone(_phone.text);
    if (error != null) return AppToast.error(error);

    setState(() => _busy = true);
    final mobile = _phone.text.trim();
    final api = ref.read(vyapaarApiProvider);
    var result = await api.verifyUser(VerifyUserRequest(mobile));
    // The user has no PIN yet (a new Manager): send the OTP that lets them set one.
    final firstPin = result is ApiSuccess<BaseResponse> && result.data.pinSet == false;
    if (firstPin) result = await api.forgotPasswordOtp(mobile);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess() when firstPin:
        // Uses the forgot PIN APIs: the user exists, only the PIN is missing.
        context.push(
          Routes.verifyOtp,
          extra: OtpFlowArgs(mobileNo: mobile, isForgotPin: true, isFirstPin: true),
        );
      case ApiSuccess():
        context.push(Routes.loginPin, extra: mobile);
      case ApiFailure(:final message) when isUserNotFound(message):
        if (await showUnrecognizedNumberDialog(context) && mounted) context.push(Routes.register);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _phone.text.length == 10 && !_busy;
    return AuthScaffold(
      loading: _busy,
      showLogo: true,
      footer: LinkText(prefix: 'Don’t have login? ', link: 'Sign Up', onTap: () => context.push(Routes.register)),
      children: [
        const SizedBox(height: 24),
        const Text('Welcome to Bijlipay’s\nmerchant app', style: AuthText.headline),
        const SizedBox(height: 12),
        const Text('Enter your number to get started', style: AuthText.subtitle),
        const SizedBox(height: 16),
        PhoneField(controller: _phone, enabled: !_busy, onChanged: (_) => setState(() {})),
        const SizedBox(height: 32),
        PrimaryButton(label: 'Continue', enabled: ready, onPressed: _continue),
      ],
    );
  }
}
