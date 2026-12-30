class PosDetailArgs {
  const PosDetailArgs({required this.tid, required this.rrn, required this.status, required this.txnType});

  final String tid;
  final String rrn;
  final String status;
  final String txnType;
}

class StaticQrDetailArgs {
  const StaticQrDetailArgs({
    required this.dateAndTime,
    required this.transactionId,
    required this.amount,
    required this.creditVpa,
    required this.customerVpa,
    required this.rrn,
  });

  final String dateAndTime;
  final String transactionId;
  final String amount;
  final String creditVpa;
  final String customerVpa;
  final String rrn;
}
