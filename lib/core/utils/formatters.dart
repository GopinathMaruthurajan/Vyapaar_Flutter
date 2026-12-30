import 'package:intl/intl.dart';

// Ported from Android `utils/Utils.kt` and `utils/DateTimeUtils.kt`.

String formatAmount(double amount) => '₹ ${amount.toStringAsFixed(2)}';

String formatIndianCurrency(double amount) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹ ', decimalDigits: 2).format(amount);

String minorUnitsToAmount(String raw) {
  final digits = raw.replaceFirst(RegExp(r'^0+'), '');
  return ((int.tryParse(digits.isEmpty ? '0' : digits) ?? 0) / 100).toStringAsFixed(2);
}

String slipDate(String mmddyyyy) {
  final p = mmddyyyy.split('/');
  return p.length == 3 ? '${p[1]}/${p[0]}/${p[2]}' : mmddyyyy;
}

String groupCardNumber(String card) =>
    [for (var i = 0; i < card.length; i += 4) card.substring(i, (i + 4).clamp(0, card.length))].join(' ');

String formatAmountKM(double n) {
  if ((n / 1000000).abs() > 1) return '₹${(n / 1000000).toStringAsFixed(2)} M';
  if ((n / 1000).abs() > 1) return '₹${(n / 1000).toStringAsFixed(2)} K';
  return '₹${n.toStringAsFixed(2)}';
}

String maskAccountNumber(String acc) =>
    acc.length <= 3 ? acc : '${'*' * (acc.length - 3)}${acc.substring(acc.length - 3)}';

String maskMobileForProfile(String p) =>
    p.length < 3 ? p : '${p[0]}${'*' * (p.length - 2)}${p.substring(p.length - 2)}';

String maskEmail(String email) {
  final parts = email.split('@');
  if (parts.length != 2) return email;
  final user = parts[0];
  final masked = user.length > 2 ? '${user.substring(0, 2)}${'*' * (user.length - 2)}' : user;
  return '$masked@${parts[1]}';
}

final _hms = RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$');

String time24To12(String time, {bool withSeconds = false}) {
  final t = _hms.hasMatch(time)
      ? time
      : [for (var i = 0; i < time.length; i += 2) time.substring(i, (i + 2).clamp(0, time.length))].join(':');
  try {
    final parsed = DateFormat('HH:mm:ss').parseStrict(t);
    return DateFormat(withSeconds ? 'hh:mm:ss a' : 'hh:mm a').format(parsed);
  } catch (_) {
    return time;
  }
}

final _posDisplay = DateFormat('dd MMM yyyy hh.mm a');

DateTime? parseTxnTimestamp(String s) {
  final input = s.trim();
  if (input.isEmpty) return null;
  final dotted = RegExp(r'[+-]\d{2}\.\d{2}$');
  final iso = dotted.hasMatch(input) ? input.replaceFirstMapped(RegExp(r'\.(\d{2})$'), (m) => ':${m[1]}') : input;
  final parsedIso = DateTime.tryParse(iso);
  if (parsedIso != null) return parsedIso.toUtc();
  try {
    final local = _posDisplay.parseStrict(input);
    return DateTime.utc(local.year, local.month, local.day, local.hour, local.minute).subtract(_istOffset);
  } catch (_) {
    return null;
  }
}

const _istOffset = Duration(hours: 5, minutes: 30);

DateTime toIst(DateTime utc) => utc.toUtc().add(_istOffset);

String formatIstTime(DateTime utc) => DateFormat('hh:mm a').format(toIst(utc));

String formatIstDate(DateTime utc) => DateFormat('dd-MM-yyyy').format(toIst(utc));
