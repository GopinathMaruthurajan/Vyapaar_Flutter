import 'package:intl/intl.dart';

import 'risk_models.dart';

enum RiskQueue {
  yetToAction('YET_TO_ACTION', 'Yet to be actioned'),
  pendingWithBijlipay('PENDING_WITH_BIJLIPAY', 'Pending with Bijlipay');

  const RiskQueue(this.code, this.label);
  final String code;
  final String label;
}

enum RiskDateRange {
  today('Today'),
  last7('Last 7 Days'),
  last30('Last 30 Days'),
  custom('Choose Date');

  const RiskDateRange(this.label);
  final String label;
}

class RiskCaseFilter {
  const RiskCaseFilter({this.queues = const {}, this.dateRange, this.customFrom, this.customTo});

  final Set<RiskQueue> queues;
  final RiskDateRange? dateRange;
  final DateTime? customFrom;
  final DateTime? customTo;

  static const none = RiskCaseFilter();

  String? get queue => queues.length == 1 ? queues.single.code : null;

  int get count => (queues.isNotEmpty ? 1 : 0) + (dateRange != null ? 1 : 0);

  static final _fmt = DateFormat('yyyy-MM-dd');

  String? fromDate([DateTime? now]) {
    final n = now ?? DateTime.now();
    return switch (dateRange) {
      RiskDateRange.today => _fmt.format(n),
      RiskDateRange.last7 => _fmt.format(n.subtract(const Duration(days: 6))),
      RiskDateRange.last30 => _fmt.format(n.subtract(const Duration(days: 29))),
      RiskDateRange.custom => customFrom == null ? null : _fmt.format(customFrom!),
      null => null,
    };
  }

  String? toDate([DateTime? now]) => switch (dateRange) {
    RiskDateRange.custom => customTo == null ? null : _fmt.format(customTo!),
    null => null,
    _ => _fmt.format(now ?? DateTime.now()),
  };

  @override
  bool operator ==(Object other) =>
      other is RiskCaseFilter &&
      other.queues.length == queues.length &&
      other.queues.containsAll(queues) &&
      other.dateRange == dateRange &&
      other.customFrom == customFrom &&
      other.customTo == customTo;

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(queues), dateRange, customFrom, customTo);
}

List<RiskCaseGroup> mergeRiskGroups(Iterable<RiskCaseGroup> groups) {
  final byDate = <String, RiskCaseGroup>{};
  for (final g in groups) {
    final key = g.date ?? '';
    final prev = byDate[key];
    byDate[key] = prev == null
        ? g
        : RiskCaseGroup(label: prev.label ?? g.label, date: prev.date, cases: [...prev.cases, ...g.cases]);
  }
  final merged = byDate.values.toList()
    ..sort((a, b) {
      final da = DateTime.tryParse(a.date ?? '');
      final db = DateTime.tryParse(b.date ?? '');
      if (da == null || db == null) return da == null ? (db == null ? 0 : 1) : -1;
      return db.compareTo(da);
    });
  return merged;
}
