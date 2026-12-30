import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/common.dart';
import '../../data/models/requests.dart';
import '../../data/session.dart';
import '../scanner/qr_scanner_screen.dart';

Future<bool> showAddTidVpaDialog(BuildContext context, {required bool isVpa}) async {
  final added = await showDialog<bool>(
    context: context,
    builder: (_) => _AddTidVpaDialog(isVpa: isVpa),
  );
  return added ?? false;
}

class _AddTidVpaDialog extends ConsumerStatefulWidget {
  const _AddTidVpaDialog({required this.isVpa});

  final bool isVpa;

  @override
  ConsumerState<_AddTidVpaDialog> createState() => _AddTidVpaDialogState();
}

class _AddTidVpaDialogState extends ConsumerState<_AddTidVpaDialog> {
  final _tid = TextEditingController();
  String? _vpa;
  bool _busy = false;

  @override
  void dispose() {
    _tid.dispose();
    super.dispose();
  }

  String get _mobile => ref.read(appStorageProvider).getString(PrefKeys.mobileNo).trim();

  Future<void> _addTid() async {
    final tid = _tid.text.trim();
    if (tid.length < 8) return AppToast.error('Please enter valid TID');
    await _submit(ref.read(vyapaarApiProvider).addTid(AddTidRequest(mobileNo: _mobile, tid: tid)));
  }

  Future<void> _scanVpa() async {
    final raw = await context.push<String>(Routes.qrScanner);
    if (!mounted) return;
    final vpa = raw == null ? null : vpaFromQr(raw);
    if (vpa == null) return AppToast.error('No result found');
    setState(() => _vpa = vpa);
    await _submit(ref.read(vyapaarApiProvider).addVpa(AddVpaRequest(mobileNo: _mobile, vpa: vpa)));
  }

  Future<void> _submit(Future<ApiResult<BaseResponse>> call) async {
    setState(() => _busy = true);
    final result = await call;
    if (!mounted) return;

    switch (result) {
      // Android treats a 200 with no `data` as a rejection and shows the message.
      case ApiSuccess(:final data) when data.data != null:
        AppToast.success(data.message ?? '');
        await ref.read(sessionServiceProvider).refreshProfile();
        if (mounted) Navigator.pop(context, true);
      case ApiSuccess(:final data):
        AppToast.error(data.message ?? '');
        Navigator.pop(context, false);
      case ApiFailure(:final message):
        AppToast.error(message);
        setState(() => _busy = false);
    }
  }

  @override
  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      onPressed: _busy ? null : (widget.isVpa ? _scanVpa : _addTid),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.appThemeDark,
        minimumSize: const Size(0, 54),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 16, fontWeight: FontWeight.w700),
      ),
      child: Text(widget.isVpa ? 'SCAN' : 'ADD'),
    );

    return Dialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      child: SizedBox(
        width: MediaQuery.sizeOf(context).width,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.isVpa ? 'Add VPA' : 'Add TID',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.onyx),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: widget.isVpa
                        ? Text(
                            _vpa ?? 'Scan to add VPA',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.sonicSilver,
                            ),
                          )
                        : TextField(
                            controller: _tid,
                            enabled: !_busy,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]'))],
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              hintText: 'TID Number',
                              hintStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.sonicSilver,
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: AppColors.sonicSilver),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: AppColors.appThemeDark, width: 1.5),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 16),
                  button,
                ],
              ),
              if (_busy) ...[const SizedBox(height: 12), const LinearProgressIndicator(color: AppColors.appThemeDark)],
            ],
          ),
        ),
      ),
    );
  }
}
