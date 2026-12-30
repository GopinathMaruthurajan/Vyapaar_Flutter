import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/core/voice/payment_voice.dart';

// Same cases apply to the Swift twin in ios/VoiceAlert/NotificationService.swift.
void main() {
  const qr = 'Transaction Amount of INR 250.00 successful in vpa: shop@axis';
  const qrPaise = 'Transaction Amount of INR 250.50 successful in vpa: shop@axis';

  test('English, whole rupees', () {
    expect(paymentUtterance(qr, language: 'English'),
        (locale: 'en-IN', text: '250 rupees received on Bijlipay'));
  });

  test('English, with paise', () {
    expect(paymentUtterance(qrPaise, language: 'english')?.text, '250 rupees and 50 paise received on Bijlipay');
  });

  test('single paise digit is tens of paise (250.5 → 50 paise)', () {
    expect(paymentUtterance('INR 250.5 successful vpa', language: 'English')?.text,
        '250 rupees and 50 paise received on Bijlipay');
  });

  test('Tamil and Hindi', () {
    expect(paymentUtterance(qr, language: 'Tamil')?.locale, 'ta-IN');
    expect(paymentUtterance(qrPaise, language: 'Hindi')?.text, 'Bijlipay पर 250 रुपये और 50 पैसे प्राप्त हुए');
  });

  test('silent for card (non-vpa), settlement, unknown language or bad text', () {
    expect(paymentUtterance('Transaction Amount of INR 2.0 successful in TID: BEQ03241', language: 'English'), isNull);
    expect(paymentUtterance('Settlement INR 10.00 successful vpa', language: 'English'), isNull);
    expect(paymentUtterance(qr, language: ''), isNull);
    expect(paymentUtterance('vpa payment received', language: 'English'), isNull);
  });
}
