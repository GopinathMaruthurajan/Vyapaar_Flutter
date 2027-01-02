import 'dart:math';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/firebase/firebase_setup.dart';
import '../../core/firebase/push_service.dart';
import '../../core/firebase/update_checker.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/amount_text.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import '../../core/network/api_client.dart';
import '../../data/models/transactions.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_models.dart';
import '../../data/session.dart';
import '../my_device/my_device_dialog.dart';
import '../risk_hold/risk_widgets.dart';
import '../transactions/detail_args.dart';
import '../transactions/txn_widgets.dart';
import 'add_tid_vpa_dialog.dart';
import 'home_data.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _tid;
  String? _vpa;
  TransactionSummary? _summary;
  bool _loading = true;
  bool _refreshingProfile = false;
  int _generation = 0; // drops replies for an ID that is no longer selected

  static const _accessRefresh = Duration(seconds: 60);
  DateTime _accessCheckedAt = DateTime.now();
  bool _visible = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_visible) _refreshManagerAccess();
      },
    );
    _load(refreshProfile: ref.read(profileProvider) == null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A notification tapped before login / on cold start (Android: intent extras on Home).
      if (pendingPush != null) ref.read(pushServiceProvider).openPending();
      UpdateChecker.check(context);
      if (firebaseReady) {
        FirebaseAnalytics.instance.logSelectContent(contentType: 'Screen', itemId: 'HomeScreen');
      }
      ref.read(riskApiProvider).registerDeviceToken(ref.read(deviceTokenProvider));
      _checkRiskReminder();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tickers stop while another tab or page covers Home, so this tells when it is shown again.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) _refreshManagerAccess();
    _visible = visible;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// The Owner can change a Manager's access at any time, so check it when Home is opened. Quiet:
  /// Home keeps showing what it has if this fails.
  void _refreshManagerAccess() {
    final now = DateTime.now();
    if (!ref.readSession().isManager || now.difference(_accessCheckedAt) < _accessRefresh) return;
    _accessCheckedAt = now;
    ref.read(sessionServiceProvider).refreshProfile().ignore();
  }

  /// Selects the saved TID, or the first ones this user may see.
  void _selectIds({bool keepCurrent = false}) {
    final ids = MerchantIds.ofSession(ref.readSession());
    final saved = ref.read(riskTokenManagerProvider).selectedTid();
    if (!keepCurrent || !ids.tids.contains(_tid)) _tid = ids.tids.contains(saved) ? saved : ids.tids.firstOrNull;
    if (!keepCurrent || !ids.vpas.contains(_vpa)) _vpa = ids.vpas.firstOrNull;
  }

  /// Loads the data again when a profile refresh took away the selected TID / VPA or gave a first one.
  void _onProfileChanged() {
    if (_refreshingProfile || ref.read(profileProvider) == null) return;
    final before = (_tid, _vpa);
    _selectIds(keepCurrent: true);
    if (before == (_tid, _vpa)) return;
    setState(() => _summary = null);
    _syncRiskMerchant();
    _fetchSummary();
  }

  static bool _riskReminderChecked = false;

  Future<void> _checkRiskReminder() async {
    if (_riskReminderChecked) return;
    _riskReminderChecked = true;
    final api = ref.read(riskApiProvider);
    final r = await api.reminderPopup();
    if (!mounted || r is! RiskSuccess<RiskReminderPopup> || r.data.showPopup != true) return;
    final popup = r.data;
    await showRiskInfoDialog(
      context,
      icon: RiskIcon.popupNotification.build(size: 22),
      title: popup.title ?? 'Notification',
      message: popup.message ?? '',
      positiveText: popup.ctaLabel ?? 'View Risk',
      closeIcon: popup.closable != false,
      dismissible: popup.dismissOnOutsideTap == true,
      onPositive: () {
        api.activity(RiskActivityEvent.popupViewRisk, RiskActivitySource.popup, popupId: popup.popupId);
        context.push(Routes.riskHold, extra: RiskActivitySource.popup);
      },
      onNegative: () => api.activity(RiskActivityEvent.popupClosed, RiskActivitySource.popup, popupId: popup.popupId),
    );
  }

  void _syncRiskMerchant() {
    final tid = _tid;
    if (tid == null || tid.isEmpty) return;
    final mid = ref.read(profileProvider)?.tidList.where((t) => t.tid == tid).firstOrNull?.mid;
    ref.read(riskTokenManagerProvider).selectMerchant(mid, tid: tid);
  }

  Future<void> _load({bool refreshProfile = false}) async {
    setState(() => _loading = true);
    if (refreshProfile) {
      _refreshingProfile = true;
      final r = await ref.read(sessionServiceProvider).refreshProfile();
      _refreshingProfile = false;
      if (!mounted) return;
      if (r case ApiFailure(:final message) when !r.isUnauthorized) AppToast.error(message);
    }
    _selectIds();
    _syncRiskMerchant();
    await _fetchSummary();
  }

  Future<void> _fetchSummary() async {
    final generation = ++_generation;
    // Without an ID the server would answer for the whole merchant.
    if (ref.readSession().hasNothingAssigned) {
      return setState(() {
        _loading = false;
        _summary = null;
      });
    }
    setState(() => _loading = true);
    final result = await ref.read(vyapaarApiProvider).transactionSummary({'tid': ?_tid, 'vpa': ?_vpa});
    if (!mounted || generation != _generation) return;
    setState(() {
      _loading = false;
      // On failure show zeros / "No Record Found" rather than another TID's data.
      _summary = switch (result) {
        ApiSuccess(:final data) => data,
        _ => null,
      };
    });
    if (result case ApiFailure(:final message) when !result.isUnauthorized) AppToast.error(message);
  }

  Future<void> _pick(BuildContext anchor, {required bool vpa}) async {
    final session = ref.readSession();
    final ids = MerchantIds.ofSession(session);
    final picked = await _showIdDropdown(
      anchor,
      canAdd: !session.isManager,
      items: vpa ? ids.vpas : ids.tids,
      selected: vpa ? _vpa : _tid,
      isVpa: vpa,
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case _Selected(:final value):
        setState(() {
          if (vpa) {
            _vpa = value;
          } else {
            _tid = value;
            _summary = null; // drop the previous TID's figures before the new ones arrive
          }
        });
        if (!vpa) _syncRiskMerchant();
        await _fetchSummary();
      case _AddRequested(:final isVpa):
        if (await showAddTidVpaDialog(context, isVpa: isVpa)) await _load();
    }
  }

  void _openRecent(RecentTxn t) {
    if (t.status == TxnStatus.failed) return; // Android: failed rows aren't tappable
    if (t.qr case final q?) {
      context.push(
        Routes.staticQrTransactionDetail,
        extra: StaticQrDetailArgs(
          dateAndTime: q.transactionTimestamp,
          transactionId: q.gatewayTransactionId,
          amount: q.transactionAmount,
          creditVpa: q.creditVpa,
          customerVpa: q.customerVpa,
          rrn: q.rrn,
        ),
      );
    } else if (t.pos case final p?) {
      context.push(
        Routes.transactionDetail,
        extra: PosDetailArgs(tid: _tid ?? p.terminalId, rrn: p.rrNumber, status: t.status.label, txnType: p.txnType),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watchSession();
    ref.listen(profileProvider, (_, _) => _onProfileChanged());
    final ids = MerchantIds.ofSession(session);
    final manager = session.isManager;
    final nothingAssigned = session.hasNothingAssigned;
    final s = _summary;
    final recent = [
      if (s != null)
        for (final t in buildRecent(s))
          // Nothing of a kind the Manager has no ID for, even if the server sends it.
          if (!manager || (t.isQr ? ids.vpas : ids.tids).isNotEmpty) t,
    ];

    const welcome = TextStyle(
      fontSize: 19,
      height: 1.2,
      fontWeight: FontWeight.w900,
      color: AppColors.black,
      letterSpacing: 0.3,
    );
    return ColoredBox(
      color: AppColors.white,
      child: RefreshIndicator(
        color: AppColors.appThemeDark,
        onRefresh: () => _load(refreshProfile: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            // Android: shop icon beside "WELCOME" over the merchant name, both heavy black caps.
            Row(
              children: [
                const SizedBox(width: 4),
                const Icon(Icons.storefront_outlined, color: AppColors.onyx, size: 34),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('WELCOME', style: welcome),
                      Text(
                        (manager ? session.userName : session.merchantName).toUpperCase(),
                        maxLines: 1, // Android: one line, "SKILWORTH TECHNOLOGIES PR…"
                        overflow: TextOverflow.ellipsis,
                        style: welcome,
                      ),
                      if (manager)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${session.merchantName} · Manager',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onyx),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (manager && !nothingAssigned)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Showing data only for Terminal IDs / VPAs assigned to you',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
                ),
              ),
            const SizedBox(height: 22),
            if (_loading && s == null)
              const _Skeleton()
            else if (nothingAssigned) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 26),
                child: Text(
                  MerchantIds.nothingAssigned,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx),
                ),
              ),
              const SizedBox(height: 14),
              const _QuickLinks(onMyDevice: null),
            ] else ...[
              _TotalsRow(
                ids: ids,
                manager: manager,
                tid: _tid,
                vpa: _vpa,
                summary: s,
                onPickTid: (anchor) => _pick(anchor, vpa: false),
                onPickVpa: (anchor) => _pick(anchor, vpa: true),
              ),
              const SizedBox(height: 32),
              if (recent.isNotEmpty)
                _RecentCarousel(rows: recent, onOpen: _openRecent, onViewAll: () => context.go(Routes.transactions))
              else
                _RecentEmpty(onViewAll: () => context.go(Routes.transactions)),
              // Android has no promo banner here.
              const SizedBox(height: 40),
              _QuickLinks(onMyDevice: manager ? null : () => showMyDeviceDialog(context)),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- totals

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({
    required this.ids,
    required this.manager,
    required this.tid,
    required this.vpa,
    required this.summary,
    required this.onPickTid,
    required this.onPickVpa,
  });

  final MerchantIds ids;

  /// A Manager always gets both cards; one with nothing assigned says so.
  final bool manager;
  final String? tid;
  final String? vpa;
  final TransactionSummary? summary;
  final ValueChanged<BuildContext> onPickTid;
  final ValueChanged<BuildContext> onPickVpa;

  @override
  Widget build(BuildContext context) {
    final tidCard = _TotalsCard(
      label: 'Terminal ID',
      value: tid,
      totals: summary?.tid.firstOrNull,
      background: AppColors.appTheme,
      onPick: onPickTid,
      emptyText: manager && ids.tids.isEmpty ? 'No Terminal ID assigned' : null,
    );
    final qrCard = _TotalsCard(
      label: 'Static QR',
      value: vpa,
      totals: summary?.staticQr.firstOrNull,
      background: AppColors.brightGray,
      onPick: onPickVpa,
      emptyText: manager && ids.vpas.isEmpty ? 'No VPA assigned' : null,
    );
    // Only TIDs or only VPAs: one full-width card, totals side by side (Android mono layout).
    if (ids.isMono && !manager) {
      return ids.tids.isNotEmpty
          ? _TotalsCard(
              label: 'Terminal ID',
              value: tid,
              totals: summary?.tid.firstOrNull,
              background: AppColors.appTheme,
              onPick: onPickTid,
              wide: true,
            )
          : _TotalsCard(
              label: 'Static QR',
              value: vpa,
              totals: summary?.staticQr.firstOrNull,
              background: AppColors.brightGray,
              onPick: onPickVpa,
              wide: true,
            );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: tidCard),
          const SizedBox(width: 16),
          Expanded(child: qrCard),
        ],
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({
    required this.label,
    required this.value,
    required this.totals,
    required this.background,
    required this.onPick,
    this.wide = false,
    this.emptyText,
  });

  final String label;
  final String? value;
  final DaySummary? totals;
  final Color background;
  final ValueChanged<BuildContext> onPick;

  final bool wide;

  /// Shown in place of the field and totals.
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    Widget figure(String title, double amount, {bool end = false}) => Column(
      crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            title,
            maxLines: 1,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.black),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: AmountText(amount, size: 22),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        boxShadow: kElevationToShadow[4], // Android CardView elevation: clearly visible edges
      ),
      child: emptyText != null
          ? Center(
              child: Text(
                emptyText!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.sonicSilver),
              ),
            )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Builder gives the dropdown its anchor (the field itself).
          Builder(
            builder: (anchor) => _IdField(label: label, value: value, onTap: () => onPick(anchor)),
          ),
          const SizedBox(height: 20),
          if (wide)
            IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(child: figure('Today’s Total', totals?.todaySum ?? 0)),
                  const VerticalDivider(width: 24, thickness: 1, color: AppColors.lightRed),
                  Expanded(child: figure('Yesterday’s Total', totals?.yesterdaySum ?? 0, end: true)),
                ],
              ),
            )
          else ...[
            figure('Today’s Total', totals?.todaySum ?? 0),
            const SizedBox(height: 16),
            figure('Yesterday’s Total', totals?.yesterdaySum ?? 0),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- recent carousel

const _recentTitle = Text(
  'Recent Transactions',
  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.black),
);

