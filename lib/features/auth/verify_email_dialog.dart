import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';

Future<bool> showVerifyEmailDialog(BuildContext context, String email) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => VerifyEmailDialog(email: email),
  );
  return result ?? false;
}

class VerifyEmailDialog extends ConsumerStatefulWidget {
  const VerifyEmailDialog({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyEmailDialog> createState() => _VerifyEmailDialogState();
}

class _VerifyEmailDialogState extends ConsumerState<VerifyEmailDialog> {
  static const _cooldown = 30;

  final _otp = TextEditingController();
  Timer? _timer;
  int _secondsLeft = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _send(announce: false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _send({required bool announce}) async {
    if (_loading || widget.email.trim().isEmpty) return;
    _startCooldown();
    setState(() => _loading = true);
    final result = await ref.read(vyapaarApiProvider).sendEmailOtp(widget.email.trim());
    if (!mounted) return;
    setState(() => _loading = false);

    switch (result) {
      case ApiSuccess(:final data):
        _otp.clear();
        if (announce && (data.message?.trim().isNotEmpty ?? false)) AppToast.success(data.message!);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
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
    setState(() => _loading = true);
    final result = await ref.read(vyapaarApiProvider).verifyEmailOtp(widget.email.trim(), _otp.text);
    if (!mounted) return;
    setState(() => _loading = false);

    switch (result) {
      case ApiSuccess(:final data) when data.isVerified:
        AppToast.success(_nonBlank(data.message) ?? 'Email verified successfully');
        Navigator.pop(context, true);
      case ApiSuccess(:final data):
        AppToast.error(_nonBlank(data.message) ?? 'Invalid OTP. Please try again.');
        _otp.clear();
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  static String? _nonBlank(String? s) => (s?.trim().isNotEmpty ?? false) ? s : null;

  @override
  Widget build(BuildContext context) {
    final canVerify = _otp.text.length == 6 && !_loading;
    final canResend = _secondsLeft <= 0 && !_loading;

    return PopScope(
      canPop: !_loading,
      child: Dialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('VERIFY EMAIL', style: AuthText.header),
              const SizedBox(height: 8),
              const Text(
                'An OTP has been sent to the registered email id',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
              ),
              const SizedBox(height: 4),
              Text(widget.email, style: AuthText.subtitle.copyWith(fontSize: 13)),
              const SizedBox(height: 16),
              const Text('Enter 6-digit OTP', style: TextStyle(fontSize: 12, color: AppColors.onyx)),
              const SizedBox(height: 8),
              OtpInput(controller: _otp, enabled: !_loading, onChanged: (_) => setState(() {})),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Opacity(
                  opacity: canResend ? 1 : 0.4,
                  child: GestureDetector(
                    onTap: canResend ? () => _send(announce: true) : null,
                    child: Text(
                      _secondsLeft > 0 ? 'RESEND OTP in $_secondsLeft sec' : 'RESEND OTP',
                      style: AuthText.link,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_loading) const LinearProgressIndicator(color: AppColors.appThemeDark),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _loading ? null : () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.appThemeDark,
                        side: const BorderSide(color: AppColors.appThemeDark),
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PrimaryButton(label: 'Verify', enabled: canVerify, onPressed: _verify),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
