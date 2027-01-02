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
import '../../data/api/vyapaar_api.dart';
import '../../data/models/requests.dart';
import 'otp_flow.dart';

class SetPinScreen extends ConsumerStatefulWidget {
  const SetPinScreen({super.key, required this.args});

  final OtpFlowArgs args;

  @override
  ConsumerState<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends ConsumerState<SetPinScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _showPin = false;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = Validators.phone(widget.args.mobileNo) ?? Validators.pinMatch(_pin.text, _confirm.text);
    if (error != null) return AppToast.error(error);

    setState(() => _busy = true);
    await ref.read(appStorageProvider).wipeExcept({PrefKeys.isOnboardingCompleted});
    final api = ref.read(vyapaarApiProvider);
    final request = LoginRequest(mobileNo: widget.args.mobileNo.trim(), password: _pin.text);
    final result = widget.args.isForgotPin ? await api.updatePassword(request) : await api.register(request);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
        context.go(Routes.login);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _pin.text.length == 4 && _confirm.text.length == 4 && !_busy;
    void changed(String _) => setState(() {});

    return AuthScaffold(
      loading: _busy,
      title: widget.args.isForgotPin && !widget.args.isFirstPin ? 'Reset PIN' : 'Set PIN',
      children: [
        const SizedBox(height: 24),
        const Text('Please enter 4 digit PIN', style: AuthText.body),
        const SizedBox(height: 24),
        PinField(controller: _pin, enabled: !_busy, obscure: !_showPin, onChanged: changed),
        const SizedBox(height: 16),
        PinField(controller: _confirm, label: 'Confirm Pin', enabled: !_busy, obscure: !_showPin, onChanged: changed),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _showPin,
          onChanged: (v) => setState(() => _showPin = v ?? false),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppColors.appThemeDark,
          title: const Text(
            'Show PIN',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.sonicSilver),
          ),
        ),
        const SizedBox(height: 24),
        PrimaryButton(label: 'Create', enabled: ready, onPressed: _submit),
      ],
    );
  }
}
