import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import 'txn_filters.dart';

Future<PosFilter?> showTxnFilterSheet(BuildContext context, {required PosFilter current, required bool posOptions}) =>
    showDialog<PosFilter>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: _FilterSheet(initial: current, posOptions: posOptions),
      ),
    );

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.posOptions});

  final PosFilter initial;
  final bool posOptions;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late bool _success = widget.initial.success;
  late bool _failed = widget.initial.failed;
  late bool _card = widget.initial.card;
  late bool _void = widget.initial.voided;
  late bool _upi = widget.initial.upi;
  late DatePreset? _preset = widget.initial.date.preset;
  late DateTime? _from = widget.initial.date.from;
  late DateTime? _to = widget.initial.date.to;

  static final _fmt = DateFormat('dd MMM yyyy');

  DateTime get _earliest {
    final now = DateTime.now();
    return now.year == 2025 ? DateTime(2025) : now.subtract(const Duration(days: 100));
  }

  Future<void> _pick({required bool from}) async {
    final now = DateTime.now();
    final first = from ? _earliest : (_from ?? _earliest);
    final picked = await showDatePicker(
      context: context,
      helpText: 'Select Date',
      firstDate: first,
      lastDate: now,
      initialDate: (from ? _from : _to) ?? now,
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        _to = null; // Android resets "To" when "From" changes
      } else {
        _to = picked;
      }
    });
  }

  void _apply() {
    if (_preset == DatePreset.custom && (_from == null || _to == null)) {
      return AppToast.error('Please ensure that the From Date and To Date fields are filled in correctly.');
    }
    final date = _preset == null ? const DateFilter() : DateFilter.fromPreset(_preset!, from: _from, to: _to);
    Navigator.pop(
      context,
      PosFilter(success: _success, failed: _failed, card: _card, voided: _void, upi: _upi, date: date),
    );
  }

  void _choose(DatePreset? p) {
    if (p == null) return;
    setState(() {
      if (p == DatePreset.custom && _preset != DatePreset.custom) _from = _to = null;
      _preset = p;
    });
  }

  DateFilter get _shown => switch (_preset) {
    null => const DateFilter(),
    DatePreset.custom => DateFilter(from: _from, to: _to),
    final p => DateFilter.fromPreset(p),
  };

  bool get _canApply {
    final anyPos = widget.posOptions && (_success || _failed || _card || _void || _upi);
    if (_preset == DatePreset.custom) return _from != null && _to != null;
    return anyPos || _preset != null;
  }

  @override
  Widget build(BuildContext context) {
    const purple = AppColors.appThemeDark;
    const label = TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onyx);
    const heading = TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.onyx);
    const outline = BorderSide(color: AppColors.africanViolet, width: 2);

    Widget check(String text, bool value, ValueChanged<bool> set) => InkWell(
      onTap: () => setState(() => set(!value)),
      child: Padding(
        padding: const EdgeInsets.only(right: 18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: value,
              activeColor: purple,
              side: outline,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: (v) => setState(() => set(v ?? false)),
            ),
            Text(text, style: label),
          ],
        ),
      ),
    );
    Widget radio(String text, DatePreset p) => InkWell(
      onTap: () => _choose(p),
      child: Row(
        children: [
          Radio<DatePreset>(
            value: p,
            activeColor: purple,
            fillColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? purple : AppColors.africanViolet,
            ),
            visualDensity: VisualDensity.compact,
          ),
          Text(text, style: label),
        ],
      ),
    );
    Widget dateBox(String hint, DateTime? d, VoidCallback onTap) {
      final enabled = _preset == DatePreset.custom;
      return Expanded(
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.gainsboro, width: 2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    d == null ? hint : _fmt.format(d),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: enabled ? AppColors.onyx : AppColors.sonicSilver),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.sonicSilver),
              ],
            ),
          ),
        ),
      );
    }

    const divider = Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Divider(height: 1, color: AppColors.gainsboro),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filters',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.onyx),
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context, PosFilter.none),
                child: const Text(
                  'Clear All',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: purple),
                ),
              ),
            ],
          ),
          if (widget.posOptions) ...[
            const SizedBox(height: 14),
            const Text('Transaction Status', style: heading),
            const SizedBox(height: 4),
            Wrap(
              children: [check('Success', _success, (v) => _success = v), check('Failed', _failed, (v) => _failed = v)],
            ),
            divider,
            const Text('Transaction Type', style: heading),
            const SizedBox(height: 4),
            Wrap(
              children: [
                check('UPI', _upi, (v) => _upi = v),
                check('Card', _card, (v) => _card = v),
                check('Void', _void, (v) => _void = v),
              ],
            ),
            divider,
          ] else
            const SizedBox(height: 14),
          const Text('Date Range', style: heading),
          const SizedBox(height: 4),
          RadioGroup<DatePreset>(
            groupValue: _preset,
            onChanged: _choose,
            child: Column(
              children: [
                radio('This Month', DatePreset.thisMonth),
                radio('Last 30 Days', DatePreset.last30Days),
                radio('Choose Date', DatePreset.custom),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              dateBox('From Date', _shown.from, () => _pick(from: true)),
              const SizedBox(width: 12),
              dateBox('To Date', _shown.to, () => _pick(from: false)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: purple,
                  side: const BorderSide(color: purple, width: 2),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 15),
                ),
                child: const Text('CANCEL'),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _canApply ? _apply : null,
                style: FilledButton.styleFrom(
                  backgroundColor: purple,
                  disabledBackgroundColor: AppColors.appTheme,
                  disabledForegroundColor: AppColors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 15),
                ),
                child: const Text('APPLY'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
