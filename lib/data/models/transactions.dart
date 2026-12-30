import 'json.dart';

class PosTransaction {
  const PosTransaction({
    required this.id,
    required this.mti,
    required this.txnType,
    required this.terminalId,
    required this.merchantId,
    required this.txnDate,
    required this.txnTime,
    required this.txnAmount,
    required this.txnResponseCode,
    this.responseReceivedTime,
    required this.rrNumber,
    required this.stan,
    required this.invoiceNumber,
    required this.bin,
    required this.batchNumber,
    required this.maskedCardNumber,
    required this.panEntryMode,
    required this.txnAdditionalAmount,
  });

  final int id;
  final String mti;
  final String txnType;
  final String terminalId;
  final String merchantId;
  final String txnDate;
  final String txnTime;
  final double txnAmount;
  final String txnResponseCode;
  final String? responseReceivedTime;
  final String rrNumber;
  final String stan;
  final String invoiceNumber;
  final String bin;
  final String batchNumber;
  final String maskedCardNumber;
  final String panEntryMode;
  final double txnAdditionalAmount;

  factory PosTransaction.fromJson(Json j) => PosTransaction(
    id: intOr(j, 'id'),
    mti: strOr(j, 'mti'),
    txnType: strOr(j, 'txnType'),
    terminalId: strOr(j, 'terminalId'),
    merchantId: strOr(j, 'merchantId'),
    txnDate: strOr(j, 'txnDate'),
    txnTime: strOr(j, 'txnTime'),
    txnAmount: dblOr(j, 'txnAmount'),
    txnResponseCode: strOr(j, 'txnResponseCode'),
    responseReceivedTime: str(j, 'responseReceivedTime'),
    rrNumber: strOr(j, 'rRNumber'),
    stan: strOr(j, 'stan'),
    invoiceNumber: strOr(j, 'invoiceNumber'),
    bin: strOr(j, 'bin'),
    batchNumber: strOr(j, 'batchNumber'),
    maskedCardNumber: strOr(j, 'maskedCardNumber'),
    panEntryMode: strOr(j, 'panEntryMode'),
    txnAdditionalAmount: dblOr(j, 'txnAdditionalAmount'),
  );

  TxnStatus get status {
    if (!mti.contains('100')) {
      if (mti.contains('200') && txnType.contains('02')) return TxnStatus.voided;
      if (mti.contains('400')) return TxnStatus.reversal;
      return txnResponseCode == '00' ? TxnStatus.success : TxnStatus.failed;
    }
    if (txnType != '38' && txnType != '48') {
      return txnResponseCode == '00' ? TxnStatus.success : TxnStatus.failed;
    }
    return TxnStatus.failed;
  }
}

enum TxnStatus {
  success('Success'),
  failed('Failed'),
  voided('Void'),
  reversal('Reversal');

  const TxnStatus(this.label);
  final String label;
}

class QrTransaction {
  const QrTransaction({
    required this.customerVpa,
    required this.creditVpa,
    required this.merchantId,
    required this.merchantChannelId,
    required this.merchantTransactionId,
    required this.transactionTimestamp,
    required this.transactionAmount,
    required this.gatewayTransactionId,
    required this.gatewayResponseCode,
    required this.gatewayResponseMessage,
    required this.rrn,
    required this.payerAcType,
    required this.purposeCode,
    required this.initMode,
    required this.createdAt,
  });

  final String customerVpa;
  final String creditVpa;
  final String merchantId;
  final String merchantChannelId;
  final String merchantTransactionId;
  final String transactionTimestamp;
  final String transactionAmount;
  final String gatewayTransactionId;
  final String gatewayResponseCode;
  final String gatewayResponseMessage;
  final String rrn;
  final String payerAcType;
  final String purposeCode;
  final String initMode;
  final String createdAt;

  TxnStatus get status => gatewayResponseCode == '00' ? TxnStatus.success : TxnStatus.failed;