class _RecentEmpty extends StatelessWidget {
  const _RecentEmpty({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          const Expanded(child: _recentTitle),
          IconButton(
            tooltip: 'View All Transactions',
            visualDensity: VisualDensity.compact,
            onPressed: onViewAll,
            icon: const Icon(Icons.arrow_forward, color: AppColors.appThemeDark),
          ),
        ],
      ),
      const NoRecords(topPadding: 24),
    ],
  );
}

class _RecentCarousel extends StatefulWidget {
  const _RecentCarousel({required this.rows, required this.onOpen, required this.onViewAll});

  final List<RecentTxn> rows;
  final ValueChanged<RecentTxn> onOpen;
  final VoidCallback onViewAll;

  @override
  State<_RecentCarousel> createState() => _RecentCarouselState();
}

class _RecentCarouselState extends State<_RecentCarousel> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(double cardWidth, int dir) => _scroll.animateTo(
    (_scroll.offset + dir * (cardWidth + 14) * 2).clamp(0, _scroll.position.maxScrollExtent),
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Android shows two and a half cards, the third peeking past the edge.
        final cardWidth = (c.maxWidth - 28) / 2.6;
        final atStart = !_scroll.hasClients || _scroll.offset <= 0;
        final atEnd = _scroll.hasClients && _scroll.offset >= _scroll.position.maxScrollExtent;
        Widget arrow(IconData icon, bool enabled, int dir) => IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: enabled ? () => _page(cardWidth, dir) : null,
          icon: Icon(icon, color: enabled ? AppColors.appThemeDark : AppColors.lightSilver),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: _recentTitle),
                arrow(Icons.chevron_left, !atStart, -1),
                arrow(Icons.chevron_right, !atEnd, 1),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 198,
              child: ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                itemCount: widget.rows.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) => SizedBox(
                  width: cardWidth,
                  child: i == widget.rows.length
                      ? _ViewAllCard(onTap: widget.onViewAll)
                      : _RecentCard(row: widget.rows[i], onTap: () => widget.onOpen(widget.rows[i])),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.row, required this.onTap});

  final RecentTxn row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (row.status) {
      TxnStatus.success => (Icons.check_circle, AppColors.laSalleGreen),
      TxnStatus.failed => (Icons.cancel, AppColors.bostonUniversityRed),
      _ => (Icons.info, AppColors.vividTangelo),
    };
    final pos = row.pos;
    final logo = pos == null || pos.mti.contains('100')
        ? const Icon(Icons.qr_code_2, size: 18, color: AppColors.onyx)
        : Image.asset(cardBrandAsset(pos.bin), fit: BoxFit.contain);

    return _CardShell(
      onTap: row.status == TxnStatus.failed ? null : onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          LogoBox(child: logo),
          const SizedBox(height: 10),
          Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.black),
          ),
          const SizedBox(height: 10),
          FittedBox(child: AmountText(row.value, size: 22, compact: true)),
          const SizedBox(height: 6),
          Text(row.time, style: const TextStyle(fontSize: 13, color: AppColors.onyx)),
          const SizedBox(height: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 6),
              Text(
                row.status.label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewAllCard extends StatelessWidget {
  const _ViewAllCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _CardShell(
    onTap: onTap,
    child: const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.arrow_forward, color: AppColors.appThemeDark),
        SizedBox(height: 8),
        Text(
          'View All\nTransactions',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.appThemeDark),
        ),
      ],
    ),
  );
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.white,
    elevation: 4,
    shadowColor: Colors.black,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(8), child: child),
    ),
  );
}

