import '../../core/config/env.dart';
import '../models/merchant_user.dart';
import '../user_session.dart';

/// Dummy data for testing the User Management screens before the backend is ready.
///
/// To remove it: delete this folder, then `Env.userMgmtMock`, the places that import from this
/// folder (api_client, add_edit_user_screen, user_details_screen and profile_screen) and the mock
/// cases in user_management_test.
class MockData {
  MockData._();

  /// Extra terminals for the picker, so search and Select all can be tried. Empty in production.
  static final tids = [
    if (Env.userMgmtMock)
      for (var i = 1; i <= 8; i++) 'DUMMY00$i',
  ];
  static final vpas = [
    if (Env.userMgmtMock)
      for (var i = 1; i <= 4; i++) 'dummy$i@bank',
  ];

  // Login numbers
  static const numberWithoutPin = '9000000001';
  static const numberDeactivated = '9000000002';
  static const numberDeleted = '9000000003';

  /// One user per kind of access and status. Uses the Owner's real terminals where there are any.
  static List<MerchantUser> users(String ownerName, UserSession owner) {
    final tid = [owner.tids.firstOrNull ?? 'DUMMY001'];
    final vpa = [owner.vpas.firstOrNull ?? 'dummy1@bank'];
    MerchantUser user(
      int n,
      String name, {
      bool active = true,
      List<String> tidList = const [],
      List<String> vpaList = const [],
    }) => MerchantUser(
      id: 'dummy-$n',
      name: name,
      mobileNo: '987650000$n',
      role: UserSession.roleManager,
      accessType: tidList.isEmpty && vpaList.isEmpty ? MerchantUser.accessAll : MerchantUser.accessSelected,
      tidList: tidList,
      vpaList: vpaList,
      status: active ? MerchantUser.statusActive : MerchantUser.statusInactive,
      addedOn: '2026-12-0${n}T11:20:00',
      addedBy: ownerName,
    );
    return [
      user(1, 'Ravi Kumar'),
      user(2, 'Priya Sharma', tidList: tid, vpaList: vpa),
      user(3, 'Arun Prakash', tidList: tid),
      user(4, 'Meena Devi', tidList: ['DUMMY001', 'DUMMY002'], vpaList: ['dummy1@bank']),
      user(5, 'Karthik Raja', active: false),
    ];
  }
}
