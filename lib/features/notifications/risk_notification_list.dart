import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_models.dart';
import '../risk_hold/risk_hold_screen.dart';
import '../transactions/txn_widgets.dart';

class RiskNotificationList extends ConsumerStatefulWidget {
  const RiskNotificationList({super.key});

  @override
  ConsumerState<RiskNotificationList> createState() => _RiskNotificationListState();
}

class _RiskNotificationListState extends ConsumerState<RiskNotificationList>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  static const _pageSize = 50;

  final _scroll = ScrollController();
  final _items = <RiskNotificationItem>[];
  int _nextPage = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _loaded = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadNext();
    });
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  RiskApi get _api => ref.read(riskApiProvider);

  Future<void> _refresh() async {
    _nextPage = 0;
    _hasMore = true;
    await _loadNext();
  }

  Future<void> _loadNext() async {
    if (_loading || !_hasMore) return;
    final page = _nextPage;
    setState(() => _loading = true);
    final r = await _api.notifications(page: page, size: _pageSize);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loaded = true;
      switch (r) {
        case RiskSuccess(:final data):
          if (page == 0) _items.clear();
          _items.addAll(data.items);
          final size = data.size ?? _pageSize;
          _hasMore = data.items.isNotEmpty && (page + 1) * size < (data.totalElements ?? 0);
          _nextPage = page + 1;
        case RiskEmpty():
          _hasMore = false;
          if (page == 0) _items.clear();
        case RiskError(:final message):
          if (page == 0) _items.clear();
          AppToast.error(message);
      }
    });
  }

  Future<void> _open(RiskNotificationItem item) async {
    final caseId = item.caseId;
    if (caseId == null || caseId.isEmpty) return;
    // Fire-and-forget: marks the notification read on the server; show it read right away.
    _api.activity(
      RiskActivityEvent.notificationClicked,
      RiskActivitySource.notifications,
      caseId: caseId,
      notificationId: item.notificationId,
    );
    final i = _items.indexWhere((n) => n.notificationId == item.notificationId);
    if (i >= 0 && !_items[i].read) setState(() => _items[i] = _items[i].asRead());
    await openRiskCase(context, caseId: caseId, source: RiskActivitySource.notifications);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      color: AppColors.appThemeDark,
      onRefresh: _refresh,
      child: !_loaded
          ? ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
                ),
              ],
            )
          : _items.isEmpty
          ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [NoRecords()])
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: _items.length + (_loading ? 1 : 0),
              itemBuilder: (_, i) => i == _items.length
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
                    )
                  : _RiskNotificationTile(item: _items[i], onOpen: () => _open(_items[i])),
            ),
    );
  }
}

class _RiskNotificationTile extends StatelessWidget {
  const _RiskNotificationTile({required this.item, required this.onOpen});

  final RiskNotificationItem item;
  final VoidCallback onOpen;

  static String _date(String? raw) {
    final d = riskDate(raw);
    return d == null ? (raw ?? '') : DateFormat('dd MMM yyyy, hh:mm a').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final canOpen = (item.caseId ?? '').isNotEmpty;
    final unread = !item.read;
    return InkWell(
      onTap: canOpen ? onOpen : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: unread ? AppColors.appThemeDark : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title ?? '',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                          color: AppColors.onyx,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.message ?? '',
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onyx,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _date(item.createdOn),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
                      ),
                      if (canOpen) ...[
                        const SizedBox(height: 8),
                        Material(
                          color: AppColors.appThemeDark,
                          borderRadius: BorderRadius.circular(6),
                          child: InkWell(
                            onTap: onOpen,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              child: Text(
                                (item.ctaLabel ?? '').isNotEmpty ? item.ctaLabel! : 'View Risk',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.gainsboro),
          ],
        ),
      ),
    );
  }
}
