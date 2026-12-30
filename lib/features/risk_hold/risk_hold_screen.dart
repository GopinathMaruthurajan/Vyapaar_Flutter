import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_filter.dart';
import '../../data/risk/risk_models.dart';
import 'risk_case_args.dart';
import 'risk_filter_dialog.dart';
import 'risk_widgets.dart';

Future<void> openRiskCase(
  BuildContext context, {
  required String caseId,
  required RiskActivitySource source,
  String? tid,
}) => context.push(
  Routes.riskCase,
  extra: RiskCaseArgs(caseId: caseId, tid: tid, source: source),
);

class RiskHoldScreen extends ConsumerStatefulWidget {
  const RiskHoldScreen({super.key, this.source = RiskActivitySource.quickLink});

  final RiskActivitySource source;

  @override
  ConsumerState<RiskHoldScreen> createState() => _RiskHoldScreenState();
}

class _RiskHoldScreenState extends ConsumerState<RiskHoldScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  RiskCaseFilter _filter = RiskCaseFilter.none;
  final _groups = <RiskCaseGroup>[];
  bool _loading = true;
  bool _loadingMore = false;
  int _nextPage = 1;
  int _totalPages = 1;
  String? _emptyMessage;

  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 200) _loadMore();
    });
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  RiskApi get _api => ref.read(riskApiProvider);

  Future<RiskResult<RiskCaseListResponse>> _page(int page) =>
      _api.cases(queue: _filter.queue, fromDate: _filter.fromDate(), toDate: _filter.toDate(), page: page);

  Future<void> _reload() async {
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _loadingMore = false;
    });
    final r = await _page(0);
    if (!mounted || gen != _generation) return;
    setState(() {
      _loading = false;
      _groups.clear();
      switch (r) {
        case RiskSuccess(:final data):
          _emptyMessage = null;
          _groups.addAll(data.groups);
          _nextPage = 1;
          _totalPages = data.totalPages ?? 1;
        case RiskEmpty(:final message):
          _emptyMessage = message; // e.g. NO_RISK_CASES
          _nextPage = _totalPages = 0;
        case RiskError(:final message):
          _emptyMessage = message;
          _nextPage = _totalPages = 0;
          AppToast.error(message);
      }
    });
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _nextPage >= _totalPages) return;
    final gen = _generation;
    final page = _nextPage;
    setState(() => _loadingMore = true);
    final r = await _page(page);
    if (!mounted || gen != _generation) return;
    setState(() {
      _loadingMore = false;
      if (r case RiskSuccess(:final data)) {
        _groups.addAll(data.groups);
        _nextPage = page + 1;
        _totalPages = data.totalPages ?? _totalPages;
      } else {
        _totalPages = page; // stop paging instead of retrying while scrolling
        if (r case RiskError(:final message)) AppToast.error(message);
      }
    });
  }

  Future<void> _openFilter() async {
    final f = await showRiskFilterDialog(context, current: _filter);
    if (f == null || f == _filter) return;
    _filter = f;
    await _reload();
  }

  Future<void> _open(RiskCaseSummary c) async {
    final id = c.caseId;
    if (id == null) return;
    await openRiskCase(context, caseId: id, tid: c.terminalId, source: widget.source);
    if (mounted) await _reload(); // new status after uploads / submit
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.read(riskTokenManagerProvider);
    final tid = tokens.selectedTid();
    final mid = tokens.selectedMid();
    final ids = [if (tid.isNotEmpty) 'TID: $tid', if (mid.isNotEmpty) 'MID: $mid'].join(' | ');
    final groups = mergeRiskGroups(_groups);
    final rows = <Widget>[
      for (final g in groups) ...[
        if ((g.label ?? '').isNotEmpty) RiskDateSeparator(g.label!),
        for (final c in g.cases) RiskCaseCard(c: c, onOpen: () => _open(c)),
      ],
      if (_loadingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.appThemeDark),
            ),
          ),
        ),
    ];

    return RiskPageScaffold(
      appBar: const BrandAppBar(),
      title: 'Risk Hold & Chargeback',
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    ids,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.sonicSilver),
                  ),
                ),
                TextButton.icon(
                  onPressed: _openFilter,
                  style: TextButton.styleFrom(foregroundColor: AppColors.appThemeDark),
                  icon: const Icon(Icons.tune, size: 20),
                  label: Text(
                    _filter.count > 0 ? 'Filter (${_filter.count})' : 'Filter',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.appThemeDark,
              onRefresh: _reload,
              child: _loading && _groups.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: AppColors.appThemeDark))
                  : groups.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [_RiskEmpty(message: _emptyMessage)],
                    )
                  : ListView(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(top: 6, bottom: 16),
                      children: rows,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskEmpty extends StatelessWidget {
  const _RiskEmpty({this.message});
  final String? message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 64, 16, 16),
    child: Column(
      children: [
        Image.asset('assets/images/ic_empty.png', width: 52, height: 52),
        const SizedBox(height: 8),
        Text(
          (message ?? '').isEmpty ? 'No Record Found' : message!,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.onyx),
        ),
      ],
    ),
  );
}

