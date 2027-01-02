import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/anchored_dropdown.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/session.dart';
import '../home/home_data.dart';
import '../transactions/txn_filters.dart';
import 'report_download.dart';

class RequestReportScreen extends ConsumerStatefulWidget {
  const RequestReportScreen({super.key, this.settlementUrl});

  final String? settlementUrl;

  @override
  ConsumerState<RequestReportScreen> createState() => _RequestReportScreenState();
}

class _RequestReportScreenState extends ConsumerState<RequestReportScreen> {
  static const _pos = 'POS Terminal', _qr = 'Static QR';
  static final _fmt = DateFormat('dd MMM yyyy');

  String? _device;
  String? _id;
  DateTime? _from;
  DateTime? _to;
  String _format = 'PDF';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final url = widget.settlementUrl ?? '';
    if (url.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => downloadReport(
          context,
          ref,
          url,
          pdf: url.contains('.pdf'),
          prompt: url.contains('.pdf')
              ? 'Do you want to open the PDF file now?'
              : 'Do you want to open the Settlement file now?',
        ),
      );
    }
  }

  Future<void> _pickDate({required bool from}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Select Date',
      firstDate: from ? DateTime(now.year - 2, now.month, now.day) : (_from ?? DateTime(now.year - 2)),
      lastDate: now,
      initialDate: from ? (_from ?? now) : (_to ?? now),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        _to = null; // Android clears "To" when "From" changes
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _generate() async {
    if (ref.readSession().hasNothingAssigned) return AppToast.error(MerchantIds.nothingAssigned);
    if (_from == null || _to == null) {
      return AppToast.error('Please ensure that the From Date and To Date fields are filled in correctly.');
    }
    setState(() => _busy = true);
    final r = await ref
        .read(vyapaarApiProvider)
        .requestSettlementReport(
          query: {
            if (_device == _pos && (_id ?? '').isNotEmpty) 'tid': _id!,
            if (_device == _qr && (_id ?? '').isNotEmpty) 'vpa': _id!,
          },
          from: startOfDaySec(_from!),
          to: endOfDaySec(_to!),
          fileType: _format.toLowerCase(), // "pdf" or "excel", as Android sends
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _from = null;
      _to = null;
    });
    switch (r) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watchSession();
    final ids = MerchantIds.ofSession(session);
    final devices = [if (ids.tids.isNotEmpty) _pos, if (ids.vpas.isNotEmpty) _qr];
    // Android preselects the first device type and its first ID.
    final device = devices.contains(_device) ? _device : devices.firstOrNull;
    final options = device == _qr ? ids.vpas : ids.tids;
    final id = (_id != null && options.contains(_id)) ? _id : options.firstOrNull;
    final ready = _from != null && _to != null && !_busy;

    Widget dateField(String hint, DateTime? d, VoidCallback onTap) => Expanded(
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.sonicSilver),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  d == null ? hint : _fmt.format(d),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: d == null ? FontWeight.w600 : FontWeight.w700,
                    color: d == null ? AppColors.sonicSilver : AppColors.onyx,
                  ),
                ),
              ),
              const Icon(Icons.calendar_today_outlined, size: 20, color: AppColors.onyx),
            ],
          ),
        ),
      ),
    );

    return SubPage(
      title: 'My Report',
      background: AppColors.white,
      child: LoadingOverlay(
        loading: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            OutlinedDropdownField<String>(
              label: 'Device Type',
              value: device,
              items: devices,
              onChanged: (d) => setState(() {
                _device = d;
                _id = null;
              }),
            ),
            const SizedBox(height: 22),
            OutlinedDropdownField<String>(
              key: ValueKey(device),
              label: device == _qr ? 'Static QR' : 'Terminal ID',
              value: id,
              items: options,
              onChanged: (v) => setState(() => _id = v),
            ),
            if (session.isManager)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Only Terminal IDs assigned to you are listed',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
                ),
              ),
            const SizedBox(height: 22),
            OutlinedDropdownField<String>(
              label: 'Report Type',
              value: 'Settlement Report',
              items: const ['Settlement Report'],
              onChanged: (_) {},
            ),
            const SizedBox(height: 26),
            const Text(
              'Settlement Date',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.onyx),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                dateField('From Date', _from, () => _pickDate(from: true)),
                const SizedBox(width: 24),
                dateField('To Date', _to, () => _pickDate(from: false)),
              ],
            ),
            const SizedBox(height: 22),
            OutlinedDropdownField<String>(
              label: 'Download as',
              value: _format,
              items: const ['PDF', 'Excel'],
              onChanged: (v) => setState(() => _format = v),
            ),
            const SizedBox(height: 24),
            Center(
              child: FilledButton(
                onPressed: ready
                    ? () {
                        // Selections that were only defaulted go to the request too.
                        _device = device;
                        _id = id;
                        _generate();
                      }
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.appThemeDark,
                  foregroundColor: AppColors.white,
                  disabledBackgroundColor: AppColors.appTheme,
                  disabledForegroundColor: AppColors.white,
                  minimumSize: const Size(180, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 15, fontWeight: FontWeight.w600),
                ),
                child: const Text('GENERATE REPORT'),
              ),
            ),
            const SizedBox(height: 56),
            const _Notes(),
          ],
        ),
      ),
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes();

  static const _notes = [
    'Transctions made on Friday, Saturday, Sunday settlement report will be available from Monday 11:00 AM',
    'Settlement report for current day transaction (Monday to Thursday) will be available from tomorrow 11.00 AM',
    'The downloaded reports will be available in menu Home -> My Report -> Settlement Tab.',
  ];

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 12),
    padding: const EdgeInsets.fromLTRB(22, 16, 14, 16),
    decoration: BoxDecoration(color: AppColors.brightGray, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, n) in _notes.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 22, child: Text('${i + 1}.', style: _style)),
                Expanded(child: Text(n, style: _style)),
              ],
            ),
          ),
      ],
    ),
  );

  static const _style = TextStyle(fontSize: 12, height: 1.6, fontWeight: FontWeight.w500, color: AppColors.sonicSilver);
}
