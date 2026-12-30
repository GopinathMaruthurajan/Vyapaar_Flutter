import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/anchored_dropdown.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/reports_support.dart';
import '../../data/models/requests.dart';
import '../../data/session.dart';
import '../home/home_data.dart';

Future<bool> showCreateTicketSheet(BuildContext context) async {
  final created = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _CreateTicketDialog(),
  );
  return created ?? false;
}

bool issueAllowsAttachment(String issue) {
  final s = issue.toLowerCase();
  return !(s.contains('paper roll') || s.contains('paperroll'));
}

class _CreateTicketDialog extends ConsumerStatefulWidget {
  const _CreateTicketDialog();

  @override
  ConsumerState<_CreateTicketDialog> createState() =>
      _CreateTicketDialogState();
}

class _CreateTicketDialogState extends ConsumerState<_CreateTicketDialog> {
  static const _pos = 'POS Terminal', _qr = 'Static QR';

  final _details = TextEditingController();
  List<IssueType> _issues = const [];
  String? _device;
  String? _id;
  String? _issue;
  XFile? _image;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadIssues();
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _loadIssues() async {
    final r = await ref.read(vyapaarApiProvider).issueTypes();
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data):
        setState(() => _issues = data);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (f == null) return AppToast.error('No image selected');
    setState(() => _image = f);
  }

  void _clear() {
    setState(() {
      _details.clear();
      _image = null;
      _device = null;
      _id = null;
      _issue = null;
    });
  }

  Future<void> _submit() async {
    final profile = ref.read(profileProvider);
    final tid = _device == _pos ? (_id ?? '') : '';
    final vpa = _device == _qr ? (_id ?? '') : '';
    final mid =
        profile?.tidList.where((t) => t.tid == tid).firstOrNull?.mid ?? '';
    final request = ReportAnIssueRequest(
      ticketTitle: _issue!,
      ticketDetails: _details.text.trim(),
      tid: tid,
      mid: mid,
      vpa: vpa,
    );

    setState(() => _busy = true);
    final image = _image != null && issueAllowsAttachment(_issue!)
        ? _image
        : null;
    final r = await ref
        .read(vyapaarApiProvider)
        .createTicket(
          query: {
            if (tid.isNotEmpty) 'tid': tid,
            if (vpa.isNotEmpty) 'vpa': vpa,
          },
          requestJson: jsonEncode(request.toJson()),
          // Same part shape as Android: filename "test", type image/*.
          attachment: image == null
              ? null
              : await MultipartFile.fromFile(
                  image.path,
                  filename: 'test',
                  contentType: DioMediaType('image', '*'),
                ),
        );
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
        Navigator.pop(context, true);
      case ApiFailure(:final message):
        AppToast.error(message);
        setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = MerchantIds.of(ref.watch(profileProvider));
    final devices = [
      if (ids.tids.isNotEmpty) _pos,
      if (ids.vpas.isNotEmpty) _qr,
    ];
    final options = _device == _qr ? ids.vpas : ids.tids;
    final hasInput =
        _device != null ||
        _id != null ||
        _issue != null ||
        _details.text.isNotEmpty ||
        _image != null;
    final ready =
        !_busy &&
        _device != null &&
        _id != null &&
        _issue != null &&
        _details.text.trim().isNotEmpty;
    final showAttachment = _issue == null || issueAllowsAttachment(_issue!);

    return Dialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height - 48,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Report an Issue',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.black,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy || !hasInput ? null : _clear,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.appThemeDark,
                      disabledForegroundColor: AppColors.appTheme,
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Clear All'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedDropdownField<String>(
                label: 'Device Type',
                value: _device,
                items: devices,
                enabled: !_busy,
                floatingLabelAlways: false,
                onChanged: (d) => setState(() {
                  _device = d;
                  _id = (d == _qr ? ids.vpas : ids.tids).firstOrNull;
                  _issue = null;
                }),
              ),
              if (_device != null) ...[
                const SizedBox(height: 12),
                OutlinedDropdownField<String>(
                  key: ValueKey(_device),
                  label: _device == _qr ? 'Static QR' : 'Terminal ID',
                  value: _id,
                  items: options,
                  enabled: !_busy,
                  floatingLabelAlways: false,
                  onChanged: (v) => setState(() => _id = v),
                ),
                const SizedBox(height: 12),
                OutlinedDropdownField<String>(
                  label: 'Type of Issues',
                  value: _issue,
                  items: [for (final issue in _issues) issue.description],
                  enabled: !_busy,
                  floatingLabelAlways: false,
                  onChanged: (v) => setState(() => _issue = v),
                ),
                const SizedBox(height: 12),
                Stack(
                  children: [
                    TextField(
                      controller: _details,
                      enabled: !_busy,
                      minLines: 5,
                      maxLines: 5,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.onyx,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Please describe the issue',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.sonicSilver,
                        ),
                        filled: false,
                        contentPadding: const EdgeInsets.fromLTRB(
                          12,
                          12,
                          44,
                          36,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.gainsboro,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.gainsboro,
                          ),
                        ),
                      ),
                    ),
                    if (showAttachment)
                      Positioned(
                        right: 2,
                        bottom: 0,
                        child: IconButton(
                          tooltip: _image?.name ?? 'Attach image',
                          icon: const Icon(
                            Icons.attach_file,
                            color: AppColors.sonicSilver,
                          ),
                          onPressed: _busy ? null : _pickImage,
                        ),
                      ),
                  ],
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(color: AppColors.appThemeDark),
              ],
              if (_device != null) ...[
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 84,
                      height: 44,
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.pop(context, false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.appThemeDark,
                          side: const BorderSide(
                            color: AppColors.appThemeDark,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 82,
                      child: PrimaryButton(
                        label: 'Create',
                        enabled: ready,
                        onPressed: _submit,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