class RiskCaseCard extends StatelessWidget {
  const RiskCaseCard({super.key, required this.c, required this.onOpen});

  final RiskCaseSummary c;
  final VoidCallback onOpen;

  static const _label = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.onyx);
  static const _value = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx);

  (String, String, Color) _dateCell() {
    if (c.status?.toUpperCase() == 'IN_REVIEW') {
      final eta = riskDate(c.eta);
      return ('ETA', eta == null ? '-' : '${riskDay(eta)}, ${riskTime(eta)}', AppColors.vividTangelo);
    }
    // Only the status says expired: a deadline day has 0 days left and may still be extended.
    if (c.status?.toUpperCase() == 'EXPIRED') return ('Date', 'Expired', AppColors.bostonUniversityRed);
    if (c.daysLeft == null) return ('Date', '-', AppColors.onyx);
    final days = c.daysLeft! < 0 ? 0 : c.daysLeft!;
    return (
      'Date',
      '$days ${days == 1 ? 'Day' : 'Days'} Left',
      days <= 1 ? AppColors.bostonUniversityRed : AppColors.vividTangelo,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, Widget value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _label),
          const SizedBox(height: 4),
          value,
        ],
      ),
    );
    Widget row(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [a, const SizedBox(width: 8), b]),
    );
    final (dateLabel, dateText, dateColor) = _dateCell();
    final action = (c.actionLabel ?? '').isNotEmpty ? c.actionLabel! : prettifyCode(c.action);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.white,
        elevation: 3,
        shadowColor: const Color(0x55000000),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row(
                  cell('TID', Text(c.terminalId ?? '-', style: _value)),
                  cell('Amount', Text('₹${riskAmount(c.amount)}', style: _value)),
                ),
                row(
                  cell(
                    'Status',
                    Row(
                      children: [
                        Icon(Icons.circle, size: 8, color: riskStatusColor(c.statusColor)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(c.statusLabel ?? prettifyCode(c.status), style: _value)),
                      ],
                    ),
                  ),
                  cell('Action', Text(action.isEmpty ? '-' : action, style: _value)),
                ),
                row(
                  cell('Type', Text(c.isChargeback ? 'Chargeback' : 'Risk Held', style: _value)),
                  cell(dateLabel, Text(dateText, style: _value.copyWith(color: dateColor))),
                ),
                const Text('Reason', style: _label),
                const SizedBox(height: 4),
                Text((c.reason ?? '').isEmpty ? '-' : c.reason!, style: _value.copyWith(height: 1.4)),
                if (c.showUploadButton == true) ...[
                  const SizedBox(height: 12),
                  // Android: centred, upload arrow, bold letter-spaced text.
                  Center(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: onOpen,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.appThemeDark,
                          side: const BorderSide(color: AppColors.appThemeDark),
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          textStyle: const TextStyle(
                            fontFamily: 'Montserrat',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                        icon: const Icon(Icons.file_upload_outlined, size: 16),
                        label: const Text('Upload Document'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
