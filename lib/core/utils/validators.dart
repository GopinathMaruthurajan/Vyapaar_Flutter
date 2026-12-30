class Validators {
  Validators._();

  static const invalidPhone = 'Please enter valid Mobile Number';
  static const invalidPhoneLength = 'Please enter a valid 10-digit mobile number.';
  static const invalidPin = 'Please enter valid PIN';
  static const pinMismatch = 'PIN and Confirm PIN mismatch';
  static const invalidEmail = 'Please enter valid email address';

  static final _digits = RegExp(r'^\d+$');
  static final _email = RegExp(
    r'^[a-zA-Z0-9+._%\-]{1,256}@[a-zA-Z0-9][a-zA-Z0-9\-]{0,64}(\.[a-zA-Z0-9][a-zA-Z0-9\-]{0,25})+$',
  );

  static String? phone(String value) {
    final p = value.trim();
    if (p.isEmpty) return invalidPhone;
    if (p.length != 10 || !_digits.hasMatch(p)) return invalidPhoneLength;
    return null;
  }

  static String? pin(String value) => value.trim().isEmpty ? invalidPin : null;

  static String? pinMatch(String pin, String confirm) {
    if (pin.trim().isEmpty || confirm.trim().isEmpty) return invalidPin;
    if (pin != confirm) return pinMismatch;
    return null;
  }

  static String? email(String value) => _email.hasMatch(value.trim()) ? null : invalidEmail;
}

String maskPhoneNumber(String phone) => phone.length >= 10 ? '******${phone.substring(phone.length - 4)}' : phone;
