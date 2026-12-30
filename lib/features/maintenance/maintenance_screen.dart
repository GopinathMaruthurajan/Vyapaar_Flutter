import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/models/auth_profile.dart';

class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key, this.initial});

  final MaintenanceData? initial;

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  late MaintenanceData? _data = widget.initial;
  late final AppLifecycleListener _lifecycle;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    PackageInfo.fromPlatform().then((p) => mounted ? setState(() => _version = p.version) : null);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final result = await ref.read(vyapaarApiProvider).maintenanceStatus();
    if (!mounted) return;
    if (result case ApiSuccess(data: final d?) when d.isActive == true) {
      setState(() => _data = d);
    } else {
      context.go(Routes.splash); // maintenance over (or check failed) → restart flow
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    // startDate / endDate are epoch seconds as strings.
    DateTime? at(String? s) {
      final secs = int.tryParse(s ?? '');
      return secs == null ? null : DateTime.fromMillisecondsSinceEpoch(secs * 1000);
    }

    final start = at(d?.startDate);
    final end = at(d?.endDate);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.isabelline,
        appBar: AppBar(automaticallyImplyLeading: false, title: Image.asset('assets/images/ic_logo.png', height: 32)),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(24)),
                child: const Icon(Icons.build_circle_outlined, size: 60, color: Color(0xFF59186A)),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              d?.title ?? 'Scheduled Maintenance',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF59186A)),
            ),
            const SizedBox(height: 8),
            Text(
              d?.subtitle ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF7A869A)),
            ),
            const SizedBox(height: 20),
            _WindowCard(start: start, end: end, duration: d?.difference ?? ''),
            if (d != null && d.expectedIssues.isNotEmpty) ...[
              const SizedBox(height: 16),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'What to Expect',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF183651)),
                    ),
                    const SizedBox(height: 8),
                    for (final issue in d.expectedIssues)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  ', style: TextStyle(color: Color(0xFFE96A24))),
                            Expanded(child: Text(issue, style: const TextStyle(fontSize: 12))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            _Card(
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 4, color: const Color(0xFFE96A24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Need help?',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFE96A24)),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Reach our support team at',
                            style: TextStyle(fontSize: 12, color: Color(0xFF3D4A5C)),
                          ),
                          Text(
                            d?.supportEmail ?? 'support@bijlipay.co.in',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF59186A)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Version $_version · Powered by Bijlipay',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Color(0xFFA0A5AF)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(12)),
    child: child,
  );
}

class _WindowCard extends StatelessWidget {
  const _WindowCard({required this.start, required this.end, required this.duration});

  final DateTime? start;
  final DateTime? end;
  final String duration;

  @override
  Widget build(BuildContext context) {
    Widget point(DateTime? t) {
      String f(String p) => t == null ? '--' : DateFormat(p).format(t);
      return Column(
        children: [
          Text(
            f('dd'),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.white),
          ),
          Text(
            f('MMMM'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.white),
          ),
          Text(f('hh:mm a'), style: const TextStyle(fontSize: 10, color: AppColors.tropicalViolet)),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: const Color(0xFF59186A), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          const Text(
            'Maintenance Window',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.tropicalViolet),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              point(start),
              Container(width: 32, height: 2, color: const Color(0xFFE96A24)),
              point(end),
            ],
          ),
          const SizedBox(height: 12),
          Text(duration, style: const TextStyle(fontSize: 11, color: AppColors.tropicalViolet)),
        ],
      ),
    );
  }
}
