import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart';
import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/common.dart';
import '../../data/models/reports_support.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_models.dart';
import '../../data/session.dart';
import '../../data/user_session.dart';
import '../risk_hold/risk_hold_screen.dart';
import '../risk_hold/risk_widgets.dart';
import '../transactions/txn_widgets.dart';
import '../zippy/zippy_chat_sheet.dart';
import 'create_ticket_sheet.dart';

Color ticketStatusColor(String status) {
  final s = status.toLowerCase();
  if (s == 'completed' || s == 'complete') return AppColors.laSalleGreen;
  if (s.contains('merged')) return AppColors.vividTangelo;
  if (s == 'pending') return AppColors.bostonUniversityRed;
  return AppColors.vividTangelo;
}

enum SupportItemType { serviceTicket, riskHold, chargeback }

class SupportItem {
  const SupportItem({
    required this.type,
    required this.title,
    required this.date,
    required this.status,
    required this.isClosed,
    this.ticket,
    this.riskCase,
  });

  final SupportItemType type;
  final String title;
  final DateTime? date;
  final String status;
  final bool isClosed;
  final Ticket? ticket;
  final RiskCaseSummary? riskCase;

  static const _closedTicketStatuses = {'completed', 'complete', 'release', 'closed', 'resolved'};

  factory SupportItem.ticket(Ticket t) => SupportItem(
    type: SupportItemType.serviceTicket,
    title: t.ticketTitle.split(' -').first,
    date: DateTime.tryParse(t.createdAt)?.toLocal(),
    status: t.status,
    isClosed: _closedTicketStatuses.contains(t.status.trim().toLowerCase()),
    ticket: t,
  );

  factory SupportItem.risk(RiskCaseSummary c, {required bool closed, String? holdDate}) => SupportItem(
    type: c.isChargeback ? SupportItemType.chargeback : SupportItemType.riskHold,
    title: riskAmount(c.amount),
    date: DateTime.tryParse(holdDate ?? ''),
    status: _riskStatusText(c.status) ?? c.statusLabel ?? 'In Progress',
    isClosed: closed,
    riskCase: c,
  );

