import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'terminal_picker.dart';
import 'user_widgets.dart';

/// Picks Terminal IDs and VPAs for a Manager. Null when closed without DONE.
Future<TerminalSelection?> showSelectTerminalsSheet(BuildContext context, TerminalPicker picker) =>
    showModalBottomSheet<TerminalSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _SelectTerminalsSheet(picker)),
    );

class _SelectTerminalsSheet extends StatefulWidget {
  const _SelectTerminalsSheet(this.picker);
  final TerminalPicker picker;

  @override
  State<_SelectTerminalsSheet> createState() => _SelectTerminalsSheetState();
}

class _SelectTerminalsSheetState extends State<_SelectTerminalsSheet> {
  static const _bold = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx);

  Widget _check(String label, bool checked, VoidCallback onTap, {TextStyle style = umInputText}) => CheckboxListTile(
    value: checked,
    onChanged: (_) => setState(onTap),
    title: Text(label, style: style),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsets.zero,
    activeColor: AppColors.appThemeDark,
    dense: true,
  );

  @override
  Widget build(BuildContext context) {
    final picker = widget.picker;
    final rows = picker.rows();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Select Terminal IDs / VPAs',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (q) => setState(() => picker.query = q),
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.search,
            style: umInputText,
            decoration: umInput(
              'Search Terminal ID or VPA',
              prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.sonicSilver),
            ),
          ),
          _check('Select all', picker.allSelected, () => picker.selectAll(!picker.allSelected), style: _bold),
          Expanded(
            child: rows.isEmpty
                ? const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text('No Terminal ID or VPA found', textAlign: TextAlign.center, style: umValue),
                  )
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) => switch (rows[i]) {
                      PickerHeader(:final isVpa, :final count) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(isVpa ? 'VPAs ($count)' : 'Terminal IDs ($count)', style: umHint),
                      ),
                      PickerItem(:final isVpa, :final value, :final checked) => _check(
                        value,
                        checked,
                        () => picker.toggle(value, isVpa: isVpa),
                      ),
                    },
                  ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text('${picker.count} selected', style: umValue)),
              SizedBox(width: 140, child: UmButton('DONE', onPressed: () => Navigator.pop(context, picker.selection))),
            ],
          ),
        ],
      ),
    );
  }
}
