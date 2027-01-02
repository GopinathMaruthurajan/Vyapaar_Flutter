import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';
import '../../core/utils/formatters.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/common.dart';
import '../../data/models/transactions.dart';
import '../../data/session.dart';
import '../home/home_data.dart';
import 'detail_args.dart';
import 'filter_sheet.dart';
import 'paged_txn_list.dart';
import 'txn_filters.dart';
import 'txn_widgets.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  @override
  Widget build(BuildContext context) {
    final session = ref.watchSession();
    final ids = MerchantIds.ofSession(session);
    final pages = <(String, Widget)>[
      if (ids.tids.isNotEmpty) ('POS', _PosTab(tids: ids.tids)),
      if (ids.vpas.isNotEmpty) ('STATIC QR', _QrTab(vpas: ids.vpas)),
    ];

    // Android shows "Refreshed every 5 minutes" on the POS tab only.
    SubPageHeader headerFor({required bool pos}) => SubPageHeader(
      title: 'Transactions',
      onBack: () => context.go(Routes.home),
      trailing: !pos ? null : const Row(
        children: [
          Icon(Icons.info_outline, size: 14, color: AppColors.sonicSilver),
          SizedBox(width: 4),
          Text('Refreshed every 5 minutes', style: TextStyle(fontSize: 11, color: AppColors.sonicSilver)),
        ],
      ),
    );

    if (pages.isEmpty) {
      return Column(
        children: [
          headerFor(pos: false),
          if (session.hasNothingAssigned)
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    MerchantIds.nothingAssigned,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx),
                  ),
                ),
              ),
            )
          else
            const NoRecords(),
        ],
      );
    }

    return DefaultTabController(
      key: ValueKey(pages.map((p) => p.$1).join()), // the tabs change when the Owner changes access
      length: pages.length,
      child: Column(
        children: [
          Builder(
            builder: (context) {
              final tabs = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: tabs,
                builder: (_, _) => headerFor(pos: pages[tabs.index].$1 == 'POS'),
              );
            },
          ),
          // Android screenshot: uppercase labels, thick underline over an inset grey divider.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.appThemeDark,
              unselectedLabelColor: AppColors.sonicSilver,
              indicator: const UnderlineTabIndicator(borderSide: BorderSide(color: AppColors.appThemeDark, width: 3)),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: AppColors.gainsboro,
              dividerHeight: 2,
              labelStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 15, fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              tabs: [for (final (label, _) in pages) Tab(text: label)],
            ),
          ),
          Expanded(child: TabBarView(children: [for (final (_, page) in pages) page])),
        ],
      ),
    );
  }
}

// =================================================================== POS

class _PosTab extends ConsumerStatefulWidget {
  const _PosTab({required this.tids});
  final List<String> tids;

  @override
  ConsumerState<_PosTab> createState() => _PosTabState();
}

class _PosTabState extends ConsumerState<_PosTab> with AutomaticKeepAliveClientMixin {
  late Set<String> _selected = {widget.tids.first};
  PosFilter _filter = PosFilter.none;
  String _search = '';
  double? _total;

  static const _sort = 'response_received_time,desc';
  static const _size = 50;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(_PosTab old) {
    super.didUpdateWidget(old);
    final kept = _stillAssigned(_selected, widget.tids);
    if (kept.length == _selected.length && kept.containsAll(_selected)) return;
    _selected = kept;
    _loadTotal();
  }

  List<String> get _tids => [
    for (final t in widget.tids)
      if (_selected.contains(t)) t,
  ];

  String get _query =>
      '${_tids.join(",")}|$_search|${_filter.txnStatus}|${_filter.txnTypes}|'
      '${_filter.date.from}|${_filter.date.to}';

  @override
  void initState() {
    super.initState();
    _loadTotal();
  }

  Future<ApiResult<Page<PosTransaction>>> _page(int page) {
    final api = ref.read(vyapaarApiProvider);
    final f = _filter;
    if (f.filterCode == 0) {
      return api.posTransactions(
        searchTerm: _search,
        tidList: _tids,
        page: page,
        sort: _sort,
        size: _size,
        body: f.listBody,
      );
    }
    final (from, to) = f.hasDates ? f.date.rangeOrToday() : (0, 0);
    return api.posTransactionsWithFilter(
      filter: f.filterCode,
      fromDate: from,
      toDate: to,
      searchTerm: _search,
      tidList: _tids,
      page: page,
      sort: _sort,
      size: _size,
      body: f.listBody,
    );
  }

