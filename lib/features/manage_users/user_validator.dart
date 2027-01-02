import '../../data/models/merchant_user.dart';

/// The BRD's rules for adding and editing a user. Each check returns a message, or null when valid.
class UserValidator {
  UserValidator._();

  static const invalidName = 'Enter a valid name';
  static const invalidMobile = 'Enter a valid 10-digit mobile number';
  static const ownNumber = 'This is your registered number. Please use another number';
  static const duplicateNumber = 'This number is already added as a user';
  static const selectOne = 'Select at least one Terminal ID or VPA';

  static final _name = RegExp(r'^[\p{L}\p{M}]+( [\p{L}\p{M}]+)*$', unicode: true);
  static final _mobile = RegExp(r'^[6-9][0-9]{9}$');

  /// Trims and collapses repeated spaces, so what is checked is what is saved.
  static String cleanName(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String? nameError(String name) {
    final clean = cleanName(name);
    return clean.length >= 3 && clean.length <= 50 && _name.hasMatch(clean) ? null : invalidName;
  }

  static String? mobileError(String mobile, {required String ownerMobile, required List<MerchantUser> users}) {
    if (!_mobile.hasMatch(mobile)) return invalidMobile;
    if (mobile == ownerMobile) return ownNumber;
    if (users.any((u) => u.mobileNo == mobile)) return duplicateNumber;
    return null;
  }

  static String? accessError({required bool all, required List<String> tids, required List<String> vpas}) =>
      all || tids.isNotEmpty || vpas.isNotEmpty ? null : selectOne;
}
