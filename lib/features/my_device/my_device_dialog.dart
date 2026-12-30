import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/auth_widgets.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/requests.dart';

Future<void> showMyDeviceDialog(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _MyDeviceDialog());

class _MyDeviceDialog extends ConsumerStatefulWidget {
  const _MyDeviceDialog();

  @override
  ConsumerState<_MyDeviceDialog> createState() => _MyDeviceDialogState();
}

class _MyDeviceDialogState extends ConsumerState<_MyDeviceDialog> {
  final _serial = TextEditingController();
  final _picker = ImagePicker();
  XFile? _front;
  XFile? _back;
  bool _busy = false;

  bool get _ready => !_busy && _serial.text.trim().isNotEmpty && _front != null && _back != null;

  @override
  void dispose() {
    _serial.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final raw = await context.push<String>(Routes.qrScanner);
    if (raw != null && mounted) setState(() => _serial.text = raw.trim());
  }

  Future<void> _capture({required bool front, required ImageSource source}) async {
    try {
      // Resize/compress like Android `Utils.compressImage` before upload.
      final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 70);
      if (file != null && mounted) setState(() => front ? _front = file : _back = file);
    } catch (_) {
      AppToast.error('Camera permission is required to capture the device images.');
    }
  }

  Future<void> _submit() async {
    if (_serial.text.trim().isEmpty) return AppToast.error('Please scan or enter the device serial number.');
    if (_front == null || _back == null) {
      return AppToast.error('Please capture both the front and back images of the device.');
    }
    if (!await _confirm() || !mounted) return;

    setState(() => _busy = true);
    final api = ref.read(vyapaarApiProvider);

    Future<String?> upload(XFile f, String name) async {
      final r = await api.uploadFile(
        fileNameOriginal: name,
        file: await MultipartFile.fromFile(f.path, filename: f.name, contentType: DioMediaType('image', 'jpeg')),
      );
      switch (r) {
        case ApiSuccess(:final data):
          return data.fileId;
        case ApiFailure(:final message):
          AppToast.error(message);
          return null;
      }
    }

    final frontId = await upload(_front!, 'new_front');
    final backId = frontId == null ? null : await upload(_back!, 'new_back');
    if (frontId == null || backId == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }

    final result = await api.newDeviceScanPick(
      NewDeviceScanPickRequest(
        serialNumber: _serial.text.trim(),
        newDeviceFrontPicture: frontId,
        newDeviceFrontPictureMimeType: 'image/jpeg',
        newDeviceBackPicture: backId,
        newDeviceBackPictureMimeType: 'image/jpeg',
      ),
    );
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
        Navigator.pop(context);
      case ApiFailure(:final message):
        AppToast.error(message);
        setState(() => _busy = false);
    }
  }

  Future<bool> _confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        content: const Text(
          'By proceeding, you confirm that the device replacement request complies with the '
          'applicable terms and conditions.',
          style: AuthText.body,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          SizedBox(
            width: 110,
            child: PrimaryButton(label: 'Proceed', enabled: true, onPressed: () => Navigator.pop(ctx, true)),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    Widget photoRow(String title, {required bool front}) {
      final captured = (front ? _front : _back) != null;
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                if (captured) const Text('Captured', style: TextStyle(fontSize: 11, color: AppColors.laSalleGreen)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Camera',
            icon: const Icon(Icons.photo_camera_outlined, color: AppColors.appThemeDark),
            onPressed: _busy ? null : () => _capture(front: front, source: ImageSource.camera),
          ),
          IconButton(
            tooltip: 'Gallery',
            icon: const Icon(Icons.photo_library_outlined, color: AppColors.appThemeDark),
            onPressed: _busy ? null : () => _capture(front: front, source: ImageSource.gallery),
          ),
        ],
      );
    }

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        backgroundColor: AppColors.white,
        title: const Text('Scan New Device', style: AuthText.header),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _serial,
                      enabled: !_busy,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Serial Number'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Scan',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _busy ? null : _scan,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              photoRow('New Device Front', front: true),
              photoRow('New Device Back', front: false),
              if (_busy) ...[const SizedBox(height: 12), const LinearProgressIndicator(color: AppColors.appThemeDark)],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          SizedBox(
            width: 110,
            child: PrimaryButton(label: 'Submit', enabled: _ready, onPressed: _submit),
          ),
        ],
      ),
    );
  }
}
