import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/amount_text.dart';
import '../../data/models/transactions.dart';
import 'txn_filters.dart';

String dateHeaderLabel(DateTime localDate, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final d = DateTime(localDate.year, localDate.month, localDate.day);
  final today = DateTime(n.year, n.month, n.day);
  if (d == today) return 'Today';
  if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
  return DateFormat('dd-MM-yyyy').format(d);
}

String cardBrandAsset(String bin) {
  final digits = bin.trim();
  final b = digits.isEmpty ? null : int.tryParse(digits.padRight(6, '0').substring(0, 6));
  if (b == null) return 'assets/images/ic_card_default.png';
  bool within(int lo, int hi) => b >= lo && b <= hi;
  if (within(400000, 499999)) return 'assets/images/ic_visa.png';
  if (within(222100, 272099) || within(510000, 559999) || within(675920, 675923)) {
    return 'assets/images/ic_mastercard.png';
  }
  if (within(300000, 305999) ||
      within(360000, 369999) ||
      within(380000, 399999) ||
      within(601100, 601199) ||
      within(644000, 659999) ||
      within(608001, 608500)) {
    return 'assets/images/ic_rupay.png';
  }
  return 'assets/images/ic_card_default.png';
}

Color statusColor(TxnStatus s) => switch (s) {
  TxnStatus.success => AppColors.laSalleGreen,
  TxnStatus.failed => AppColors.bostonUniversityRed,
  TxnStatus.voided || TxnStatus.reversal => AppColors.vividTangelo,
};

class DateHeader extends StatelessWidget {
  const DateHeader(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(color: AppColors.appTheme, borderRadius: BorderRadius.circular(4)),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.onyx),
        ),
      ),
    ),
  );
}

class LogoBox extends StatelessWidget {
  const LogoBox({super.key, required this.child, this.size = 32});

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.white,
      border: Border.all(color: AppColors.gainsboro),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Center(child: child),
  );
}

class OutlinedSelector extends StatelessWidget {
  const OutlinedSelector({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.dense = false,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;

  final bool dense;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: const TextStyle(color: AppColors.appThemeDark, fontWeight: FontWeight.w600),
          filled: true,
          fillColor: AppColors.white,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 8 : 12),
          suffixIcon: const Icon(Icons.arrow_drop_down, color: AppColors.onyx),
          suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 24),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: dense ? AppColors.appThemeDark : AppColors.gainsboro),
          ),
        ),
        child: Text(
          value ?? '—',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: dense ? 11 : 13, fontWeight: FontWeight.w700, color: AppColors.onyx),
        ),
      ),
    );
  }
}

class TxnTile extends StatelessWidget {
  const TxnTile({
    super.key,
    required this.leading,
    required this.title,
    required this.time,
    required this.amount,
    required this.status,
    this.onTap,
  });

  final Widget leading;
  final String title;
  final String time;
  final double amount;
  final TxnStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            LogoBox(child: leading),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.onyx),
                  ),
                  const SizedBox(height: 2),
                  Text(time, style: const TextStyle(fontSize: 12, color: AppColors.onyx)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AmountText(amount, size: 15, color: AppColors.onyx),
                const SizedBox(height: 2),
                Text(
                  status.label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor(status)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TxnSearchField extends StatefulWidget {
  const TxnSearchField({super.key, required this.onSearch, this.hint = 'Search'});

  final ValueChanged<String> onSearch;
  final String hint;

  @override
  State<TxnSearchField> createState() => _TxnSearchFieldState();
}

class _TxnSearchFieldState extends State<TxnSearchField> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    onChanged: (v) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), () => widget.onSearch(v.trim()));
    },
    style: const TextStyle(fontSize: 13),
    decoration: InputDecoration(
      hintText: widget.hint,
      hintStyle: const TextStyle(fontSize: 13, color: AppColors.sonicSilver),
      prefixIcon: const Icon(Icons.search, color: AppColors.onyx, size: 20),
      isDense: true,
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.gainsboro),
      ),
    ),
  );
}

