import 'package:flutter/material.dart' hide Page;
import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/core/network/api_result.dart';
import 'package:vyapaar/core/utils/bank_logos.dart';
import 'package:vyapaar/core/utils/formatters.dart';
import 'package:vyapaar/data/models/common.dart';
import 'package:vyapaar/features/transactions/charge_slip_screen.dart';
import 'package:vyapaar/features/transactions/paged_txn_list.dart';
import 'package:vyapaar/features/transactions/txn_filters.dart';
import 'package:vyapaar/features/transactions/txn_widgets.dart';

void main() {
  group('PosFilter (Android determineFilter / FilterDialog)', () {
    test('none → plain endpoint', () {
      expect(PosFilter.none.filterCode, 0);
      expect(PosFilter.none.count, 0);
      expect(PosFilter.none.listBody.dateRange, 0);
    });

    test('single-dimension codes', () {
      expect(const PosFilter(success: true).filterCode, 1);
      expect(const PosFilter(card: true).filterCode, 2);
      final dated = PosFilter(date: DateFilter.fromPreset(DatePreset.last30Days));
      expect(dated.filterCode, 3);
      expect(dated.listBody.dateRange, 3);
    });

    test('combination → 4', () {
      expect(const PosFilter(failed: true, voided: true).filterCode, 4);
    });

    test('status codes', () {
      expect(const PosFilter(success: true).txnStatus, 1);
      expect(const PosFilter(failed: true).txnStatus, 2);
      expect(const PosFilter(success: true, failed: true).txnStatus, 3);
    });

    test('UPI codes depend on status', () {
      expect(const PosFilter(upi: true, success: true).txnTypes, ['37', '39']);
      expect(const PosFilter(upi: true, failed: true).txnTypes, ['38', '48']);
      expect(const PosFilter(upi: true).txnTypes, ['37', '39', '38', '48']);
      expect(const PosFilter(card: true, voided: true).txnTypes, ['00', '02']);
    });

    test('totals use filter 3 + today when no dates', () {
      const f = PosFilter(success: true);
      expect(f.rangeFilterCode, 3);
      expect(f.rangeBody.dateRange, 3);
      final now = DateTime(2024, 5, 10, 15);
      final (from, to) = f.date.rangeOrToday(now);
      expect(from, epochSec(DateTime(2024, 5, 10)));
      expect(to, epochSec(DateTime(2024, 5, 10, 23, 59, 59, 999)));
    });

    test('this-month preset', () {
      final d = DateFilter.fromPreset(DatePreset.thisMonth, now: DateTime(2024, 5, 10));
      expect(d.from, DateTime(2024, 5));
      expect(d.to, DateTime(2024, 5, 10));
    });
  });

  group('charge slip', () {
    test('API type mapping', () {
      expect(chargeSlipType('00'), ('SALE', false, false));
      expect(chargeSlipType('02'), ('Void', false, true));
      expect(chargeSlipType('48'), ('UPI QR Payment', true, false));
      expect(chargeSlipType('20'), ('SALE', false, false));
    });

    test('field formatting', () {
      expect(minorUnitsToAmount('000000010300'), '103.00');
      expect(minorUnitsToAmount('0'), '0.00');
      expect(slipDate('05/31/2024'), '31/05/2024');
      expect(groupCardNumber('4111XXXXXXXX1111'), '4111 XXXX XXXX 1111');
      expect(formatIndianCurrency(123456), '₹ 1,23,456.00');
    });

    test('bank logos', () {
      expect(bankLogoAsset('axis bank'), 'assets/banks/print_axb.jpg');
      expect(bankLogoAsset('SBI'), 'assets/banks/print_sbi.bmp');
      expect(bankLogoAsset('EQB'), 'assets/banks/print_equ.bmp');
      expect(bankLogoAsset('WOW'), 'assets/banks/print_wowpe.png');
      expect(bankLogoAsset('XYZ'), isNull);
    });
  });

  group('list helpers', () {
    test('card brand by BIN', () {
      expect(cardBrandAsset('411111'), 'assets/images/ic_visa.png');
      expect(cardBrandAsset('5500'), 'assets/images/ic_mastercard.png');
      expect(cardBrandAsset('652150'), 'assets/images/ic_rupay.png');
      expect(cardBrandAsset(''), 'assets/images/ic_card_default.png');
      expect(cardBrandAsset('null'), 'assets/images/ic_card_default.png');
    });

    test('date headers compare the full date (Android compared only the day)', () {
      final now = DateTime(2024, 5, 10, 12);
      expect(dateHeaderLabel(DateTime(2024, 5, 10, 1), now), 'Today');
      expect(dateHeaderLabel(DateTime(2024, 5, 9, 23), now), 'Yesterday');
      expect(dateHeaderLabel(DateTime(2024, 4, 10), now), '10-04-2024');
    });
  });

  testWidgets('PagedTxnList loads pages until `last`, with date headers', (tester) async {
    final requested = <int>[];
    Future<ApiResult<Page<DateTime>>> load(int page) async {
      requested.add(page);
      final base = DateTime.utc(2024, 5, 10 - page, 6);
      return ApiSuccess(Page(
        content: List.generate(20, (i) => base.subtract(Duration(minutes: i))),
        totalElements: 40,
        totalPages: 2,
        number: page,
        size: 20,
        first: page == 1,
        last: page == 2,
        empty: false,
      ));
    }

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PagedTxnList<DateTime>(
          query: 'q',
          loadPage: load,
          dateOf: (d) => d,
          tileOf: (d) => SizedBox(height: 60, child: Text('$d')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(requested, [1]);
    expect(find.text('09-05-2024'), findsOneWidget, reason: 'first page gets a date header');

    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
    }
    expect(requested, [1, 2], reason: 'stops after the last page, no duplicates');
  });
}
