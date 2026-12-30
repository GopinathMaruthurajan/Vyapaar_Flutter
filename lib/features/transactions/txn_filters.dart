import '../../data/models/requests.dart';

enum DatePreset { thisMonth, last30Days, custom }

int epochSec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

int startOfDaySec(DateTime d) => epochSec(DateTime(d.year, d.month, d.day));
int endOfDaySec(DateTime d) => epochSec(DateTime(d.year, d.month, d.day, 23, 59, 59, 999));

class DateFilter {
  const DateFilter({this.preset, this.from, this.to});

  final DatePreset? preset;
  final DateTime? from;
  final DateTime? to;

  bool get hasDates => from != null && to != null;

  static DateFilter fromPreset(DatePreset p, {DateTime? now, DateTime? from, DateTime? to}) {
    final n = now ?? DateTime.now();
    return switch (p) {
      DatePreset.thisMonth => DateFilter(preset: p, from: DateTime(n.year, n.month), to: n),
      DatePreset.last30Days => DateFilter(preset: p, from: n.subtract(const Duration(days: 30)), to: n),
      DatePreset.custom => DateFilter(preset: p, from: from, to: to),
    };
  }

  (int, int) rangeOrToday([DateTime? now]) {
    final n = now ?? DateTime.now();
    return hasDates ? (startOfDaySec(from!), endOfDaySec(to!)) : (startOfDaySec(n), endOfDaySec(n));
  }
}

class PosFilter {
  const PosFilter({
    this.success = false,
    this.failed = false,
    this.card = false,
    this.voided = false,
    this.upi = false,
    this.date = const DateFilter(),
  });

  final bool success;
  final bool failed;
  final bool card;
  final bool voided;
  final bool upi;
  final DateFilter date;

  static const none = PosFilter();

  int get txnStatus => (success ? 1 : 0) + (failed ? 2 : 0);

  List<String> get txnTypes => [
    if (card) '00',
    if (voided) '02',
    if (upi)
      ...switch ((success, failed)) {
        (true, false) => ['37', '39'],
        (false, true) => ['38', '48'],
        _ => ['37', '39', '38', '48'],
      },
  ];

  bool get hasStatus => txnStatus != 0;
  bool get hasTypes => txnTypes.isNotEmpty;
  bool get hasDates => date.hasDates;

  int get filterCode {
    final parts = [hasStatus, hasTypes, hasDates].where((b) => b).length;
    if (parts == 0) return 0;
    if (parts > 1) return 4;
    return hasStatus ? 1 : (hasTypes ? 2 : 3);
  }

  int get count =>
      (success ? 1 : 0) + (failed ? 1 : 0) + (card ? 1 : 0) + (voided ? 1 : 0) + (upi ? 1 : 0) + (hasDates ? 1 : 0);

  TransactionRequest get listBody =>
      TransactionRequest(txnStatus: txnStatus, txnType: txnTypes, dateRange: hasDates ? 3 : 0);

  TransactionRequest get rangeBody => TransactionRequest(txnStatus: txnStatus, txnType: txnTypes, dateRange: 3);

  int get rangeFilterCode => hasDates ? filterCode : 3;
}
