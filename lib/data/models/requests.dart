// Request bodies — ported from Android `data/request/*`.

class LoginRequest {
  const LoginRequest({required this.mobileNo, required this.password});
  final String mobileNo;
  final String password;
  Map<String, dynamic> toJson() => {'mobileNo': mobileNo, 'password': password};
}

class VerifyUserRequest {
  const VerifyUserRequest(this.mobileNo);
  final String mobileNo;
  Map<String, dynamic> toJson() => {'mobileNo': mobileNo};
}

class AddTidRequest {
  const AddTidRequest({required this.mobileNo, required this.tid});
  final String mobileNo;
  final String tid;
  Map<String, dynamic> toJson() => {'mobileNo': mobileNo, 'tid': tid};
}

class AddVpaRequest {
  const AddVpaRequest({required this.mobileNo, required this.vpa});
  final String mobileNo;
  final String vpa;
  Map<String, dynamic> toJson() => {'mobileNo': mobileNo, 'vpa': vpa};
}

class TransactionRequest {
  const TransactionRequest({required this.txnStatus, required this.txnType, required this.dateRange});
  final int txnStatus;
  final List<String> txnType;
  final int dateRange;
  Map<String, dynamic> toJson() => {'txnStatus': txnStatus, 'txnType': txnType, 'dateRange': dateRange};
}

/// Body for adding and editing a Manager. [mobileNo] is null when editing: it cannot change.
class MerchantUserRequest {
  const MerchantUserRequest({
    required this.name,
    this.mobileNo,
    required this.accessType,
    this.tidList = const [],
    this.vpaList = const [],
  });
  final String name;
  final String? mobileNo;
  final String accessType;
  final List<String> tidList;
  final List<String> vpaList;
  Map<String, dynamic> toJson() => {
    'name': name,
    'mobileNo': ?mobileNo,
    'accessType': accessType,
    'tidList': tidList,
    'vpaList': vpaList,
  };
}

class UpdateUserRequest {
  const UpdateUserRequest({required this.speakOutEnable, required this.language});
  final bool speakOutEnable;
  final String language;
  Map<String, dynamic> toJson() => {'speakOutEnable': speakOutEnable, 'language': language};
}

class NotificationDeleteRequest {
  const NotificationDeleteRequest(this.notificationIds);
  final List<int> notificationIds;
  Map<String, dynamic> toJson() => {'notificationIds': notificationIds};
}

class ReportAnIssueRequest {
  const ReportAnIssueRequest({
    required this.ticketTitle,
    required this.ticketDetails,
    required this.tid,
    required this.mid,
    required this.vpa,
  });
  final String ticketTitle;
  final String ticketDetails;
  final String tid;
  final String mid;
  final String vpa;
  Map<String, dynamic> toJson() => {
    'ticketTitle': ticketTitle,
    'ticketDetails': ticketDetails,
    'tid': tid,
    'mid': mid,
    'vpa': vpa,
  };
}

class NewDeviceScanPickRequest {
  const NewDeviceScanPickRequest({
    required this.serialNumber,
    required this.newDeviceFrontPicture,
    required this.newDeviceFrontPictureMimeType,
    required this.newDeviceBackPicture,
    required this.newDeviceBackPictureMimeType,
  });
  final String serialNumber;
  final String newDeviceFrontPicture;
  final String newDeviceFrontPictureMimeType;
  final String newDeviceBackPicture;
  final String newDeviceBackPictureMimeType;
  Map<String, dynamic> toJson() => {
    'serialNumber': serialNumber,
    'newDeviceFrontPicture': newDeviceFrontPicture,
    'newDeviceFrontPictureMimeType': newDeviceFrontPictureMimeType,
    'newDeviceBackPicture': newDeviceBackPicture,
    'newDeviceBackPictureMimeType': newDeviceBackPictureMimeType,
  };
}