  Future<void> _loadTotal() async {
    final (from, to) = _filter.date.rangeOrToday();
    final r = await ref
        .read(vyapaarApiProvider)
        .posTransactionTotal(
          filter: _filter.rangeFilterCode,
          tidList: _tids,
          fromDate: from,
          toDate: to,
          searchTerm: _search,
          body: _filter.rangeBody,
        );
    if (mounted) setState(() => _total = r is ApiSuccess<PosTotal> ? r.data.amount : null);
  }

  void _changed(VoidCallback update) {
    setState(update);
    _loadTotal(); // Android skips this on search; totals should match what's listed.
  }

  String get _totalDescription => totalDescription(_filter.date, _tids);

  Future<void> _download() async {
    if (_tids.length != 1) return AppToast.error('Report download not allowed more then one');
    if (_filter.count == 0 && !await confirmTodayDownload(context)) return;
    final (from, to) = _filter.date.rangeOrToday();
    final r = await ref
        .read(vyapaarApiProvider)
        .downloadPosTransactions(
          filter: _filter.rangeFilterCode,
          fromDate: from,
          toDate: to,
          searchTerm: _search,
          tid: _tids.single,
          body: _filter.rangeBody,
        );
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data):
        await saveAndOfferXlsx(context, data, 'Bijlipay_pos_transactions');
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  void _open(PosTransaction t) {
    if (t.status == TxnStatus.failed) return AppToast.error('Failed transactions do not have charge slips.');
    context.push(
      Routes.transactionDetail,
      extra: PosDetailArgs(tid: t.terminalId, rrn: t.rrNumber, status: t.status.label, txnType: t.txnType),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PagedTxnList<PosTransaction>(
      query: _query,
      loadPage: _page,
      dateOf: (t) => parseTxnTimestamp(t.responseReceivedTime ?? ''),
      onRefresh: _loadTotal,
      header: _Toolbar(
        selector: IdSelector(
          label: 'Terminal ID',
          all: widget.tids,
          selected: _selected,
          onChanged: (s) => _changed(() => _selected = s),
        ),
        filterCount: _filter.count,
        onFilter: () async {
          final f = await showTxnFilterSheet(context, current: _filter, posOptions: true);
          if (f != null) _changed(() => _filter = f);
        },
        onDownload: _download,
        onSearch: (s) => _changed(() => _search = s),
        total: TotalBanner(amount: _total, description: _totalDescription),
      ),
      tileOf: (t) {
        final upi = t.mti.contains('100');
        final title = upi
            ? (t.maskedCardNumber.length > 15 ? '${t.maskedCardNumber.substring(0, 15)}...' : t.maskedCardNumber)
            : '**** ${t.maskedCardNumber.isEmpty ? t.rrNumber : _last4(t.maskedCardNumber)}';
        return TxnTile(
          leading: upi
              ? const Icon(Icons.qr_code_2, color: AppColors.onyx, size: 18)
              : Image.asset(cardBrandAsset(t.bin), fit: BoxFit.contain),
          title: title,
          time: time24To12(t.txnTime, withSeconds: true),
          amount: t.status == TxnStatus.voided ? t.txnAdditionalAmount : t.txnAmount,
          status: t.status,
          onTap: () => _open(t),
        );
      },
    );
  }

  static String _last4(String masked) => masked.length > 4 ? masked.substring(masked.length - 4) : masked;
}

// ============================================================== Static QR

class _QrTab extends ConsumerStatefulWidget {
  const _QrTab({required this.vpas});
  final List<String> vpas;

  @override
  ConsumerState<_QrTab> createState() => _QrTabState();
}

class _QrTabState extends ConsumerState<_QrTab> with AutomaticKeepAliveClientMixin {
  late Set<String> _selected = {widget.vpas.first};
  PosFilter _filter = PosFilter.none; // only the date part is used
  String _search = '';
  double? _total;

  static const _sort = 'created_at,desc';
  static const _size = 50;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(_QrTab old) {
    super.didUpdateWidget(old);
    final kept = _stillAssigned(_selected, widget.vpas);
    if (kept.length == _selected.length && kept.containsAll(_selected)) return;
    _selected = kept;
    _loadTotal();
  }

  // Android sends no VPA on first load (its list starts empty); we send the selection.
  List<String> get _vpas => [
    for (final v in widget.vpas)
      if (_selected.contains(v)) v,
  ];

  String get _query => '${_vpas.join(",")}|$_search|${_filter.date.from}|${_filter.date.to}';

