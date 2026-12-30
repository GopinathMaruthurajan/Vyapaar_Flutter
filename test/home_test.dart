import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/core/utils/formatters.dart';
import 'package:vyapaar/data/models/auth_profile.dart';
import 'package:vyapaar/data/models/transactions.dart';
import 'package:vyapaar/features/home/home_data.dart';
import 'package:vyapaar/features/scanner/qr_scanner_screen.dart';

void main() {
  group('formatters (Android Utils / DateTimeUtils)', () {
    test('amounts', () {
      expect(formatAmount(1234.5), '₹ 1234.50');
      expect(formatAmountKM(999), '₹999.00');
      expect(formatAmountKM(1500), '₹1.50 K');
      expect(formatAmountKM(2500000), '₹2.50 M');
    });

    test('masks', () {
      expect(maskAccountNumber('123456789012'), '*********012');
      expect(maskMobileForProfile('9876543210'), '9********10');
      expect(maskEmail('john.doe@x.com'), 'jo******@x.com');
      expect(maskEmail('ab@x.com'), 'ab@x.com');
    });

    test('24h → 12h, with and without colons', () {
      expect(time24To12('143005'), '02:30 PM');
      expect(time24To12('14:30:05', withSeconds: true), '02:30:05 PM');
      expect(time24To12('garbage'), 'garbage');
    });

    test('timestamps: ISO, dotted offset, display form → same instant', () {
      final iso = parseTxnTimestamp('2024-05-01T10:15:00+05:30')!;
      final dotted = parseTxnTimestamp('2024-05-01T10:15:00+05.30')!;
      final display = parseTxnTimestamp('01 May 2024 10.15 AM')!;
      expect(dotted, iso);
      expect(display, iso);
      expect(formatIstTime(iso), '10:15 AM');
      expect(formatIstDate(iso), '01-05-2024');
      expect(parseTxnTimestamp(''), isNull);
      expect(parseTxnTimestamp('nope'), isNull);
    });
  });

  group('buildRecent', () {
    final summary = TransactionSummary.fromJson({
      'lastFiveTxnAmount': [
        // 10:00 IST sale
        {
          'terminalId': 'T1', 'mti': '0200', 'txnType': '00', 'txnResponseCode': '00',
          'txnAmount': '1500', 'txnTime': '100000', 'responseReceivedTime': '01 May 2024 10.00 AM',
        },
        // 11:00 IST void — shows the additional amount
        {
          'terminalId': 'T1', 'mti': '0200', 'txnType': '02', 'txnResponseCode': '00',
          'txnAmount': '1500', 'txnAdditionalAmount': '20', 'txnTime': '110000',
          'responseReceivedTime': '01 May 2024 11.00 AM',
        },
      ],
      'lastFiveTxnAmountForQr': [
        // 10:30 IST QR, dotted offset
        {
          'customerVpa': 'cust@upi', 'transactionAmount': '50', 'gatewayResponseCode': '00',
          'transactionTimestamp': '2024-05-01T10:30:00+05.30',
        },
      ],
    });

    test('merges POS + QR newest first', () {
      final rows = buildRecent(summary);
      expect(rows.map((r) => r.title), ['T1', 'cust@upi', 'T1']);
      expect(rows.map((r) => r.time), ['11:00 AM', '10:30 AM', '10:00 AM']);
    });

    test('void uses additional amount and Void status', () {
      final v = buildRecent(summary).first;
      expect(v.status, TxnStatus.voided);
      expect(v.amount, '₹20.00');
    });

    test('QR row is tagged as QR with its own status', () {
      final q = buildRecent(summary)[1];
      expect(q.isQr, isTrue);
      expect(q.status, TxnStatus.success);
    });
  });

  group('MerchantIds.isMono', () {
    ProfileData profile({List<String> tids = const [], List<String> vpas = const []}) => ProfileData.fromJson({
          'tidList': [for (final t in tids) {'tid': t, 'mid': 'M'}],
          'vpaList': [for (final v in vpas) {'vpa': v}],
        });

    test('both kinds → not mono', () {
      expect(MerchantIds.of(profile(tids: ['T1'], vpas: ['a@b'])).isMono, isFalse);
    });
    test('only one kind → mono', () {
      expect(MerchantIds.of(profile(tids: ['T1'])).isMono, isTrue);
      expect(MerchantIds.of(profile(vpas: ['a@b'])).isMono, isTrue);
    });
  });

  group('vpaFromQr', () {
    test('UPI payload', () => expect(vpaFromQr('upi://pay?pa=shop@axis&pn=Shop&cu=INR'), 'shop@axis'));
    test('Android fallback rule', () => expect(vpaFromQr('x=shop@axis&y=1'), 'shop@axis'));
    test('no value', () => expect(vpaFromQr('plain text'), isNull));
  });
}
