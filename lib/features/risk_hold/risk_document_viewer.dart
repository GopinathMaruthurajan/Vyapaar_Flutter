import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/risk/risk_api.dart';

bool _isImage(String name) {
  final n = name.toLowerCase().split('?').first;
  return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png') || n.endsWith('.webp');
}

Future<void> _openExternal(String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok) AppToast.error('Unable to display preview directly.');
}

Future<void> showRemoteRiskFile(BuildContext context, {required String name, required String url}) async {
  if (!_isImage(name) && !_isImage(url)) return _openExternal(url);
  await showDialog<void>(
    context: context,
    builder: (ctx) => _ViewerDialog(
      title: name,
      image: Image.network(
        url,
        fit: BoxFit.contain,
        loadingBuilder: (_, child, p) =>
            p == null ? child : const Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
        errorBuilder: (_, _, _) => const _PreviewError(),
      ),
      onExternal: () => _openExternal(url),
    ),
  );
}

Future<void> showLocalRiskFile(BuildContext context, RiskUploadFile f) async {
  if (!f.mimeType.startsWith('image/')) {
    AppToast.error('Preview is available for images only');
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => _ViewerDialog(
      title: f.name,
      image: Image.memory(f.bytes, fit: BoxFit.contain, errorBuilder: (_, _, _) => const _PreviewError()),
    ),
  );
}

class _ViewerDialog extends StatelessWidget {
  const _ViewerDialog({required this.title, required this.image, this.onExternal});

  final String title;
  final Widget image;
  final VoidCallback? onExternal;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.white,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx),
                ),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.65, minHeight: 160),
            child: InteractiveViewer(child: image),
          ),
        ),
        if (onExternal != null)
          TextButton(
            onPressed: onExternal,
            child: const Text(
              'Open in External App',
              style: TextStyle(color: AppColors.appThemeDark, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
}

class _PreviewError extends StatelessWidget {
  const _PreviewError();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Text('Unable to display preview directly.', style: TextStyle(color: AppColors.sonicSilver)),
    ),
  );
}
