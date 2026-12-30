import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_colors.dart';

final _indian = NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: 2);

({String whole, String fraction}) compactIndian(double n) {
  String trim(double v) => v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  final a = n.abs();
  if (a >= 1e7) return (whole: '₹${trim(n / 1e7)}', fraction: ' Cr');
  if (a >= 1e5) return (whole: '₹${trim(n / 1e5)}', fraction: ' L');
  if (a >= 1e4) return (whole: '₹${trim(n / 1e3)}', fraction: ' K');
  final full = _indian.format(n);
  final dot = full.lastIndexOf('.');
  return (whole: '₹${full.substring(0, dot)}', fraction: full.substring(dot));
}

class AmountText extends StatelessWidget {
  const AmountText(this.amount, {super.key, this.size = 18, this.color = AppColors.appThemeDark, this.compact = false});

  final double amount;
  final double size;
  final Color color;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final String symbol, whole, fraction;
    if (compact) {
      final c = compactIndian(amount);
      symbol = '₹';
      whole = c.whole.substring(1);
      fraction = c.fraction;
    } else {
      final full = _indian.format(amount);
      final dot = full.lastIndexOf('.');
      symbol = '₹ ';
      whole = full.substring(0, dot);
      fraction = full.substring(dot);
    }
    final small = TextStyle(fontSize: size * 0.6, fontWeight: FontWeight.w500, color: color);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: symbol, style: small),
          TextSpan(
            text: whole,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color),
          ),
          TextSpan(text: fraction, style: small),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.visible,
    );
  }
}