  static String? _riskStatusText(String? code) => switch (code?.toUpperCase()) {
    'ACTION_PENDING' => 'Action pending',
    'IN_REVIEW' => 'Under review by Risk Team',
    'ON_HOLD' => 'On hold',
    'EXPIRED' => 'Expired',
    'APPROVED' => 'Approved',
    'COMPLETED' => 'Completed',
    _ => null,
  };
}

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  static const _openStatuses = 'ACTION_PENDING,IN_REVIEW,ON_HOLD,EXPIRED';
  static const _closedStatuses = 'APPROVED,COMPLETED';

  List<SupportItem>? _items;
  int _riskOpenTotal = 0;
  int _riskClosedTotal = 0;
  int _generation = 0;
  bool _chatOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gen = ++_generation;
    setState(() => _items = null);
    final risk = ref.read(riskApiProvider);
    final results = await Future.wait<Object>([
      ref.read(vyapaarApiProvider).tickets(page: 1, sort: 'createdAt,desc', size: 100),
      risk.allCases(status: _openStatuses),
      risk.allCases(status: _closedStatuses),
    ]);
    if (!mounted || gen != _generation) return;

    final tickets = results[0] as ApiResult<Page<Ticket>>;
    (List<SupportItem>, int) cases(Object r, {required bool closed}) {
      if (r is! RiskSuccess<RiskCaseListResponse>) return (const [], 0);
      final items = [
        for (final g in r.data.groups)
          for (final c in g.cases) SupportItem.risk(c, closed: closed, holdDate: g.date),
      ];
      return (items, r.data.totalElements ?? items.length);
    }

    final (open, openTotal) = cases(results[1], closed: false);
    final (closed, closedTotal) = cases(results[2], closed: true);
    final merged = [
      if (tickets case ApiSuccess(:final data)) ...data.content.map(SupportItem.ticket),
      ...open,
      ...closed,
    ]..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    setState(() {
      _items = merged;
      _riskOpenTotal = openTotal;
      _riskClosedTotal = closedTotal;
    });
  }

  Future<void> _create() async {
    if (await showCreateTicketSheet(context)) await _load();
  }

  Future<void> _openChat() async {
    if (_chatOpen) return;
    _chatOpen = true;
    final supportTab = AppBottomBar.routes.indexOf(Routes.support);
    final tab = await showZippyChat(context, selectedTab: supportTab);
    _chatOpen = false;
    if (mounted && tab != null && tab != supportTab) StatefulNavigationShell.maybeOf(context)?.goBranch(tab);
  }

  Future<void> _openItem(SupportItem item) async {
    final c = item.riskCase;
    if (c?.caseId != null) {
      await openRiskCase(context, caseId: c!.caseId!, tid: c.terminalId, source: RiskActivitySource.support);
      if (mounted) await _load();
    } else if (item.ticket != null) {
      await _showTicket(item.ticket!);
    }
  }

  Future<void> _showTicket(Ticket t) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    builder: (_) => SafeArea(child: _TicketDetails(t)),
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final isOwner = !ref.watchSession().isManager;
    final open = [...?items?.where((i) => !i.isClosed)];
    final closed = [...?items?.where((i) => i.isClosed)];
    int count(List<SupportItem> list, int riskTotal) =>
        list.where((i) => i.type == SupportItemType.serviceTicket).length + riskTotal;

    Widget tab(List<SupportItem> list) => RefreshIndicator(
      color: AppColors.appThemeDark,
      onRefresh: _load,
      child: items == null
          ? ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
                ),
              ],
            )
          : list.isEmpty
          ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [NoRecords()])
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 6, bottom: 148),
              children: [for (final i in list) _SupportCard(item: i, showRaisedBy: isOwner, onTap: () => _openItem(i))],
            ),
    );

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: Column(
          children: [
            TabBar(
              labelColor: AppColors.appThemeDark,
              unselectedLabelColor: AppColors.sonicSilver,
              indicatorColor: AppColors.appThemeDark,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: AppColors.gainsboro,
              labelStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 14, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: items == null ? 'Open' : 'Open (${count(open, _riskOpenTotal)})'),
                Tab(text: items == null ? 'Closed' : 'Closed (${count(closed, _riskClosedTotal)})'),
              ],
            ),
            Expanded(child: TabBarView(children: [tab(open), tab(closed)])),
          ],
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 52,
              child: FloatingActionButton(
                heroTag: null,
                tooltip: 'Chat with us',
                backgroundColor: AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: AppColors.gainsboro),
                ),
                onPressed: _openChat,
                child: SvgPicture.asset('assets/images/ic_chat.svg', width: 32, height: 32),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox.square(
              dimension: 52,
              child: FloatingActionButton(
                heroTag: null,
                tooltip: 'Report an Issue',
                backgroundColor: AppColors.appThemeDark,
                foregroundColor: AppColors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                onPressed: _create,
                child: const Icon(Icons.add),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportCard extends StatelessWidget {
  const _SupportCard({required this.item, required this.showRaisedBy, required this.onTap});

  final SupportItem item;

  /// Tells the Owner which tickets came from a Manager.
  final bool showRaisedBy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (typeLabel, icon, title, action) = switch (item.type) {
      SupportItemType.serviceTicket => ('Service Ticket', RiskIcon.ticket, item.title, 'View Ticket'),
      SupportItemType.riskHold => (
        'Risk Hold',
        RiskIcon.supportRiskHold,
        'Transaction - Rs. ${item.title}/- on risk hold',
        'View Risk',
      ),
      SupportItemType.chargeback => (
        'Chargeback',
        RiskIcon.chargeBack,
        'Transaction - Rs. ${item.title}/- on chargeback',
        'View Chargeback',
      ),
    };
    final date = item.date;
    final ticket = item.ticket;
    final raisedBy = showRaisedBy && UserSession.isManagerRole(ticket?.raisedByRole)
        ? ticket?.raisedByName?.trim() ?? ''
        : '';
    const grey = TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.sonicSilver);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.white,
        elevation: 2,
        shadowColor: const Color(0x44000000),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                icon.build(size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(typeLabel, style: grey),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onyx),
                      ),
                      if (date != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.type == SupportItemType.serviceTicket
                              ? '${riskDay(date)}, ${riskTime(date)}'
                              : riskDay(date),
                          style: grey,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Status: ${item.status}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
                      ),
                      if (raisedBy.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Raised by: $raisedBy', style: grey.copyWith(fontSize: 12)),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            action,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.appThemeDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 14, color: AppColors.appThemeDark),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketDetails extends StatelessWidget {
  const _TicketDetails(this.t);
  final Ticket t;

  @override
  Widget build(BuildContext context) {
    final isVpa = (t.tid ?? '').isEmpty && (t.mid ?? '').isEmpty;
    Widget field(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.sonicSilver)),
          ),
          Expanded(child: value),
        ],
      ),
    );
    const v = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onyx);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          field('ID', Text(t.ticketNumber, style: v)),
          field('Type', Text(t.ticketTitle, style: v)),
          field(
            'Status',
            Row(
              children: [
                Icon(Icons.circle, size: 8, color: ticketStatusColor(t.status)),
                const SizedBox(width: 6),
                Flexible(child: Text(t.status, style: v)),
              ],
            ),
          ),
          field('Description', Text(t.ticketDetails, style: v.copyWith(fontWeight: FontWeight.w500))),
          field(isVpa ? 'VPA' : 'TID', Text(isVpa ? t.vpa : (t.tid ?? ''), style: v)),
        ],
      ),
    );
  }
}
