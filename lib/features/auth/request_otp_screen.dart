import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/ui/auth_dialogs.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/validators.dart';
import '../../data/api/vyapaar_api.dart';
import 'otp_flow.dart';

class RequestOtpScreen extends ConsumerStatefulWidget {
  const RequestOtpScreen.register({super.key}) : isForgotPin = false;
  const RequestOtpScreen.forgotPin({super.key}) : isForgotPin = true;

  final bool isForgotPin;

  @override
  ConsumerState<RequestOtpScreen> createState() => _RequestOtpScreenState();
}

class _RequestOtpScreenState extends ConsumerState<RequestOtpScreen> {
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    final error = Validators.phone(_phone.text);
    if (error != null) return AppToast.error(error);

    setState(() => _busy = true);
    final mobile = _phone.text.trim();
    final api = ref.read(vyapaarApiProvider);
    final result = widget.isForgotPin ? await api.forgotPasswordOtp(mobile) : await api.sendSignUpOtp(mobile);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
        context.push(
          Routes.verifyOtp,
          extra: OtpFlowArgs(mobileNo: mobile, isForgotPin: widget.isForgotPin),
        );
      case ApiFailure(:final message) when !widget.isForgotPin && isPhoneIncorrect(message):
        await showInvalidNumberDialog(context);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _phone.text.length == 10 && !_busy;
    final field = PhoneField(controller: _phone, enabled: !_busy, onChanged: (_) => setState(() {}));
    final button = PrimaryButton(label: 'Get OTP', enabled: ready, onPressed: _getOtp);

    if (widget.isForgotPin) {
      return AuthScaffold(
        loading: _busy,
        title: 'Forgot PIN',
        onBack: () => context.pop(),
        children: [
          const SizedBox(height: 8),
          Text('Please enter your number and we will send your OTP', style: AuthText.body.copyWith(fontSize: 12)),
          const SizedBox(height: 16),
          field,
          const SizedBox(height: 40),
          // Android's Forgot PIN button is inset 15 dp further than the field.
          Padding(padding: const EdgeInsets.symmetric(horizontal: 15), child: button),
        ],
      );
    }

    return AuthScaffold(
      loading: _busy,
      showLogo: true,
      footer: LinkText(prefix: 'Already having an account? ', link: 'Login', onTap: () => context.go(Routes.login)),
      children: [
        const SizedBox(height: 24),
        const Text('Sign Up', style: AuthText.headline),
        const SizedBox(height: 12),
        const Text('Enter your number', style: AuthText.subtitle),
        const SizedBox(height: 16),
        field,
        const SizedBox(height: 32),
        button,
      ],
    );
  }
}
