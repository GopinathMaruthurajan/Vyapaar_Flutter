import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_models.dart';
import 'risk_document_viewer.dart';
import 'risk_widgets.dart';

Future<bool> showRiskUploadDialog(
  BuildContext context, {
  required String caseId,
  required String documentCode,
  required String documentName,
  bool hideRemarks = false,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UploadDialog(
        caseId: caseId,
        documentCode: documentCode,
        documentName: documentName,
        hideRemarks: hideRemarks,
      ),
    ) ??
    false;

Future<bool> showRiskRefundDialog(BuildContext context, {required String caseId, required bool isChargeback}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UploadDialog(
        caseId: caseId,
        documentCode: docChrSupporting,
        documentName: 'Refund to the Card holder',
        refund: true,
        isChargeback: isChargeback,
      ),
    ) ??
    false;

class _UploadDialog extends ConsumerStatefulWidget {
  const _UploadDialog({
    required this.caseId,
    required this.documentCode,
    required this.documentName,
    this.refund = false,
    this.isChargeback = false,
    this.hideRemarks = false,
  });

  final String caseId;
  final String documentCode;
  final String documentName;
  final bool refund;
  final bool isChargeback;

  final bool hideRemarks;

  @override
  ConsumerState<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends ConsumerState<_UploadDialog> {
  final _files = <RiskUploadFile>[];
  final _remarks = TextEditingController();
  List<RiskCodeLabel> _reasons = const [];
  String? _reason;

  int? _progress;

  RiskApi get _api => ref.read(riskApiProvider);
  bool get _busy => _progress != null;

  @override
  void initState() {
    super.initState();
    _api.loadMasterData().then((m) {
      if (!mounted || !widget.refund) return;
      setState(() => _reasons = m?.refundReasons ?? const []);
      if (_reasons.isEmpty) AppToast.error('Could not load refund reasons. Please try again.');
    });
  }

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  static String _mimeOf(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.pdf')) return 'application/pdf';
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    if (n.endsWith('.heic') || n.endsWith('.heif')) return 'image/heic';
    return 'application/octet-stream';
  }

  Future<void> _addXFiles(List<XFile> picked) async {
    for (final x in picked) {
      final bytes = await x.readAsBytes();
      _files.add(RiskUploadFile(name: x.name, bytes: bytes, mimeType: _mimeOf(x.name), path: x.path));
    }
    if (mounted) setState(() {});
  }

  Future<void> _chooseSource() async {
    final source = await showDialog<int>(
      context: context,
      builder: (ctx) {
        Widget row(IconData icon, String text, int value, {Color color = AppColors.appThemeDark}) => InkWell(
          onTap: () => Navigator.pop(ctx, value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 14),
                Text(
                  text,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx),
                ),
              ],
            ),
          ),
        );
        return Dialog(
          backgroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upload from',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
                ),
                const SizedBox(height: 8),
                row(Icons.photo_camera_outlined, 'Take photo', 0),
                row(Icons.photo_library_outlined, 'Choose from gallery', 1),
                row(Icons.picture_as_pdf_outlined, 'Choose PDF / file', 2, color: AppColors.bostonUniversityRed),
              ],
            ),
          ),
        );
      },
    );
    if (source == null || !mounted) return;
    final picker = ImagePicker();
    try {
      switch (source) {
        case 0:
          final shot = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
          if (shot != null) await _addXFiles([shot]);
        case 1:
          await _addXFiles(await picker.pickMultiImage(imageQuality: 85));
        case 2:
          final picked = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
          );
          for (final f in picked) {
            _files.add(RiskUploadFile(name: f.name, bytes: await f.readAsBytes(), mimeType: _mimeOf(f.name)));
          }
          if (mounted) setState(() {});
      }
    } catch (e) {
      // Camera permission denied etc.
      AppToast.error(source == 0 ? 'Allow camera access to take a photo of the document' : 'Unable to pick the file');
    }
  }

  bool get _canSubmit => _files.isNotEmpty && (!widget.refund || _reason != null) && !_busy;

  Future<void> _submit() async {
    setState(() => _progress = 0);
    final remarks = widget.hideRemarks ? '' : _remarks.text.trim();
    final upload = await _api.uploadAttachments(
      widget.caseId,
      documentCode: widget.refund ? docChrSupporting : widget.documentCode,
      files: _files,
      remarks: remarks,
      flowContext: widget.refund ? contextCardHolderRefund : contextRequestSettlement,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    String? error = upload is RiskError<RiskUploadResponse> ? upload.message : null;
    final uploaded = upload is RiskSuccess<RiskUploadResponse> ? upload.data : null;
    String? refundMessage;

    if (error == null && widget.refund) {
      final ids = [for (final a in uploaded?.attachments ?? const <RiskAttachment>[]) ?a.attachmentId];
      final refund = await _api.cardHolderRefund(
        widget.caseId,
        reasonCode: _reason!,
        attachmentIds: ids,
        remarks: remarks,
      );
      switch (refund) {
        case RiskError(:final message):
          error = message;
        case RiskSuccess(:final data):
          refundMessage = data['message'] as String?;
        case RiskEmpty(:final message):
          refundMessage = message;
      }
    }
    if (!mounted) return;
    if (error != null) {
      setState(() => _progress = null);
      AppToast.error(error);
      return;
    }
    if (widget.refund) {
      // The server's response message.
      AppToast.success((refundMessage ?? '').isNotEmpty ? refundMessage! : 'Documents submitted for review');
    } else if (uploaded?.documentStatus?.toUpperCase() == 'UPLOADED') {
      final n = uploaded!.attachments.isEmpty ? _files.length : uploaded.attachments.length;
      final name = widget.documentName.isEmpty ? 'Document' : widget.documentName;
      AppToast.success(n == 1 ? '$name uploaded successfully' : '$name: $n files uploaded successfully');
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide(color: AppColors.gainsboro),
    );
    final description = widget.refund
        ? (widget.isChargeback
              ? 'Chargeback amount will be refunded to the card holder.'
              : 'Risk held amount will be refunded to the card holder.')
        : 'Upload a clear copy of the document. Images and PDF files are supported.';

    return PopScope(
      canPop: !_busy,
      child: Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: AbsorbPointer(
            absorbing: _busy,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.documentName,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
                ),
                if (widget.refund) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _reason,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Reason',
                      labelStyle: TextStyle(color: AppColors.sonicSilver, fontWeight: FontWeight.w600),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      enabledBorder: outline,
                      focusedBorder: outline,
                      border: outline,
                    ),
                    items: [
                      for (final r in _reasons)
                        if (r.code != null)
                          DropdownMenuItem(
                            value: r.code,
                            child: Text(
                              r.label ?? r.code!,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                    ],
                    onChanged: (v) => setState(() => _reason = v),
                  ),
                ],
                const SizedBox(height: 16),
                _DashedBox(
                  child: _files.isEmpty
                      ? InkWell(
                          onTap: _chooseSource,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                Icon(Icons.cloud_upload_outlined, size: 32, color: AppColors.appThemeDark),
                                SizedBox(height: 6),
                                Text(
                                  'Upload File',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.appThemeDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < _files.length; i++)
                              RiskFileChip(
                                name: _files[i].name,
                                onTap: () => showLocalRiskFile(context, _files[i]),
                                onRemove: () => setState(() => _files.removeAt(i)),
                              ),
                            const SizedBox(height: 8),
                            Center(
                              child: Opacity(
                                opacity: _busy ? 0.4 : 1,
                                child: OutlinedButton(
                                  onPressed: _chooseSource,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.appThemeDark,
                                    side: const BorderSide(color: AppColors.appThemeDark),
                                    textStyle: const TextStyle(
                                      fontFamily: 'Montserrat',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: const Text('+ ADD MORE'),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                if (!widget.hideRemarks) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _remarks,
                    maxLength: 250,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
                    decoration: const InputDecoration(
                      hintText: 'Remarks',
                      hintStyle: TextStyle(color: AppColors.sonicSilver),
                      counterText: '',
                      enabledBorder: outline,
                      focusedBorder: outline,
                      border: outline,
                    ),
                  ),
                ],
                if (_progress != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _progress! >= 100 ? 'Upload complete, finishing up…' : 'Uploading… $_progress%',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.appThemeDark),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _progress! / 100,
                      minHeight: 6,
                      color: AppColors.appThemeDark,
                      backgroundColor: AppColors.isabelline,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    RiskOutlinedButton(label: 'Cancel', onPressed: _busy ? null : () => Navigator.pop(context, false)),
                    const SizedBox(width: 12),
                    RiskFilledButton(label: 'Submit', onPressed: _canSubmit ? _submit : null),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBox extends StatelessWidget {
  const _DashedBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashPainter(),
    child: Container(
      constraints: const BoxConstraints(minHeight: 100),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: child,
    ),
  );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.africanViolet
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