// ------------------------------------------------------------ quick links

class _QuickLinks extends StatelessWidget {
  const _QuickLinks({required this.onMyDevice});

  /// Null for a Manager, who does not get this link.
  final VoidCallback? onMyDevice;

  @override
  Widget build(BuildContext context) {
    // Current Android link set (the mockup's "My Settlement" / "Settlement Report" are disabled
    // in the shipping app; Risk Hold and My Device are live), in the mockup's card style.
    final links = <(IconData, String, VoidCallback)>[
      (Icons.compare_arrows, 'My Transaction', () => context.go(Routes.transactions)),
      (Icons.notifications_none, 'My Notification', () => context.push(Routes.notifications)),
      (Icons.insert_chart_outlined, 'My Report', () => context.go(Routes.reports)),
      (Icons.phone_in_talk_outlined, 'Support Center', () => context.go(Routes.support)),
      (Icons.error_outline, 'Risk Hold', () => context.push(Routes.riskHold)),
      if (onMyDevice case final open?) (Icons.point_of_sale, 'My Device', open),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: kElevationToShadow[3],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick Links',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.black),
          ),
          const SizedBox(height: 16),
          // Android: big grey icon tiles with the label split over two lines ("My\nTransaction").
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.8,
            children: [
              for (final (icon, label, onTap) in links)
                InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(10),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F3F6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, color: AppColors.appThemeDark, size: 24),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        label.replaceFirst(' ', '\n'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                          color: AppColors.black,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget block(double h) => Container(
      height: h,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: AppColors.shimmerPlaceholder, borderRadius: BorderRadius.circular(12)),
    );
    return Column(children: [block(180), block(140), block(100), block(220)]);
  }
}

