import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../data/risk/risk_filter.dart';

Future<RiskCaseFilter?> showRiskFilterDialog(BuildContext context, {required RiskCaseFilter current}) =>
    showDialog<RiskCaseFilter>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: _RiskFilter(initial: current),
      ),
    );

class _RiskFilter extends StatefulWidget {
  const _RiskFilter({required this.initial});
  final RiskCaseFilter initial;

  @override
  State<_RiskFilter> createState() => _RiskFilterState();
}

class _RiskFilterState extends State<_RiskFilter> {
  late final Set<RiskQueue> _queues = {...widget.initial.queues};
  late RiskDateRange? _range = widget.initial.dateRange;
  late DateTime? _from = widget.initial.customFrom;
  late DateTime? _to = widget.initial.customTo;

  static final _fmt = DateFormat('dd MMM yyyy');

  RiskCaseFilter get _selected {
    final custom = _range == RiskDateRange.custom;
    return RiskCaseFilter(
      queues: {..._queues},
      dateRange: _range,
      customFrom: custom ? _from : null,
      customTo: custom ? _to : null,
    );
  }

  bool get _canApply {
    final complete = _range != RiskDateRange.custom || (_from != null && _to != null);
    return complete && _selected != widget.initial;
  }

  Future<void> _pick({required bool from}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      helpText: 'Select Date',
      firstDate: from ? DateTime(2020) : (_from ?? DateTime(2020)),
      lastDate: from ? (_to ?? today) : today,
      initialDate: (from ? _from : _to) ?? (from ? (_to ?? today) : today),
    );
    if (picked != null) setState(() => from ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    const purple = AppColors.appThemeDark;
    const label = TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onyx);
    const heading = TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.onyx);
    final custom = _range == RiskDateRange.custom;
    // The boxes always show the chosen range; presets fill them in (grey unless Choose Date).
    final now = DateTime.now();
    final (shownFrom, shownTo) = switch (_range) {
      RiskDateRange.today => (now, now),
      RiskDateRange.last7 => (now.subtract(const Duration(days: 6)), now),
      RiskDateRange.last30 => (now.subtract(const Duration(days: 29)), now),
      RiskDateRange.custom => (_from, _to),
      null => (null, null),
    };
    final anyChosen = _queues.isNotEmpty || _range != null || widget.initial != RiskCaseFilter.none;

    Widget check(RiskQueue q) => InkWell(
      onTap: () => setState(() => _queues.contains(q) ? _queues.remove(q) : _queues.add(q)),
      child: Row(
        children: [
          Checkbox(
            value: _queues.contains(q),
            activeColor: purple,
            side: const BorderSide(color: AppColors.africanViolet, width: 2),
            visualDensity: VisualDensity.compact,
            onChanged: (_) => setState(() => _queues.contains(q) ? _queues.remove(q) : _queues.add(q)),
          ),
          Text(q.label, style: label),
        ],
      ),
    );
    Widget radio(RiskDateRange r) => InkWell(
      onTap: () => setState(() => _range = r),
      child: Row(
        children: [
          Radio<RiskDateRange>(
            value: r,
            fillColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? purple : AppColors.africanViolet,
            ),
            visualDensity: VisualDensity.compact,
          ),
          Text(r.label, style: label),
        ],
      ),
    );
    Widget dateBox(String hint, DateTime? d, VoidCallback onTap) => Expanded(
      child: InkWell(
        onTap: custom ? onTap : null,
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
                  style: TextStyle(fontSize: 13, color: custom ? AppColors.onyx : AppColors.sonicSilver),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.sonicSilver),
            ],
          ),
        ),
      ),
    );
    const buttonText = TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: 15);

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
              // Faded when nothing is chosen; otherwise clears and applies at once, closing the dialog.
              Opacity(
                opacity: anyChosen ? 1 : 0.4,
                child: GestureDetector(
                  onTap: anyChosen
                      ? () => Navigator.pop(context, widget.initial == RiskCaseFilter.none ? null : RiskCaseFilter.none)
                      : null,
                  child: const Text(
                    'Clear All',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: purple),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text('Status', style: heading),
          for (final q in RiskQueue.values) check(q),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: AppColors.gainsboro),
          ),
          const Text('Date Range', style: heading),
          RadioGroup<RiskDateRange>(
            groupValue: _range,
            onChanged: (r) => setState(() => _range = r),
            child: Column(children: [for (final r in RiskDateRange.values) radio(r)]),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              dateBox('From Date', shownFrom, () => _pick(from: true)),
              const SizedBox(width: 12),
              dateBox('To Date', shownTo, () => _pick(from: false)),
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
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  textStyle: buttonText,
                ),
                child: const Text('CANCEL'),
              ),
              const SizedBox(width: 12),
              Opacity(
                opacity: _canApply ? 1 : 0.4,
                child: FilledButton(
                  onPressed: _canApply ? () => Navigator.pop(context, _selected) : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: purple,
                    disabledBackgroundColor: purple,
                    disabledForegroundColor: AppColors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    textStyle: buttonText,
                  ),
                  child: const Text('APPLY'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
