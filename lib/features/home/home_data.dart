import '../../core/utils/formatters.dart';
import '../../data/models/auth_profile.dart';
import '../../data/models/transactions.dart';
import '../../data/user_session.dart';

class RecentTxn {
  const RecentTxn({
    required this.title,
    required this.amount,
    required this.value,
    required this.time,
    required this.status,
    required this.sortKey,
    this.pos,
    this.qr,
  });

  final String title;
  final String amount;

  final double value;
  final String time;
  final TxnStatus status;

  final DateTime? sortKey;
  final PosTransaction? pos;
  final QrTransaction? qr;

  bool get isQr => qr != null;
}

List<RecentTxn> buildRecent(TransactionSummary s) {
  final rows = <RecentTxn>[
    for (final p in s.lastFivePos)
      RecentTxn(
        title: p.terminalId,
        // A void shows the additional amount, everything else the txn amount.
        amount: formatAmountKM(p.status == TxnStatus.voided ? p.txnAdditionalAmount : p.txnAmount),
        value: p.status == TxnStatus.voided ? p.txnAdditionalAmount : p.txnAmount,
        time: time24To12(p.txnTime),
        status: p.status,
        sortKey: parseTxnTimestamp(p.responseReceivedTime ?? ''),
        pos: p,
      ),
    for (final q in s.lastFiveQr)
      () {
        final at = parseTxnTimestamp(q.transactionTimestamp);
        return RecentTxn(
          title: q.customerVpa,
          amount: formatAmountKM(double.tryParse(q.transactionAmount) ?? 0),
          value: double.tryParse(q.transactionAmount) ?? 0,
          time: at == null ? '' : formatIstTime(at),
          status: switch (q.gatewayResponseCode) {
            '00' => TxnStatus.success,
            '02' => TxnStatus.voided,
            _ => TxnStatus.failed,
          },
          sortKey: at,
          qr: q,
        );
      }(),
  ];
  // Android sorts the raw strings, which mis-orders mixed formats; sort real instants instead.
  rows.sort((a, b) {
    if (a.sortKey == null) return 1;
    if (b.sortKey == null) return -1;
    return b.sortKey!.compareTo(a.sortKey!);
  });
  return rows;
}

class MerchantIds {
  const MerchantIds(this.tids, this.vpas);

  /// Shown wherever a Manager has nothing to see.
  static const nothingAssigned = 'No Terminal ID / VPA assigned. Please contact the merchant owner.';

  /// The IDs the logged-in user may see; falls back to the saved ones until the profile loads.
  factory MerchantIds.ofSession(UserSession s) => MerchantIds(s.tids, s.vpas);

  factory MerchantIds.of(ProfileData? p) => MerchantIds(
    [
      for (final t in p?.tidList ?? const <TidData>[])
        if (t.tid.isNotEmpty) t.tid,
    ],
    [
      for (final v in p?.vpaList ?? const <VpaData>[])
        if (v.vpa.isNotEmpty) v.vpa,
    ],
  );

  final List<String> tids;
  final List<String> vpas;

  bool get isMono => !(tids.isNotEmpty && vpas.isNotEmpty);
}
