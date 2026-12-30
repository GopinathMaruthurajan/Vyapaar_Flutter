import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import 'otp_flow.dart';

class VerifyOtpScreen extends ConsumerStatefulWidget {
  const VerifyOtpScreen({super.key, required this.args});

  final OtpFlowArgs args;

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  static const _cooldown = 30;

  final _otp = TextEditingController();
  Timer? _timer;
  int _secondsLeft = _cooldown;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    final result = await ref.read(vyapaarApiProvider).verifyOtp(widget.args.mobileNo, _otp.text);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess():
        context.pushReplacement(Routes.setPin, extra: widget.args);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  Future<void> _resend() async {
    _startCooldown();
    setState(() => _busy = true);
    final api = ref.read(vyapaarApiProvider);
    final mobile = widget.args.mobileNo;
    final result = widget.args.isForgotPin ? await api.forgotPasswordOtp(mobile) : await api.sendSignUpOtp(mobile);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResend = _secondsLeft <= 0 && !_busy;
    return AuthScaffold(
      loading: _busy,
      title: 'Verify OTP',
      onBack: () => context.pop(),
      children: [
        const SizedBox(height: 24),
        const Text('Please enter the verification code', style: AuthText.body),
        const SizedBox(height: 24),
        OtpInput(controller: _otp, enabled: !_busy, onChanged: (_) => setState(() {})),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Opacity(
              opacity: canResend ? 1 : 0.4,
              child: GestureDetector(
                onTap: canResend ? _resend : null,
                child: Text('Resend code', style: AuthText.link.copyWith(fontWeight: FontWeight.w500)),
              ),
            ),
            if (_secondsLeft > 0) ...[
              const SizedBox(width: 4),
              Text(
                'in $_secondsLeft sec',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
              ),
            ],
          ],
        ),
        const SizedBox(height: 32),
        PrimaryButton(label: 'Verify', enabled: _otp.text.length == 6 && !_busy, onPressed: _verify),
      ],
    );
  }
}
