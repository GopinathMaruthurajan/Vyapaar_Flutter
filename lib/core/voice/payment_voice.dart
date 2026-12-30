import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/pref_keys.dart';

typedef Utterance = ({String locale, String text});

Utterance? paymentUtterance(String message, {required String language}) {
  if (message.isEmpty || message.contains('Settlement')) return null;
  if (!message.toLowerCase().contains('vpa')) return null;
  final start = message.indexOf('INR');
  final end = message.indexOf('successful');
  if (start < 0 || end <= start) return null;

  final amount = message.substring(start + 3, end).trim();
  final parts = amount.split('.');
  final rupees = parts[0].trim();
  final paise = parts.length > 1 ? int.tryParse(parts[1].trim().padRight(2, '0').substring(0, 2)) ?? 0 : 0;
  if (rupees.isEmpty) return null;
  final whole = paise == 0;

  return switch (language.toLowerCase()) {
    'english' => (
      locale: 'en-IN',
      text: whole ? '$rupees rupees received on Bijlipay' : '$rupees rupees and $paise paise received on Bijlipay',
    ),
    'tamil' => (
      locale: 'ta-IN',
      text: whole
          ? '$rupees ரூபாய் Bijlipay வில் பெறப்பட்ட பணம்'
          : '$rupees ரூபாய் மற்றும் $paise பைசா Bijlipay வில் பெறப்பட்ட பணம்',
    ),
    'hindi' => (
      locale: 'hi-IN',
      text: whole ? 'Bijlipay पर $rupees रुपये प्राप्त हुए' : 'Bijlipay पर $rupees रुपये और $paise पैसे प्राप्त हुए',
    ),
    _ => null,
  };
}

Future<void> speakPaymentAlert(String? message) async {
  if (message == null || message.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the UI isolate may have changed the setting
    if (!(prefs.getBool(PrefKeys.speakOutEnable) ?? false)) return;
    final u = paymentUtterance(message, language: prefs.getString(PrefKeys.language) ?? '');
    if (u == null) return;

    final tts = FlutterTts();
    await tts.setLanguage(u.locale);
    await tts.awaitSpeakCompletion(true);
    await tts.speak(u.text);
  } catch (e) {
    debugPrint('Voice alert failed: $e');
  }
}