  factory QrTransaction.fromJson(Json j) => QrTransaction(
    customerVpa: strOr(j, 'customerVpa'),
    creditVpa: strOr(j, 'creditVpa'),
    merchantId: strOr(j, 'merchantId'),
    merchantChannelId: strOr(j, 'merchantChannelId'),
    merchantTransactionId: strOr(j, 'merchantTransactionId'),
    transactionTimestamp: strOr(j, 'transactionTimestamp'),
    transactionAmount: strOr(j, 'transactionAmount'),
    gatewayTransactionId: strOr(j, 'gatewayTransactionId'),
    gatewayResponseCode: strOr(j, 'gatewayResponseCode'),
    gatewayResponseMessage: strOr(j, 'gatewayResponseMessage'),
    rrn: strOr(j, 'rrn'),
    payerAcType: strOr(j, 'payeractype'),
    purposeCode: strOr(j, 'purposeCode'),
    initMode: strOr(j, 'initMode'),
    createdAt: strOr(j, 'createdAt'),
  );
}

class DaySummary {
  const DaySummary({
    required this.todaySum,
    required this.todayCount,
    required this.yesterdaySum,
    required this.yesterdayCount,
  });
  final double todaySum;
  final int todayCount;
  final double yesterdaySum;
  final int yesterdayCount;

  factory DaySummary.fromJson(Json j) => DaySummary(
    todaySum: dblOr(j, 'todaySum'),
    todayCount: intOr(j, 'todayCount'),
    yesterdaySum: dblOr(j, 'yesterdaySum'),
    yesterdayCount: intOr(j, 'yesterdayCount'),
  );
}

class TransactionSummary {
  const TransactionSummary({
    required this.lastFiveQr,
    required this.lastFivePos,
    required this.tid,
    required this.staticQr,
  });

  final List<QrTransaction> lastFiveQr;
  final List<PosTransaction> lastFivePos;
  final List<DaySummary> tid;
  final List<DaySummary> staticQr;

  factory TransactionSummary.fromJson(Json j) => TransactionSummary(
    lastFiveQr: listOf(j['lastFiveTxnAmountForQr'], QrTransaction.fromJson),
    lastFivePos: listOf(j['lastFiveTxnAmount'], PosTransaction.fromJson),
    tid: listOf(j['tid'], DaySummary.fromJson),
    staticQr: listOf(j['staticQR'], DaySummary.fromJson),
  );
}

class PosTotal {
  const PosTotal({required this.amount, required this.flag});
  final double amount;
  final bool flag;
  factory PosTotal.fromJson(Json j) => PosTotal(amount: dblOr(j, 'amount'), flag: boolOr(j, 'flag'));
}

class ChargeSlip {
  const ChargeSlip(this.raw);
  final Json raw;

  String get batchNumber => strOr(raw, 'batch_NUMBER');
  String get invoiceNumber => strOr(raw, 'invoice_NUMBER');
  String get authCode => strOr(raw, 'auth_CODE');
  String? get pinVerification => str(raw, 'pin_VERIFICATION');
  String get applicationId => strOr(raw, 'application_ID');
  String get applicationName => strOr(raw, 'application_NAME');
  String get cardHolderName => strOr(raw, 'card_HOLDER_NAME');
  String get rrn => strOr(raw, 'rrn');
  String get mode => strOr(raw, 'mode');
  String get txnCertificate => strOr(raw, 'txn_CERTIFICATE');
  String get bankLogoId => strOr(raw, 'bank_LOGO_ID');
  String get tvr => strOr(raw, 'tvr');
  String get tsi => strOr(raw, 'tsi');
  String get cardMasked => strOr(raw, 'card_MASKED');
  String get txnAmountSale => strOr(raw, 'txn_AMOUNT_SALE');
  String? get txnAmountTip => str(raw, 'txn_AMOUNT_TIP');
  String get txnAmountTotal => strOr(raw, 'txn_AMOUNT_TOTAL');
  String? get receiptFooter1 => str(raw, 'receipt_FOOTER1');
  String get mobileNumber => strOr(raw, 'mobile_NUMBER');
  String get merchantName => strOr(raw, 'merchant_NAME');
  String get location => strOr(raw, 'location');
  String get txnDate => strOr(raw, 'txn_DATE');
  String get txnTime => strOr(raw, 'txn_TIME');
  String get mid => strOr(raw, 'mid');
  String get tid => strOr(raw, 'tid');
  String get txnType => strOr(raw, 'txn_TYPE');
  String get cardType => strOr(raw, 'card_TYPE');
  String get receiptHeader1 => strOr(raw, 'receipt_HEADER1');

  factory ChargeSlip.fromJson(Json j) => ChargeSlip(j);
}
