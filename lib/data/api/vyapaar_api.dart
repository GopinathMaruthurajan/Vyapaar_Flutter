import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_result.dart';
import '../models/auth_profile.dart';
import '../models/common.dart';
import '../models/json.dart';
import '../models/merchant_user.dart';
import '../models/reports_support.dart';
import '../models/requests.dart';
import '../models/transactions.dart';

class VyapaarApi {
  VyapaarApi(this._c, this._maintenance);

  final ApiClient _c;
  final ApiClient _maintenance;

  static final _multi = Options(listFormat: ListFormat.multi);
  static final _bytes = Options(responseType: ResponseType.bytes, listFormat: ListFormat.multi);

  // ---------------------------------------------------------------- auth

  Future<ApiResult<LoginResponse>> login(LoginRequest r) =>
      _c.send((d) => d.post('auth/signin', data: r.toJson()), LoginResponse.fromJson, isLoginRequest: true);

  Future<ApiResult<BaseResponse>> register(LoginRequest r) =>
      _c.send((d) => d.post('auth/signup', data: r.toJson()), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> verifyUser(VerifyUserRequest r) =>
      _c.send((d) => d.post('auth/verify-user', data: r.toJson()), BaseResponse.fromJson, isLoginRequest: true);

  Future<ApiResult<BaseResponse>> verifyOtp(String mobileNo, String otp) =>
      _c.send((d) => d.get('auth/otp/verify-otp/$mobileNo/$otp'), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> sendSignUpOtp(String mobileNo) =>
      _c.send((d) => d.get('auth/otp/signup/send-otp', queryParameters: {'mblNo': mobileNo}), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> forgotPasswordOtp(String mobileNo) => _c.send(
    (d) => d.get('auth/otp/password-reset/send-otp', queryParameters: {'mblNo': mobileNo}),
    BaseResponse.fromJson,
  );

  Future<ApiResult<BaseResponse>> updatePassword(LoginRequest r) =>
      _c.send((d) => d.put('auth/update-password', data: r.toJson()), BaseResponse.fromJson);

  Future<ApiResult<EmailOtpResponse>> sendEmailOtp(String email) => _c.send(
    (d) => d.post('auth/otp/vyaapar/send-email-otp', queryParameters: {'email': email}),
    EmailOtpResponse.fromJson,
  );

  Future<ApiResult<EmailOtpResponse>> verifyEmailOtp(String email, String otp) => _c.send(
    (d) => d.post('auth/otp/vyaapar/verify-email-otp', queryParameters: {'email': email, 'otp': otp}),
    EmailOtpResponse.fromJson,
  );

  // ------------------------------------------------------------- profile

  Future<ApiResult<ProfileData>> profile() =>
      _c.send((d) => d.get('auth/user/profile'), (j) => dataOf(j, (data) => ProfileData.fromJson(asJson(data))));

  Future<ApiResult<BaseResponse>> updateUser(UpdateUserRequest r) =>
      _c.send((d) => d.put('auth/user/update-user/1', data: r.toJson()), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> addVpa(AddVpaRequest r) =>
      _c.send((d) => d.post('auth/user/add-vpa', data: r.toJson()), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> addTid(AddTidRequest r) =>
      _c.send((d) => d.post('auth/user/add-tid', data: r.toJson()), BaseResponse.fromJson);

  // ------------------------------------------------------ user management

  Future<ApiResult<MerchantUsers>> merchantUsers() =>
      _c.send((d) => d.get('auth/merchant-users'), (j) => dataOf(j, (data) => MerchantUsers.fromJson(data as Map)));

  Future<ApiResult<MerchantUser?>> addMerchantUser(MerchantUserRequest r) =>
      _c.send((d) => d.post('auth/merchant-users', data: r.toJson()), _user);

  Future<ApiResult<MerchantUser?>> updateMerchantUser(String id, MerchantUserRequest r) =>
      _c.send((d) => d.put(_userPath(id), data: r.toJson()), _user);

  Future<ApiResult<MerchantUser?>> setMerchantUserActive(String id, {required bool active}) =>
      _c.send((d) => d.post('${_userPath(id)}/${active ? 'activate' : 'deactivate'}'), _user);

  Future<ApiResult<MerchantUser?>> deleteMerchantUser(String id) => _c.send((d) => d.delete(_userPath(id)), _user);

  static String _userPath(String id) => 'auth/merchant-users/${Uri.encodeComponent(id)}';

  static MerchantUser? _user(dynamic json) =>
      dataOf(json, (data) => data is Map ? MerchantUser.fromJson(asJson(data)) : null);

  // -------------------------------------------------------- transactions

  Future<ApiResult<TransactionSummary>> transactionSummary(Map<String, String> query) => _c.send(
    (d) => d.get('txn/fetch-transaction-summary', queryParameters: query),
    (j) => dataOf(j, (data) => TransactionSummary.fromJson(asJson(data))),
  );

  Future<ApiResult<Page<QrTransaction>>> qrTransactions({
    required String searchTerm,
    required List<String> vpaList,
    required int page,
    required String sort,
    required int size,
  }) => _c.send(
    (d) => d.get(
      'txn/getQrTransaction-pageable',
      options: _multi,
      queryParameters: {'searchTerm': searchTerm, 'vpa': vpaList, 'page': page, 'sort': sort, 'size': size},
    ),
    (j) => dataOf(j, (data) => Page.fromJson(data, QrTransaction.fromJson)),
  );

  Future<ApiResult<Page<QrTransaction>>> qrTransactionsWithFilter({
    required int filter,
    required int fromDate,
    required int toDate,
    required String searchTerm,
    required List<String> vpaList,
    required int page,
    required String sort,
    required int size,
  }) => _c.send(
    (d) => d.get(
      'txn/getQrTransaction-pageable/1/$filter',
      options: _multi,
      queryParameters: {
        'fromDate': fromDate,
        'toDate': toDate,
        'searchTerm': searchTerm,
        'vpa': vpaList,
        'page': page,
        'sort': sort,
        'size': size,
      },
    ),
    (j) => dataOf(j, (data) => Page.fromJson(data, QrTransaction.fromJson)),
  );

  Future<ApiResult<double>> qrTransactionTotal({
    required int filter,
    required int fromDate,
    required int toDate,
    required List<String> vpaList,
    required String searchTerm,
  }) => _c.send(
    (d) => d.get(
      'txn/getQrTransaction-amount/1/$filter',
      options: _multi,
      queryParameters: {'fromDate': fromDate, 'toDate': toDate, 'vpa': vpaList, 'searchTerm': searchTerm},
    ),
    (j) => dblOr(asJson(j), 'data'),
  );

  Future<ApiResult<Uint8List>> downloadQrTransactions({
    required int filter,
    required int fromDate,
    required int toDate,
    required String vpa,
    required String searchTerm,
  }) => _c.send(
    (d) => d.get(
      'txn/api/downloadAxisQrTxnData/1/$filter',
      options: _bytes,
      queryParameters: {'fromDate': fromDate, 'toDate': toDate, 'vpa': vpa, 'searchTerm': searchTerm},
    ),
    _asBytes,
  );

  Future<ApiResult<Page<PosTransaction>>> posTransactions({
    required String searchTerm,
    required List<String> tidList,
    required int page,
    required String sort,
    required int size,
    required TransactionRequest body,
  }) => _c.send(
    (d) => d.post(
      'txn/get-pos-transaction-pageable',
      data: body.toJson(),
      options: _multi,
      queryParameters: {'searchTerm': searchTerm, 'tid': tidList, 'page': page, 'sort': sort, 'size': size},
    ),
    (j) => dataOf(j, (data) => Page.fromJson(data, PosTransaction.fromJson)),
  );

  Future<ApiResult<Page<PosTransaction>>> posTransactionsWithFilter({
    required int filter,
    required int fromDate,
    required int toDate,
    required String searchTerm,
    required List<String> tidList,
    required int page,
    required String sort,
    required int size,
    required TransactionRequest body,
  }) => _c.send(
    (d) => d.post(
      'txn/get-pos-transaction-pageable/$filter',
      data: body.toJson(),
      options: _multi,
      queryParameters: {
        'fromDate': fromDate,
        'toDate': toDate,
        'searchTerm': searchTerm,
        'tid': tidList,
        'page': page,
        'sort': sort,
        'size': size,
      },
    ),
    (j) => dataOf(j, (data) => Page.fromJson(data, PosTransaction.fromJson)),
  );

  Future<ApiResult<PosTotal>> posTransactionTotal({
    required int filter,
    required List<String> tidList,
    required int fromDate,
    required int toDate,
    required String searchTerm,
    required TransactionRequest body,
  }) => _c.send(
    (d) => d.post(
      'txn/get-pos-transaction-amount/$filter',
      data: body.toJson(),
      options: _multi,
      queryParameters: {'tid': tidList, 'fromDate': fromDate, 'toDate': toDate, 'searchTerm': searchTerm},
    ),
    (j) => dataOf(j, (data) => PosTotal.fromJson(asJson(data))),
  );

  Future<ApiResult<Uint8List>> downloadPosTransactions({
    required int filter,
    required int fromDate,
    required int toDate,
    required String searchTerm,
    required String tid,
    required TransactionRequest body,
  }) => _c.send(
    (d) => d.post(
      'txn/api/download-pos-txn/$filter',
      data: body.toJson(),
      options: _bytes,
      queryParameters: {'fromDate': fromDate, 'toDate': toDate, 'searchTerm': searchTerm, 'tid': tid},
    ),
    _asBytes,
  );

  Future<ApiResult<List<ChargeSlip>>> chargeSlip({required String rrn, required String txnType, required String tid}) =>
      _c.send(
        (d) => d.get('txn/get-chargeslip-data/$rrn/$txnType/$tid'),
        (j) => dataOf(j, (data) => listOf(data, ChargeSlip.fromJson)),
      );

  // ------------------------------------------------ reports & risk hold

  Future<ApiResult<Page<SettlementReport>>> settlementReports({
    required String path,
    required int page,
    required int size,
    required String sort,
  }) => _c.send(
    (d) => d.get('txn/getSettlementReportData/$path', queryParameters: {'page': page, 'size': size, 'sort': sort}),
    (j) => dataOf(j, (data) => Page.fromJson(data, SettlementReport.fromJson)),
  );

  Future<ApiResult<BaseResponse>> requestSettlementReport({
    required Map<String, String> query,
    required int from,
    required int to,
    required String fileType,
  }) => _c.send(
    (d) => d.get('txn/settlement-report', queryParameters: {...query, 'from': from, 'to': to, 'fileType': fileType}),
    BaseResponse.fromJson,
  );

  Future<ApiResult<Uint8List>> downloadFile(String url) => _c.send((d) => d.get(url, options: _bytes), _asBytes);

  // ------------------------------------------------------- notifications

  Future<ApiResult<Page<AppNotification>>> notifications({
    required String path,
    required int page,
    required String sort,
    required int size,
  }) => _c.send(
    (d) => d.get('txn/notification/$path', queryParameters: {'page': page, 'sort': sort, 'size': size}),
    (j) => dataOf(j, (data) => Page.fromJson(data, AppNotification.fromJson)),
  );

  Future<ApiResult<BaseResponse>> deleteNotification(String path) =>
      _c.send((d) => d.get('txn/notification/$path/1'), BaseResponse.fromJson);

  Future<ApiResult<BaseResponse>> clearNotifications(String path, NotificationDeleteRequest r) =>
      _c.send((d) => d.post('txn/notification-bulk-update/$path', data: r.toJson()), BaseResponse.fromJson);

  // ------------------------------------------------------------- support

  Future<ApiResult<Page<Ticket>>> tickets({required int page, required String sort, required int size}) => _c.send(
    (d) => d.get('txn/tickets/get-tickets-list', queryParameters: {'page': page, 'sort': sort, 'size': size}),
    (j) => dataOf(j, (data) => Page.fromJson(data, Ticket.fromJson)),
  );

  Future<ApiResult<List<IssueType>>> issueTypes() =>
      _c.send((d) => d.get('txn/tickets/get-issue-list'), (j) => dataOf(j, (data) => listOf(data, IssueType.fromJson)));

  Future<ApiResult<BaseResponse>> createTicket({
    required Map<String, String> query,
    required String requestJson,
    MultipartFile? attachment,
  }) => _c.send(
    (d) => d.put(
      'txn/tickets/create-ticket',
      queryParameters: query,
      data: FormData.fromMap({
        // Android sends this part as text/plain containing JSON.
        'request': MultipartFile.fromString(requestJson, contentType: DioMediaType('text', 'plain')),
        'imageFile': ?attachment,
      }),
    ),
    BaseResponse.fromJson,
  );

  Future<ApiResult<FileUploadData>> uploadFile({required String fileNameOriginal, required MultipartFile file}) =>
      _c.send(
        (d) => d.post(
          'txn/file/form-submit-with-file',
          queryParameters: {'fileNameOriginal': fileNameOriginal},
          data: FormData.fromMap({'file': file}),
        ),
        (j) => dataOf(j, (data) => FileUploadData.fromJson(asJson(data))),
      );

  /// Short-lived RS256 JWT that logs the merchant into the Zippy chatbot; null if the reply has none.
  Future<ApiResult<String?>> zippyToken() => _c.send((d) => d.post('txn/zippy-token'), (json) {
    final j = asJson(json);
    for (final v in [j['data'], j['token']]) {
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  });

  Future<ApiResult<BaseResponse>> newDeviceScanPick(NewDeviceScanPickRequest r) =>
      _c.send((d) => d.post('txn/new-device-scan-pick', data: r.toJson()), BaseResponse.fromJson);

  // --------------------------------------------------------- maintenance

  Future<ApiResult<MaintenanceData?>> maintenanceStatus() => _maintenance.send((d) => d.get('maintenance/status'), (j) {
    final data = asJson(j)['data'];
    return data is Map ? MaintenanceData.fromJson(asJson(data)) : null;
  });

  static Uint8List _asBytes(dynamic data) => data is Uint8List ? data : Uint8List.fromList((data as List).cast<int>());
}

final vyapaarApiProvider = Provider<VyapaarApi>(
  (ref) => VyapaarApi(ref.watch(apiClientProvider), ref.watch(maintenanceClientProvider)),
);
