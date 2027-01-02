import 'json.dart';

/// A Manager the Owner added. Ported from Android `MerchantUsersResponse.kt`.
class MerchantUser {
  const MerchantUser({
    required this.id,
    this.name = '',
    this.mobileNo = '',
    this.role,
    this.accessType = accessSelected,
    this.tidList = const [],
    this.vpaList = const [],
    this.status = statusActive,
    this.addedOn = '',
    this.addedBy = '',
  });

  static const statusActive = 'ACTIVE';
  static const statusInactive = 'INACTIVE';
  static const accessAll = 'ALL';
  static const accessSelected = 'SELECTED';

  final String id;
  final String name;
  final String mobileNo;
  final String? role;
  final String accessType;
  final List<String> tidList;
  final List<String> vpaList;
  final String status;
  final String addedOn;
  final String addedBy;

  bool get isActive => status.toUpperCase() == statusActive;
  bool get hasAllAccess => accessType.toUpperCase() == accessAll;

  String accessText(String separator) => hasAllAccess ? 'All terminals' : [...tidList, ...vpaList].join(separator);

  factory MerchantUser.fromJson(Json j) => MerchantUser(
    id: strOr(j, 'id'),
    name: strOr(j, 'name'),
    mobileNo: strOr(j, 'mobileNo'),
    role: str(j, 'role'),
    accessType: strOr(j, 'accessType'),
    tidList: stringList(j['tidList']),
    vpaList: stringList(j['vpaList']),
    status: strOr(j, 'status'),
    addedOn: strOr(j, 'addedOn'),
    addedBy: strOr(j, 'addedBy'),
  );

  Json toJson() => {
    'id': id,
    'name': name,
    'mobileNo': mobileNo,
    'role': role,
    'accessType': accessType,
    'tidList': tidList,
    'vpaList': vpaList,
    'status': status,
    'addedOn': addedOn,
    'addedBy': addedBy,
  };
}

class MerchantUsers {
  const MerchantUsers({required this.limit, required this.users});

  static const defaultLimit = 10;

  final int limit;
  final List<MerchantUser> users;

  factory MerchantUsers.fromJson(Map<dynamic, dynamic> json) {
    final j = asJson(json);
    final limit = intOr(j, 'limit');
    return MerchantUsers(
      limit: limit > 0 ? limit : defaultLimit,
      users: listOf(j['users'], MerchantUser.fromJson),
    );
  }
}
