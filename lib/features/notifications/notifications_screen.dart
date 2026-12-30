import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/reports_support.dart';
import '../../data/models/requests.dart';
import '../reports/report_download.dart';
import '../transactions/paged_txn_list.dart';
import 'risk_notification_list.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  static const _paths = ['RiskHold', 'Settlement'];
  // Bumped to force a reload of a tab after delete / clear.
  final _versions = [0, 0];

  Future<void> _clearAll(int tab) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('Clear all notifications?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear All')),
        ],
      ),
    );
    if (ok != true) return;
    // Android sends an empty id list, which the server treats as "all in this category".
    final r = await ref.read(vyapaarApiProvider).clearNotifications(_paths[tab], const NotificationDeleteRequest([]));
    if (!mounted) return;
    if (r case ApiFailure(:final message)) return AppToast.error(message);
    setState(() => _versions[tab]++);
  }

  Future<void> _delete(int tab, AppNotification n) async {
    final r = await ref.read(vyapaarApiProvider).deleteNotification('${n.id}');
    if (!mounted) return;
    switch (r) {
      case ApiSuccess(:final data):
        AppToast.success(data.message ?? '');
        setState(() => _versions[tab]++);
      case ApiFailure(:final message):
        AppToast.error(message);
    }
  }

  void _openSettlement(AppNotification n) {
    final url = n.payload.settlementUrl;
    if (url.isEmpty) return AppToast.error('Settlement URL Not Found');
    downloadReport(
      context,
      ref,
      url,
      pdf: url.contains('.pdf'),
      prompt: url.contains('.pdf')
          ? 'Do you want to open the PDF file now?'
          : 'Do you want to open the Settlement file now?',
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: AppColors.white,
          // Android: logo bar (no bell here), "‹ Notifications", then the tabs with "Clear All"
          // after a divider on the same row.
          appBar: AppBar(
            toolbarHeight: 60,
            backgroundColor: AppColors.white,
            surfaceTintColor: AppColors.white,
            elevation: 1,
            shadowColor: const Color(0x22000000),
            automaticallyImplyLeading: false,
            titleSpacing: 16,
            title: Image.asset('assets/images/ic_logo.png', height: 34),
          ),
          body: SubPage(
            title: 'Notifications',
            background: AppColors.white,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: TabBar(
                          labelColor: AppColors.appThemeDark,
                          unselectedLabelColor: AppColors.sonicSilver,
                          indicatorColor: AppColors.appThemeDark,
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: AppColors.gainsboro,
                          dividerHeight: 2,
                          labelPadding: EdgeInsets.zero,
                          labelStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 15, fontWeight: FontWeight.w700),
                          unselectedLabelStyle: TextStyle(
                            fontFamily: 'Montserrat',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                          tabs: [
                            Tab(text: 'Risk Hold'),
                            Tab(text: 'Settlement'),
                          ],
                        ),
                      ),
                      // Clear All isn't supported on the Risk Hold tab yet (Android hides it there).
                      AnimatedBuilder(
                        animation: DefaultTabController.of(context),
                        builder: (context, _) {
                          final tabs = DefaultTabController.of(context);
                          return Visibility(
                            visible: tabs.index != 0,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: Row(
                              children: [
                                Container(width: 2, height: 32, color: AppColors.gainsboro),
                                DecoratedBox(
                                  decoration: const BoxDecoration(
                                    border: Border(bottom: BorderSide(color: AppColors.gainsboro, width: 2)),
                                  ),
                                  child: TextButton(
                                    onPressed: () => _clearAll(tabs.index),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.appThemeDark,
                                      minimumSize: const Size(0, 46),
                                      padding: const EdgeInsets.only(left: 22, right: 4),
                                    ),
                                    child: const Text(
                                      'Clear All',
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      // Risk Hold: the risk server's notifications (Android RiskNotificationListFragment).
                      const RiskNotificationList(),
                      PagedTxnList<AppNotification>(
                        query: _versions[1],
                        dateHeaders: false,
                        loadPage: (page) => ref
                            .read(vyapaarApiProvider)
                            .notifications(path: _paths[1], page: page, sort: 'notificationDate,desc', size: 50),
                        dateOf: (n) => DateTime.fromMillisecondsSinceEpoch(n.date, isUtc: true),
                        tileOf: (n) => _NotificationTile(
                          n: n,
                          showDate: true,
                          onTap: () => _openSettlement(n),
                          onDelete: () => _delete(1, n),
                        ),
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

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.n, required this.showDate, required this.onDelete, this.onTap});

  final AppNotification n;
  final bool showDate;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Settlement titles are prefixed "dd/MM/yyyy - " (notificationDate is epoch millis).
    final date = DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(n.date));
    return ListTile(
      onTap: onTap,
      title: Text(
        showDate ? '$date - ${n.title}' : n.title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(n.reason, style: const TextStyle(fontSize: 12, color: AppColors.sonicSilver)),
      trailing: IconButton(tooltip: 'Delete', icon: const Icon(Icons.close, size: 18), onPressed: onDelete),
    );
  }
}