// ---------------------------------------------------------- TID/VPA picker

class _IdField extends StatelessWidget {
  const _IdField({required this.label, required this.value, required this.onTap});

  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: const TextStyle(color: AppColors.appThemeDark, fontWeight: FontWeight.w700, fontSize: 13),
          isDense: true,
          filled: false,
          contentPadding: const EdgeInsets.fromLTRB(12, 16, 0, 16),
          suffixIcon: const Icon(Icons.arrow_drop_down, color: AppColors.onyx, size: 24),
          suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 24),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.sonicSilver),
          ),
        ),
        child: Text(
          value ?? '—',
          maxLines: 1,
          overflow: TextOverflow.clip,
          softWrap: false,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.black),
        ),
      ),
    );
  }
}

sealed class _PickResult {}

class _Selected extends _PickResult {
  _Selected(this.value);
  final String value;
}

class _AddRequested extends _PickResult {
  _AddRequested({required this.isVpa});
  final bool isVpa;
}

Future<_PickResult?> _showIdDropdown(
  BuildContext anchor, {
  required List<String> items,
  required String? selected,
  required bool isVpa,
  required bool canAdd,
}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return Navigator.of(anchor, rootNavigator: true).push(
    _DropdownRoute(
      anchor: rect,
      items: items,
      selected: selected,
      isVpa: isVpa,
      canAdd: canAdd,
      barrierLabel: MaterialLocalizations.of(anchor).modalBarrierDismissLabel,
    ),
  );
}