  @override
  void initState() {
    super.initState();
    _loadTotal();
  }

  Future<void> _loadTotal() async {
    final (from, to) = _filter.date.rangeOrToday();
    final r = await ref
        .read(vyapaarApiProvider)
        .qrTransactionTotal(filter: 3, fromDate: from, toDate: to, vpaList: _vpas, searchTerm: _search);
    if (mounted) setState(() => _total = r is ApiSuccess<double> ? r.data : null);
  }

  void _changed(VoidCallback update) {
    setState(update);
    _loadTotal();
  }

  Future<void> _download() async {
    if (_vpas.length != 1) return AppToast.error('Report download not allowed more then one');
    if (!_filter.hasDates && !await confirmTodayDownload(context)) return;
    final (from, to) = _filter.date.rangeOrToday();
    final r = await ref
        .read(vyapaarApiProvider)
        .downloadQrTransactions(filter: 3, fromDate: from, toDate: to, vpa: _vpas.single, searchTerm: _search);
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data):
        await saveAndOfferXlsx(context, data, 'Bijlipay_Static_QR_transactions');
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  static String _maskVpa(String vpa) {
    final at = vpa.indexOf('@');
    if (at < 0) return vpa;
    final user = vpa.substring(0, at);
    return '***${user.length > 5 ? user.substring(user.length - 5) : user}${vpa.substring(at)}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final api = ref.read(vyapaarApiProvider);
    return PagedTxnList<QrTransaction>(
      query: _query,
      loadPage: (page) {
        if (_filter.hasDates) {
          final (from, to) = _filter.date.rangeOrToday();
          return api.qrTransactionsWithFilter(
            filter: 3,
            fromDate: from,
            toDate: to,
            searchTerm: _search,
            vpaList: _vpas,
            page: page,
            sort: _sort,
            size: _size,
          );
        }
        return api.qrTransactions(searchTerm: _search, vpaList: _vpas, page: page, sort: _sort, size: _size);
      },
      dateOf: (t) => parseTxnTimestamp(t.transactionTimestamp),
      onRefresh: _loadTotal,
      header: _Toolbar(
        selector: IdSelector(
          label: 'Static QR',
          all: widget.vpas,
          selected: _selected,
          display: _maskVpa,
          onChanged: (s) => _changed(() => _selected = s),
        ),
        filterCount: _filter.hasDates ? 1 : 0,
        onFilter: () async {
          final f = await showTxnFilterSheet(context, current: _filter, posOptions: false);
          if (f != null) _changed(() => _filter = f);
        },
        onDownload: _download,
        onSearch: (s) => _changed(() => _search = s),
        total: TotalBanner(
          amount: _total,
          description: qrTotalDescription,
        ),
      ),
      tileOf: (t) {
        final at = parseTxnTimestamp(t.transactionTimestamp);
        return TxnTile(
          leading: const Icon(Icons.qr_code_2, color: AppColors.onyx, size: 18),
          title: t.customerVpa,
          time: at == null ? '' : DateFormat('hh:mm:ss a').format(toIst(at)),
          amount: double.tryParse(t.transactionAmount) ?? 0,
          status: t.status,
          onTap: () => context.push(
            Routes.staticQrTransactionDetail,
            extra: StaticQrDetailArgs(
              dateAndTime: t.transactionTimestamp,
              transactionId: t.gatewayTransactionId,
              amount: t.transactionAmount,
              creditVpa: t.creditVpa,
              customerVpa: t.customerVpa,
              rrn: t.rrn,
            ),
          ),
        );
      },
    );
  }
}

// ================================================================ shared

/// Drops selected IDs that are no longer available. Never empty: a request without an ID would ask
/// for the whole merchant's data.
Set<String> _stillAssigned(Set<String> selected, List<String> available) {
  final kept = selected.where(available.contains).toSet();
  return kept.isEmpty ? {available.first} : kept;
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.selector,
    required this.filterCount,
    required this.onFilter,
    required this.onDownload,
    required this.onSearch,
    required this.total,
  });

  final Widget selector;
  final int filterCount;
  final VoidCallback onFilter;
  final VoidCallback onDownload;
  final ValueChanged<String> onSearch;
  final Widget total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          selector,
          const SizedBox(height: 12),
          total,
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(child: TxnSearchField(onSearch: onSearch)),
                const SizedBox(width: 12),
                FilterButton(count: filterCount, onPressed: onFilter),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: onDownload,
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('Download'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.appThemeDark,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
