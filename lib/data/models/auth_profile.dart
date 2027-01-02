import 'json.dart';

class LoginResponse {
  const LoginResponse(this.accessToken, {this.refreshToken});
  final String accessToken;
  final String? refreshToken;
  factory LoginResponse.fromJson(dynamic json) {
    final j = asJson(json);
    return LoginResponse(strOr(j, 'access_token'), refreshToken: str(j, 'refresh_token'));
  }
}

class EmailOtpResponse {
  const EmailOtpResponse({this.status, this.message, this.data});
  final String? status;
  final String? message;
  final bool? data;

  bool get isVerified => data ?? (status?.toUpperCase() == 'OK');

  factory EmailOtpResponse.fromJson(dynamic json) {
    final j = asJson(json);
    return EmailOtpResponse(status: str(j, 'status'), message: str(j, 'message'), data: boolOrNull(j, 'data'));
  }
}

class TidData {
  const TidData({required this.tid, required this.mid, required this.qr});
  final String tid;
  final String mid;
  final bool qr;
  factory TidData.fromJson(Json j) => TidData(tid: strOr(j, 'tid'), mid: strOr(j, 'mid'), qr: boolOr(j, 'qr'));
  @override
  String toString() => tid;
}

class VpaData {
  const VpaData({required this.vpa, required this.qr});
  final String vpa;
  final bool qr;
  factory VpaData.fromJson(Json j) => VpaData(vpa: strOr(j, 'vpa'), qr: boolOr(j, 'qr'));
  @override
  String toString() => vpa;
}

class ProfileData {
  const ProfileData({
    required this.id,
    required this.email,
    required this.mobileNo,
    required this.merchantName,
    required this.merchantAddress,
    required this.bankName,
    required this.ifscCode,
    required this.accountNo,
    required this.branch,
    required this.language,
    required this.speakOutEnable,
    required this.tidList,
    required this.vpaList,
    this.emailOtpVerified,
    this.role,
    this.userName,
    this.accessType,
  });

  final int id;
  final String email;
  final String mobileNo;
  final String merchantName;
  final String merchantAddress;
  final String bankName;
  final String ifscCode;
  final String accountNo;
  final String branch;
  final String language;
  final bool speakOutEnable;
  final List<TidData> tidList;
  final List<VpaData> vpaList;
  final bool? emailOtpVerified;

  /// "MANAGER" for a user the Owner added; missing or anything else means Owner.
  final String? role;

  /// The Manager's own name.
  final String? userName;

  /// "ALL" or "SELECTED".
  final String? accessType;

  factory ProfileData.fromJson(Json j) => ProfileData(
    id: intOr(j, 'id'),
    email: strOr(j, 'email'),
    mobileNo: strOr(j, 'mobileNo'),
    merchantName: strOr(j, 'merchantName'),
    merchantAddress: strOr(j, 'merchantAddress'),
    bankName: strOr(j, 'bankName'),
    ifscCode: strOr(j, 'ifscCode'),
    accountNo: strOr(j, 'accountNo'),
    branch: strOr(j, 'branch'),
    language: strOr(j, 'language'),
    speakOutEnable: boolOr(j, 'speakOutEnable'),
    tidList: listOf(j['tidList'], TidData.fromJson),
    vpaList: listOf(j['vpaList'], VpaData.fromJson),
    emailOtpVerified: boolOrNull(j, 'emailOtpVerified'),
    role: str(j, 'role'),
    userName: str(j, 'userName'),
    accessType: str(j, 'accessType'),
  );
}

class MaintenanceData {
  const MaintenanceData({
    this.title,
    this.subtitle,
    this.startDate,
    this.endDate,
    this.difference,
    this.expectedIssues = const [],
    this.supportEmail,
    this.isActive,
  });

  final String? title;
  final String? subtitle;
  final String? startDate;
  final String? endDate;
  final String? difference;
  final List<String> expectedIssues;
  final String? supportEmail;
  final bool? isActive;

  factory MaintenanceData.fromJson(Json j) => MaintenanceData(
    title: str(j, 'title'),
    subtitle: str(j, 'subtitle'),
    startDate: str(j, 'startDate'),
    endDate: str(j, 'endDate'),
    difference: str(j, 'difference'),
    expectedIssues: stringList(j['expectedIssues']),
    supportEmail: str(j, 'supportEmail'),
    isActive: boolOrNull(j, 'isActive'),
  );
}

class FileUploadData {
  const FileUploadData({this.fileNameOriginal, this.fileName, this.fileUri, this.mimeType});
  final String? fileNameOriginal;
  final String? fileName;
  final String? fileUri;
  final String? mimeType;

  String? get fileId => fileName ?? fileUri;

  factory FileUploadData.fromJson(Json j) => FileUploadData(
    fileNameOriginal: str(j, 'fileNameOriginal'),
    fileName: str(j, 'fileName'),
    fileUri: str(j, 'fileUri'),
    mimeType: str(j, 'mimeType'),
  );
}
