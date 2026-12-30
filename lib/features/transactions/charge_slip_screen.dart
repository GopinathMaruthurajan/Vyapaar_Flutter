import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';
import '../../core/utils/bank_logos.dart';
import '../../core/utils/formatters.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/transactions.dart';
import 'detail_args.dart';

(String, bool, bool) chargeSlipType(String txnType) => switch (txnType) {
  '02' || 'Void' => ('Void', false, true),
  '37' || '38' || '48' || '39' || 'UPI QR Payment' => ('UPI QR Payment', true, false),
  _ => ('SALE', false, false),
};

class ChargeSlipScreen extends ConsumerStatefulWidget {
  const ChargeSlipScreen({super.key, required this.args});

  final PosDetailArgs args;

  @override
  ConsumerState<ChargeSlipScreen> createState() => _ChargeSlipScreenState();
}

class _ChargeSlipScreenState extends ConsumerState<ChargeSlipScreen> {
  final _slipKey = GlobalKey();
  late final (String, bool, bool) _type = chargeSlipType(widget.args.txnType);
  ChargeSlip? _slip;
  String? _error;
  bool _customerCopy = false;

  bool get _isUpi => _type.$2;
  bool get _isVoid => _type.$3;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final r = await ref
        .read(vyapaarApiProvider)
        .chargeSlip(rrn: widget.args.rrn, txnType: _type.$1, tid: widget.args.tid);
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data) when data.isNotEmpty:
        setState(() => _slip = data.first); // Android uses only the first record
      case ApiSuccess():
        AppToast.error('No record found!');
        context.pop();
      case ApiFailure(:final message):
        setState(() => _error = message); // Android spins forever here; we offer retry
    }
  }

  Future<void> _share() async {
    final boundary = _slipKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final invoice = _slip?.invoiceNumber ?? 'slip';
    final file = await File('${dir.path}/chargeslip_$invoice.png').writeAsBytes(bytes.buffer.asUint8List());
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        title: 'Share Image',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slip = _slip;
    final statusColor = _isVoid ? AppColors.vividTangelo : AppColors.laSalleGreen;

    return SubPage(
      title: 'Transactions',
      background: _isVoid ? AppColors.lightRed : AppColors.chineseWhite,
      child: slip == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: AppColors.appThemeDark)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        TextButton(onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                Row(
                  children: [
                    Icon(_isVoid ? Icons.info : Icons.check_circle, color: statusColor, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _isVoid ? 'Payment Voided' : 'Payment Successful',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: statusColor),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Share',
                      onPressed: _share,
                      icon: const Icon(Icons.share_outlined, color: AppColors.onyx, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                RepaintBoundary(
                  key: _slipKey,
                  child: _Slip(slip: slip, isUpi: _isUpi, isVoid: _isVoid, customerCopy: _customerCopy),
                ),
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _customerCopy = !_customerCopy),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.appThemeDark,
                      side: const BorderSide(color: AppColors.appThemeDark),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    child: Text(_customerCopy ? 'VIEW MERCHANT COPY' : 'VIEW CUSTOMER COPY'),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Slip extends StatelessWidget {
  const _Slip({required this.slip, required this.isUpi, required this.isVoid, required this.customerCopy});

  final ChargeSlip slip;
  final bool isUpi;
  final bool isVoid;
  final bool customerCopy;

  static const _text = TextStyle(fontSize: 11, color: AppColors.onyx, fontWeight: FontWeight.w500, height: 1.45);
  static const _bold = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.onyx, height: 1.45);

  @override
  Widget build(BuildContext context) {
    final bankLogo = bankLogoAsset(slip.bankLogoId);
    Widget line(String s, {TextStyle style = _text, TextAlign align = TextAlign.start}) =>
        Text(s, style: style, textAlign: align);
    Widget pair(String left, String right) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: line(left)),
        line(right, align: TextAlign.end),
      ],
    );
    const dotted = Padding(padding: EdgeInsets.symmetric(vertical: 8), child: _DottedLine());
    final footer = slip.receiptFooter1?.trim() ?? '';

    return CustomPaint(
      painter: _ZigZagPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 40,
              child: Image.asset(
                bankLogo ?? 'assets/images/ic_logo.png',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Image.asset('assets/images/ic_logo.png'),
              ),
            ),
            const SizedBox(height: 10),
            line(slip.merchantName, style: _bold.copyWith(fontSize: 13), align: TextAlign.center),
            line(slip.location, style: _text.copyWith(fontSize: 13), align: TextAlign.center),
            const SizedBox(height: 12),
            pair('DATE:${slipDate(slip.txnDate)}', 'TIME:${time24To12(slip.txnTime, withSeconds: true)}'),
            pair('MID: ${slip.mid}', 'TID:${slip.tid}'),
            pair('BATCH NO:${slip.batchNumber}', 'INVOICE NO:${slip.invoiceNumber}'),
            const SizedBox(height: 6),
            line(slip.txnType, style: _bold.copyWith(fontSize: 17), align: TextAlign.center),
            if (!isUpi) ...[
              line('Card No: ${groupCardNumber(slip.cardMasked)} ${slip.mode}', align: TextAlign.center),
              const SizedBox(height: 4),
              line('CARD Type: ${slip.cardType}'),
              line('APP Name: ${slip.applicationName}'),
              line('AID: ${slip.applicationId}'),
              line('TC: ${slip.txnCertificate}'),
              pair('TVR: ${slip.tvr}', 'TSI: ${slip.tsi}'),
            ],
            line('RRN: ${slip.rrn}'),
            if (!isUpi) line('AUTH.CODE: ${slip.authCode}'),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Amount:', style: _bold)),
                Text('Rs ${_withCommas(minorUnitsToAmount(slip.txnAmountSale))}', style: _bold),
              ],
            ),
            dotted,
            if (isVoid) ...[
              line(List.filled(18, '_').join(' '), align: TextAlign.center),
              line('PLEASE SIGN', align: TextAlign.center),
            ] else ...[
              line('**PIN VERIFIED OK**', align: TextAlign.center),
              line('No Signature Required', align: TextAlign.center),
            ],
            dotted,
            if (footer.isNotEmpty) ...[
              const SizedBox(height: 4),
              line(footer, style: _bold.copyWith(fontSize: 11)),
              const SizedBox(height: 10),
            ],
            if (slip.cardHolderName.trim().isNotEmpty) line(slip.cardHolderName),
            line(
              'I CONFIRM THE RECEIPT OF GOODS/CASH/SERVICES HERE WILL OBSERVE MY AGREEMENT WITH CARD ISSUER',
              style: _text.copyWith(fontSize: 10),
            ),
            const SizedBox(height: 24),
            line(customerCopy ? '*** CUSTOMER COPY ***' : '*** MERCHANT COPY ***', align: TextAlign.center),
            line('Version - ${slip.raw['application_VERSION'] ?? ''} Powered by Bijlipay', align: TextAlign.center),
          ],
        ),
      ),
    );
  }

  static String _withCommas(String amount) {
    final dot = amount.indexOf('.');
    final whole = dot < 0 ? amount : amount.substring(0, dot);
    final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return dot < 0 ? grouped : '$grouped${amount.substring(dot)}';
  }
}

class _DottedLine extends StatelessWidget {
  const _DottedLine();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => Row(
      children: List.generate(
        (c.maxWidth / 4).floor(),
        (_) => Container(width: 2, height: 1, margin: const EdgeInsets.only(right: 2), color: AppColors.onyx),
      ),
    ),
  );
}

class _ZigZagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tooth = 8.0;
    final path = Path()..moveTo(0, tooth);
    for (var x = 0.0; x < size.width; x += tooth * 2) {
      path
        ..lineTo(x + tooth, 0)
        ..lineTo((x + tooth * 2).clamp(0, size.width), tooth);
    }
    path.lineTo(size.width, size.height - tooth);
    for (var x = size.width; x > 0; x -= tooth * 2) {
      path
        ..lineTo(x - tooth, size.height)
        ..lineTo((x - tooth * 2).clamp(0, size.width), size.height - tooth);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = AppColors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
