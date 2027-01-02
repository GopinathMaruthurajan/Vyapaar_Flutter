import '../core/storage/app_storage.dart';
import '../core/storage/pref_keys.dart';
import 'models/auth_profile.dart';

/// Who is logged in: the merchant Owner, or a Manager the Owner added.
///
/// Reads the loaded profile, or the saved copy of it until the profile has loaded.
class UserSession {
  const UserSession(this._profile, this._storage);

  final ProfileData? _profile;
  final AppStorage _storage;

  static const roleManager = 'MANAGER';
  static const accessAll = 'ALL';

  /// A missing role means Owner, so replies without the field keep working.
  static bool isManagerRole(String? role) => role?.toUpperCase() == roleManager;

  String _value(String? Function(ProfileData p) of, String key) {
    final p = _profile;
    return p == null ? _storage.getString(key) : of(p) ?? '';
  }

  bool get isManager => isManagerRole(_value((p) => p.role, PrefKeys.userRole));

  /// The Manager's own name; empty for the Owner.
  String get userName => _value((p) => p.userName, PrefKeys.userName);

  String get merchantName => _value((p) => p.merchantName, PrefKeys.merchantName);

  bool get hasAllAccess => _value((p) => p.accessType, PrefKeys.userAccessType).toUpperCase() == accessAll;

  /// Terminal IDs this user can see: all of the merchant's for the Owner, the assigned ones for a Manager.
  List<String> get tids => _ids([for (final t in _profile?.tidList ?? const <TidData>[]) t.tid], PrefKeys.tidList);

  List<String> get vpas => _ids([for (final v in _profile?.vpaList ?? const <VpaData>[]) v.vpa], PrefKeys.vpaList);

  List<String> _ids(List<String> loaded, String key) =>
      _profile == null ? parseList(_storage.getString(key)) : [...loaded.where((id) => id.isNotEmpty)];

  /// A Manager with no Terminal ID or VPA. Calls that send the selected one must not be made:
  /// without it they ask for the whole merchant's data.
  bool get hasNothingAssigned => isManager && tids.isEmpty && vpas.isEmpty;

  /// Reads a list saved with toString(), for example "[a, b]".
  static List<String> parseList(String saved) => [
    for (final s in saved.trim().replaceFirst(RegExp(r'^\['), '').replaceFirst(RegExp(r'\]$'), '').split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  /// Preference values for a profile; null means the key must be removed.
  static Map<String, String?> profileEntries(ProfileData p) {
    // Merchant-level details are never kept on a Manager's phone.
    String? ownerOnly(String value) => isManagerRole(p.role) ? null : value;
    return {
      PrefKeys.tidList: p.tidList.toString(),
      PrefKeys.vpaList: p.vpaList.toString(),
      PrefKeys.merchantName: p.merchantName,
      PrefKeys.mobileNo: p.mobileNo,
      PrefKeys.userRole: p.role,
      PrefKeys.userName: p.userName,
      PrefKeys.userAccessType: p.accessType,
      PrefKeys.email: ownerOnly(p.email),
      PrefKeys.merchantAddress: ownerOnly(p.merchantAddress),
      PrefKeys.accountNo: ownerOnly(p.accountNo),
      PrefKeys.bankName: ownerOnly(p.bankName),
      PrefKeys.branch: ownerOnly(p.branch),
      PrefKeys.ifscCode: ownerOnly(p.ifscCode),
    };
  }
}
