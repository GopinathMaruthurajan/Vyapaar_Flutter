import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/sub_page_header.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/reports_support.dart';
import '../risk_hold/risk_widgets.dart';
import 'report_download.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) {
          final tabs = DefaultTabController.of(context);
          return Scaffold(
            backgroundColor: AppColors.white,
            body: SubPage(
              title: 'My Report',
              background: AppColors.white,
              onBack: () => context.go(Routes.home),
              child: const Column(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: AppColors.appThemeDark,
                      unselectedLabelColor: AppColors.sonicSilver,
                      indicatorColor: AppColors.appThemeDark,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: AppColors.gainsboro,
                      dividerHeight: 2,
                      labelStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 15, fontWeight: FontWeight.w700),
                      unselectedLabelStyle: TextStyle(
                        fontFamily: 'Montserrat',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      tabs: [
                        Tab(text: 'Transaction'),
                        Tab(text: 'Settlement'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _ReportList(kind: 'Transaction'),
                        _ReportList(kind: 'Settlement'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Android shows the "generate report" FAB on the Settlement tab only.
            floatingActionButton: ListenableBuilder(
              listenable: tabs,
              builder: (_, _) => tabs.index == 1
                  ? FloatingActionButton(
                      tooltip: 'Generate Report',
                      backgroundColor: AppColors.appThemeDark,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      onPressed: () => context.push(Routes.requestReport),
                      child: const Icon(Icons.add, size: 30),
                    )
                  : const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }
}

class _ReportList extends ConsumerStatefulWidget {
  const _ReportList({required this.kind});

  final String kind;

  @override
  ConsumerState<_ReportList> createState() => _ReportListState();
}

class _ReportListState extends ConsumerState<_ReportList> with AutomaticKeepAliveClientMixin {
  List<SettlementReport>? _rows;
  bool _loading = true;

  bool get _isTransaction => widget.kind == 'Transaction';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await ref
        .read(vyapaarApiProvider)
        .settlementReports(path: widget.kind, page: 1, size: 5, sort: 'createdAt,desc');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _rows = switch (r) {
        ApiSuccess(:final data) => data.content,
        ApiFailure() => const [],
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rows = _rows ?? const [];
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: AppColors.appThemeDark,
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                if (_loading && _rows == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
                  )
                else if (rows.isEmpty)
                  _Empty(onCreate: () => context.push(Routes.requestReport))
                else
                  for (final r in rows) _ReportTile(row: r, forceExcel: _isTransaction),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportTile extends ConsumerWidget {
  const _ReportTile({required this.row, required this.forceExcel});

  final SettlementReport row;

  final bool forceExcel;

  static String _range(String from, String to) {
    final inF = DateFormat('dd-MM-yyyy'), outF = DateFormat('dd MMM yyyy');
    String f(String s) {
      try {
        return outF.format(inF.parseStrict(s));
      } catch (_) {
        return s;
      }
    }

    return from.isEmpty || to.isEmpty ? '' : '${f(from)} - ${f(to)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = forceExcel ? 'excel' : (row.fileType ?? '').toLowerCase();
    final pdf = type == 'pdf';
    final title = row.tid.isNotEmpty ? row.tid : ((row.vpa ?? '').isNotEmpty ? row.vpa! : 'N/A');
    // Android: red PDF / green XLS file icon, hidden until the file is ready.
    final icon = pdf ? RiskIcon.pdf : RiskIcon.xls;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.lightSilver)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.sonicSilver),
                ),
                const SizedBox(height: 6),
                Text(
                  _range(row.fromDate, row.toDate),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.onyx),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: row.fileExist ? AppColors.laSalleGreen : AppColors.vividTangelo,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      row.fileExist ? 'Complete' : 'In Progress',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (row.fileExist)
            IconButton(
              tooltip: 'Download',
              icon: icon.build(size: 26),
              onPressed: () => downloadReport(
                context,
                ref,
                row.fileUrl ?? '',
                pdf: pdf,
                prompt: pdf
                    ? 'Do you want to open the PDF file now?'
                    : forceExcel
                    ? 'Do you want to open the transaction file now?'
                    : 'Do you want to open the Settlement file now?',
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Column(
      children: [
        Image.asset('assets/images/ic_record_empty.png', height: 140),
        const SizedBox(height: 12),
        const Text('No Reports', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 4),
        const Text(
          'Download at least one report to view Transaction Report',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.sonicSilver),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.appThemeDark),
          onPressed: onCreate,
          child: const Text('CREATE REPORT'),
        ),
      ],
    ),
  );
}
