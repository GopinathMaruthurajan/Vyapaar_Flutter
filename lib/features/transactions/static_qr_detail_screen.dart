import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/amount_text.dart';
import '../../core/ui/sub_page_header.dart';
import '../../core/utils/formatters.dart';
import 'detail_args.dart';

class StaticQrDetailScreen extends StatelessWidget {
  const StaticQrDetailScreen({super.key, required this.args});

  final StaticQrDetailArgs args;

  @override
  Widget build(BuildContext context) {
    final amount = double.tryParse(args.amount.replaceFirst('₹', '').trim()) ?? 0;
    final at = parseTxnTimestamp(args.dateAndTime);
    final ist = at == null ? null : toIst(at);

    Widget row(String label, Widget value) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onyx),
          ),
          const SizedBox(height: 6),
          value,
        ],
      ),
    );
    Widget value(String s) => SelectableText(
      s,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
    );

    return SubPage(
      title: 'Transactions',
      background: AppColors.chineseWhite,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Image.asset('assets/images/ic_logo.png', height: 40)),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    'Bijlipay Skillworth Technologies Limited',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.onyx),
                  ),
                ),
                const SizedBox(height: 16),
                Center(child: AmountText(amount, size: 26, color: AppColors.onyx)),
                row(
                  'Date & Time',
                  ist == null
                      ? value('')
                      : Row(
                          children: [
                            value(DateFormat('dd/MM/yyyy').format(ist)),
                            Container(
                              width: 1,
                              height: 16,
                              margin: const EdgeInsets.symmetric(horizontal: 12),
                              color: AppColors.lightSilver,
                            ),
                            value(DateFormat('hh:mm:ss a').format(ist)),
                          ],
                        ),
                ),
                // Android: "Transaction ID" shows the RRN; the gateway id has its own row.
                row('Transaction ID', value(args.rrn)),
                row('Gateway Transaction ID', value(args.transactionId)),
                row('Customer VPA', value(args.customerVpa)),
                row('Credit VPA', value(args.creditVpa)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