class FilterButton extends StatelessWidget {
  const FilterButton({super.key, required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // Android: when filters are active the button turns tinted with a purple border and "n ⚙".
    final active = count > 0;
    return Tooltip(
      message: 'Filter',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 44),
          height: 44,
          padding: EdgeInsets.symmetric(horizontal: active ? 14 : 0),
          decoration: BoxDecoration(
            color: active ? AppColors.appTheme : AppColors.white,
            border: Border.all(color: active ? AppColors.appThemeDark : AppColors.gainsboro, width: active ? 1.5 : 1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (active) ...[
                Text(
                  '$count',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.appThemeDark),
                ),
                const SizedBox(width: 10),
              ],
              const Icon(Icons.tune, color: AppColors.appThemeDark, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class IdSelector extends StatelessWidget {
  const IdSelector({
    super.key,
    required this.label,
    required this.all,
    required this.selected,
    required this.onChanged,
    this.display,
  });

  final String label;
  final List<String> all;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final String Function(String)? display;

  @override
  Widget build(BuildContext context) {
    final show = display ?? (s) => s;
    final first = all.where(selected.contains).firstOrNull;
    // Android screenshot: "[40578667 ⊗] +1 more ▾" — the ⊗ drops that ID (never the last one).
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        // Android: a checkbox list anchored under the field, full width; ticks apply on close.
        final box = context.findRenderObject()! as RenderBox;
        final result = await Navigator.of(context, rootNavigator: true).push(
          _MultiSelectRoute(
            anchor: box.localToGlobal(Offset.zero) & box.size,
            all: all,
            initial: selected,
            display: show,
            barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
          ),
        );
        if (result != null && result.isNotEmpty && !_sameSet(result, selected)) onChanged(result);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: const TextStyle(color: AppColors.onyx, fontWeight: FontWeight.w600, fontSize: 16),
          filled: true,
          fillColor: AppColors.white,
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          suffixIcon: const Icon(Icons.arrow_drop_down, color: AppColors.onyx, size: 30),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.sonicSilver),
          ),
        ),
        child: first == null
            ? Text('Select $label', style: const TextStyle(fontSize: 14, color: AppColors.sonicSilver))
            : Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                      decoration: BoxDecoration(color: AppColors.appTheme, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              show(first),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.onyx),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: selected.length > 1 ? () => onChanged({...selected}..remove(first)) : null,
                            child: Icon(
                              Icons.cancel,
                              size: 22,
                              color: selected.length > 1 ? AppColors.appThemeDark : AppColors.africanViolet,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (selected.length > 1) ...[
                    const SizedBox(width: 10),
                    Text(
                      '+${selected.length - 1} more',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.appThemeDark),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

class _MultiSelectRoute extends PopupRoute<Set<String>> {
  _MultiSelectRoute({
    required this.anchor,
    required this.all,
    required this.initial,
    required this.display,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<String> all;
  final Set<String> initial;
  final String Function(String) display;
  final _sel = <String>{};

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  void install() {
    _sel.addAll(initial);
    super.install();
  }

  @override
  bool didPop(Set<String>? result) => super.didPop(result ?? {..._sel});

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final media = MediaQuery.of(context);
    final top = anchor.bottom + 2;
    return FadeTransition(
      opacity: animation,
      child: Stack(
        children: [
          Positioned(
            left: anchor.left,
            top: top,
            width: anchor.width,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: media.size.height - media.padding.bottom - top - 8),
              child: Material(
                color: AppColors.white,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.gainsboro, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    void toggle(String id) {
                      if (_sel.contains(id)) {
                        if (_sel.length == 1) return; // at least one stays selected
                        setState(() => _sel.remove(id));
                      } else {
                        setState(() => _sel.add(id));
                      }
                    }

                    return ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final id in all)
                          InkWell(
                            onTap: () => toggle(id),
                            child: SizedBox(
                              height: 36,
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: _sel.contains(id),
                                    activeColor: AppColors.appThemeDark,
                                    side: const BorderSide(color: AppColors.africanViolet, width: 2),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    onChanged: (_) => toggle(id),
                                  ),
                                  Expanded(
                                    child: Text(
                                      display(id),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.onyx,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
class TotalBanner extends StatelessWidget {
  const TotalBanner({super.key, required this.amount, required this.description});

  final double? amount;
  final String description;

  static final _inr = NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: 2);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
    decoration: BoxDecoration(color: AppColors.appTheme, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          description,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onyx),
        ),
        const SizedBox(height: 12),
        Text(
          amount == null ? '—' : '₹${_inr.format(amount)}',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.appThemeDark),
        ),
      ],
    ),
  );
}

@visibleForTesting
DateTime Function() totalClock = DateTime.now;

String totalDescription(DateFilter date, List<String> tids) {
  final ids = tids.isEmpty ? 'N/A' : tids.join(', ');
  if (date.hasDates) {
    final f = DateFormat('MMM dd, yyyy');
    return 'Total transactions from ${f.format(date.from!)} to ${f.format(date.to!)} for Selected TID: $ids';
  }
  return tids.length == 1
      ? 'Transactions completed today for selected TID: $ids'
      : 'Transactions completed today for selected TIDs: $ids';
}

const qrTotalDescription = 'Transaction done on selected TID';

class NoRecords extends StatelessWidget {
  const NoRecords({super.key, this.topPadding = 64});

  final double topPadding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: topPadding),
    child: Column(
      children: [
        Image.asset('assets/images/ic_empty.png', height: 52),
        const SizedBox(height: 10),
        const Text(
          'No Record Found',
          style: TextStyle(fontSize: 15, color: AppColors.onyx, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

Future<void> saveAndOfferXlsx(BuildContext context, Uint8List bytes, String prefix) => saveAndOfferFile(
  context,
  bytes,
  fileName: '${prefix}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.xlsx',
  prompt: 'Do you want to open the transaction file now?',
);

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Future<void> saveAndOfferFile(
  BuildContext context,
  Uint8List bytes, {
  required String fileName,
  required String prompt,
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = await File('${dir.path}/$fileName').writeAsBytes(bytes);
  final mime = fileName.toLowerCase().endsWith('.pdf') ? 'application/pdf' : xlsxMime;
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(prompt),
      duration: const Duration(seconds: 6),
      backgroundColor: AppColors.onyx,
      action: SnackBarAction(
        label: 'OK',
        textColor: Colors.yellow,
        onPressed: () => SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mime)])),
      ),
    ),
  );
}

Future<bool> confirmTodayDownload(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: const Text(
        'Are you sure you want to download Today\'s Transactions or select a date range from the filter before downloading?',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
      ],
    ),
  );
  return ok ?? false;
}