const _dropdownItemStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.onyx);

class _DropdownRoute extends PopupRoute<_PickResult> {
  _DropdownRoute({
    required this.anchor,
    required this.items,
    required this.selected,
    required this.isVpa,
    required this.canAdd,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<String> items;
  final String? selected;
  final bool isVpa;

  /// Only the Owner can add a TID / VPA.
  final bool canAdd;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  double _widthForItems(BuildContext context) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    // The theme style the Material below gives its text (this context is outside any Material).
    final style = Theme.of(context).textTheme.bodyMedium!.merge(_dropdownItemStyle);
    var longest = 0.0;
    for (final id in items) {
      painter
        ..text = TextSpan(text: id, style: style)
        ..layout();
      longest = max(longest, painter.width);
    }
    painter.dispose();
    // 72 = radio button + padding around the text
    return max(anchor.width, min(longest + 72, MediaQuery.sizeOf(context).width - 32));
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final media = MediaQuery.of(context);
    final top = anchor.bottom + 2;
    final maxHeight = media.size.height - media.padding.bottom - top - 8;
    final width = isVpa ? anchor.width : _widthForItems(context);
    final left = anchor.left.clamp(0.0, max(0.0, media.size.width - width - 16)).toDouble();
    return FadeTransition(
      opacity: animation,
      child: Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Material(
                color: AppColors.white,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.gainsboro, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: _DropdownList(items: items, selected: selected, isVpa: isVpa, canAdd: canAdd),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DropdownList extends StatelessWidget {
  const _DropdownList({required this.items, required this.selected, required this.isVpa, required this.canAdd});

  final List<String> items;
  final String? selected;
  final bool isVpa;
  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => Navigator.pop(context, _Selected(v!)),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                for (final id in items)
                  InkWell(
                    onTap: () => Navigator.pop(context, _Selected(id)),
                    child: SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Radio<String>(
                            value: id,
                            fillColor: WidgetStateProperty.resolveWith(
                              (s) =>
                                  s.contains(WidgetState.selected) ? AppColors.appThemeDark : AppColors.africanViolet,
                            ),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          Expanded(
                            child: Text(
                              id,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _dropdownItemStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (canAdd) const Divider(height: 1, thickness: 1.5, color: AppColors.gainsboro),
        if (canAdd)
          InkWell(
            onTap: () => Navigator.pop(context, _AddRequested(isVpa: isVpa)),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.add_box_outlined, color: AppColors.onyx, size: 26),
                  const SizedBox(width: 6),
                  Text(
                    isVpa ? 'Add VPA' : 'Add TID',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.onyx),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
