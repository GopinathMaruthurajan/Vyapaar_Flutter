import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/config/env.dart';
import '../../core/network/session_guard.dart';
import '../../core/storage/app_storage.dart';
import '../models/json.dart';
import '../session.dart';
import '../user_session.dart';
import 'risk_activity.dart';
import 'risk_models.dart';

sealed class RiskResult<T> {
  const RiskResult();
}

class RiskSuccess<T> extends RiskResult<T> {
  const RiskSuccess(this.data);
  final T data;
}

class RiskEmpty<T> extends RiskResult<T> {
  const RiskEmpty({this.code, this.message});
  final String? code;
  final String? message;
}

class RiskError<T> extends RiskResult<T> {
  const RiskError({required this.message, this.httpCode = -1, this.code});
  final int httpCode;
  final String? code;
  final String message;
}

class RiskPrefKeys {
  RiskPrefKeys._();
  static const token = 'RISK_TOKEN';
  static const tokenType = 'RISK_TOKEN_TYPE';
  static const expiresAt = 'RISK_TOKEN_EXPIRES_AT';
  static const tokenMerchantId = 'RISK_TOKEN_MERCHANT_ID';
  static const selectedMid = 'RISK_SELECTED_MID';
  static const selectedTid = 'RISK_SELECTED_TID';
}

class RiskTokenManager {
  RiskTokenManager(this._ref, {Dio? tokenDio})
    : _tokenDio =
          tokenDio ??
          Dio(
            BaseOptions(
              baseUrl: Env.riskApiUrl,
              connectTimeout: const Duration(seconds: 60),
              receiveTimeout: const Duration(seconds: 60),
            ),
          );

  final Ref _ref;

  final Dio _tokenDio;

  static const tokenPath = 'dev/token';
  static const _refreshMargin = Duration(minutes: 5);

  Future<String?>? _inFlight;

  AppStorage get _prefs => _ref.read(appStorageProvider);

  String? merchantId() {
    final selected = _prefs.getString(RiskPrefKeys.selectedMid);
    if (selected.isNotEmpty) return selected;
    final profile = _ref.read(profileProvider);
    for (final t in profile?.tidList ?? const []) {
      if (t.mid.isNotEmpty) return t.mid;
    }
    return Env.riskDevMerchantId.isEmpty ? null : Env.riskDevMerchantId;
  }

  /// TID last selected on Home. For a Manager it is always one assigned to them, or empty when
  /// they have none.
  String selectedTid() {
    final saved = _prefs.getString(RiskPrefKeys.selectedTid);
    final session = UserSession(_ref.read(profileProvider), _prefs);
    return session.isManager ? assignedTid(saved, session.tids) : saved;
  }

  static String assignedTid(String saved, List<String> assigned) =>
      assigned.contains(saved) ? saved : assigned.firstOrNull ?? '';

  /// No TID means "all TIDs" to the risk server, so a Manager without one must not call it.
  bool get isBlockedForManager =>
      UserSession(_ref.read(profileProvider), _prefs).isManager && selectedTid().isEmpty;

  Future<void> handleBlockedReply(Object? body) => _ref.read(sessionGuardProvider).handleRiskReply(body);

  String selectedMid() => merchantId() ?? '';

  Future<void> selectMerchant(String? mid, {String? tid}) async {
    if (tid != null && tid.isNotEmpty) await _prefs.put(RiskPrefKeys.selectedTid, tid);
    if (mid == null || mid.isEmpty) return;
    final changed = _prefs.getString(RiskPrefKeys.selectedMid) != mid;
    await _prefs.put(RiskPrefKeys.selectedMid, mid);
    final tokenMid = _prefs.getString(RiskPrefKeys.tokenMerchantId);
    if (changed || tokenMid != mid) await authorizationHeader(forceRefresh: tokenMid != mid);
  }

  Future<String?> authorizationHeader({bool forceRefresh = false}) async {
    final mid = merchantId();
    if (mid == null || mid.isEmpty) return null;
    final token = _prefs.getString(RiskPrefKeys.token);
    final expiresAt = _prefs.getInt(RiskPrefKeys.expiresAt);
    final valid =
        token.isNotEmpty &&
        _prefs.getString(RiskPrefKeys.tokenMerchantId) == mid &&
        DateTime.now().millisecondsSinceEpoch < expiresAt - _refreshMargin.inMilliseconds;
    if (!forceRefresh && valid) return '${_prefs.getString(RiskPrefKeys.tokenType, 'Bearer')} $token';
    return _inFlight ??= _generate(mid).whenComplete(() => _inFlight = null);
  }

  Future<String?> _generate(String mid) async {
    try {
      final res = await _tokenDio.post<dynamic>(tokenPath, data: {'merchantId': mid});
      final j = asJson(res.data is String ? jsonDecode(res.data as String) : res.data);
      final token = str(j, 'token');
      if (token == null || token.isEmpty) return null;
      // Expiry = time the response arrived + expiresInHours.
      final hours = intOrNull(j, 'expiresInHours') ?? 12;
      final type = str(j, 'tokenType') ?? 'Bearer';
      await _prefs.put(RiskPrefKeys.token, token);
      await _prefs.put(RiskPrefKeys.tokenType, type);
      await _prefs.put(RiskPrefKeys.expiresAt, DateTime.now().add(Duration(hours: hours)).millisecondsSinceEpoch);
      await _prefs.put(RiskPrefKeys.tokenMerchantId, str(j, 'merchantId') ?? mid);
      return '$type $token';
    } catch (e) {
      debugPrint('Risk token generation failed: $e');
      return null;
    }
  }
}

final riskTokenManagerProvider = Provider<RiskTokenManager>(RiskTokenManager.new);

class _RiskAuthInterceptor extends QueuedInterceptor {
  _RiskAuthInterceptor(this._tokens, this._dio);

  final RiskTokenManager _tokens;
  final Dio _dio;
  static const _retried = 'riskRetried';

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final auth = await _tokens.authorizationHeader();
    if (auth != null) options.headers['Authorization'] = auth;
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    final options = response.requestOptions;
    if (response.statusCode != 401 || options.extra[_retried] == true) return handler.next(response);
    final auth = await _tokens.authorizationHeader(forceRefresh: true);
    if (auth == null) return handler.next(response);
    options
      ..headers['Authorization'] = auth
      ..extra[_retried] = true;
    // A multipart body can't be re-sent; those surface the 401 as an error instead.
    if (options.data is FormData) return handler.next(response);
    // Retry on a plain client with the same transport: going back through this QueuedInterceptor
    // would wait on its own queue forever.
    final retry = Dio(_dio.options)..httpClientAdapter = _dio.httpClientAdapter;
    try {
      handler.resolve(await retry.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.reject(e);
    }
  }
}

class RiskUploadFile {
  const RiskUploadFile({required this.name, required this.bytes, required this.mimeType, this.path});

  final String name;
  final Uint8List bytes;
  final String mimeType;

  final String? path;
}

class RiskApi {
  RiskApi(this._tokens, {Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = Env.riskApiUrl
      ..connectTimeout = const Duration(seconds: 60)
      ..receiveTimeout = const Duration(seconds: 120)
      ..validateStatus = (_) => true;
    _dio.interceptors.add(_RiskAuthInterceptor(_tokens, _dio));
    if (kDebugMode) _dio.interceptors.add(LogInterceptor(requestBody: false, responseBody: true));
  }

  final RiskTokenManager _tokens;

  String? _terminalId() {
    final tid = _tokens.selectedTid();
    return tid.isEmpty ? null : tid;
  }

  final Dio _dio;

  static const maxFileSizeBytes = 5 * 1024 * 1024;
  static const maxFiles = 5;
  static const allowedMimeTypes = ['image/jpeg', 'image/png', 'application/pdf'];
  static const casePageSize = 50;

  RiskMasterData? _master;
  RiskMasterData? get masterData => _master;

  Future<RiskResult<T>> _call<T>(
    Future<Response<dynamic>> Function(Dio dio) request,
    T Function(Json json) parse,
  ) async {
    final Response<dynamic> res;
    try {
      res = await request(_dio);
    } on DioException catch (e) {
      final timeout =
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout;
      return RiskError(
        message: timeout
            ? 'Request timed out. Please check your internet connection and try again.'
            : 'Unable to reach the server',
      );
    }
    final code = res.statusCode ?? -1;
    dynamic body = res.data;
    if (body is String && body.trim().isNotEmpty) {
      try {
        body = jsonDecode(body);
      } catch (_) {}
    }
    if (code >= 200 && code < 300) {
      if (body is! Map) return const RiskEmpty(); // blank / "null" body
      final j = asJson(body);
      if (j.containsKey('success') && j.containsKey('data') && j['data'] == null) {
        return RiskEmpty(code: str(j, 'code'), message: str(j, 'message'));
      }
      try {
        return RiskSuccess(parse(j));
      } catch (e) {
        debugPrint('Risk parse error for ${res.requestOptions.path}: $e');
        return const RiskEmpty();
      }
    }
    await _tokens.handleBlockedReply(body);
    final j = body is Map ? asJson(body) : const <String, dynamic>{};
    return RiskError(
      httpCode: code,
      code: str(j, 'code'),
      message: str(j, 'message') ?? 'Something went wrong ($code)',
    );
  }

  /// For calls limited by [_terminalId]: empty, without a request, for a Manager who has no TID.
  Future<RiskResult<T>> _tidCall<T>(
    Future<Response<dynamic>> Function(Dio dio) request,
    T Function(Json json) parse,
  ) async => _tokens.isBlockedForManager ? const RiskEmpty() : _call(request, parse);

  static Json _ignore(Json j) => j;

  // --------------------------------------------------------------------- reads

  Future<RiskMasterData?> loadMasterData() async {
    if (_master != null) return _master;
    final r = await _call((d) => d.get<dynamic>('master-data'), RiskMasterData.fromJson);
    if (r case RiskSuccess(:final data)) _master = data;
    return _master;
  }

  Future<RiskResult<RiskReminderPopup>> reminderPopup() => _tidCall(
    (d) => d.get<dynamic>('reminder-popup', queryParameters: {'terminalId': ?_terminalId()}),
    RiskReminderPopup.fromJson,
  );

  Future<RiskResult<RiskNotificationsResponse>> notifications({int page = 0, int size = 50}) => _tidCall(
    (d) => d.get<dynamic>('notifications', queryParameters: {'terminalId': ?_terminalId(), 'page': page, 'size': size}),
    RiskNotificationsResponse.fromJson,
  );

  Future<RiskResult<RiskCaseListResponse>> cases({
    String? queue,
    String? fromDate,
    String? toDate,
    String? status,
    int page = 0,
  }) => _tidCall(
    (d) => d.get<dynamic>(
      'cases',
      queryParameters: {
        'terminalId': ?_terminalId(),
        'holdType': 'ALL',
        'queue': ?queue,
        'status': ?status,
        'fromDate': ?fromDate,
        'toDate': ?toDate,
        'page': page,
        'size': casePageSize,
      },
    ),
    RiskCaseListResponse.fromJson,
  );

  Future<RiskResult<RiskCaseListResponse>> allCases({String? status}) async {
    final first = await cases(status: status);
    if (first is! RiskSuccess<RiskCaseListResponse>) return first;
    final groups = [...first.data.groups];
    final total = min(first.data.totalPages ?? 1, 20);
    for (var page = 1; page < total; page++) {
      final next = await cases(status: status, page: page);
      if (next is! RiskSuccess<RiskCaseListResponse>) break;
      groups.addAll(next.data.groups);
    }
    return RiskSuccess(
      RiskCaseListResponse(
        page: 0,
        totalPages: first.data.totalPages,
        totalElements: first.data.totalElements,
        groups: groups,
      ),
    );
  }

  Future<RiskResult<RiskCaseDetail>> caseDetail(String caseId) =>
      _call((d) => d.get<dynamic>('cases/${Uri.encodeComponent(caseId)}'), RiskCaseDetail.fromJson);

  Future<RiskResult<RiskViewLink>> viewAttachment(String caseId, String attachmentId) => _call(
    (d) => d.get<dynamic>('cases/${Uri.encodeComponent(caseId)}/attachments/${Uri.encodeComponent(attachmentId)}'),
    RiskViewLink.fromJson,
  );

  Future<RiskResult<RiskTemplateLink>> documentTemplate(String caseId, String documentCode) => _call(
    (d) =>
        d.get<dynamic>('cases/${Uri.encodeComponent(caseId)}/documents/${Uri.encodeComponent(documentCode)}/template'),
    RiskTemplateLink.fromJson,
  );

  // -------------------------------------------------------------------- writes

  Future<RiskResult<Json>> removeAttachment(String caseId, String attachmentId) => _call(
    (d) => d.delete<dynamic>('cases/${Uri.encodeComponent(caseId)}/attachments/${Uri.encodeComponent(attachmentId)}'),
    _ignore,
  );

  Future<RiskResult<Json>> updateAttachmentRemarks(String caseId, String attachmentId, String remarks) => _call(
    (d) => d.patch<dynamic>(
      'cases/${Uri.encodeComponent(caseId)}/attachments/${Uri.encodeComponent(attachmentId)}',
      data: {'remarks': remarks},
    ),
    _ignore,
  );

  Future<RiskResult<Json>> requestSettlement(String caseId) => _call(
    (d) => d.post<dynamic>(
      'cases/${Uri.encodeComponent(caseId)}/request-settlement',
      data: <String, dynamic>{},
      options: Options(headers: {'Idempotency-Key': newIdempotencyKey()}),
    ),
    _ignore,
  );

  Future<RiskResult<Json>> cardHolderRefund(
    String caseId, {
    required String reasonCode,
    required List<String> attachmentIds,
    String? remarks,
  }) => _call(
    (d) => d.post<dynamic>(
      'cases/${Uri.encodeComponent(caseId)}/card-holder-refund',
      data: {
        'reasonCode': reasonCode,
        'attachmentIds': attachmentIds,
        if (remarks != null && remarks.isNotEmpty) 'remarks': remarks,
      },
      options: Options(headers: {'Idempotency-Key': newIdempotencyKey()}),
    ),
    _ignore,
  );

  Future<RiskResult<Json>> acknowledgeExtension(String caseId, String extensionId) => _call(
    (d) => d.post<dynamic>(
      'cases/${Uri.encodeComponent(caseId)}/time-extension/acknowledge',
      data: {'extensionId': extensionId},
    ),
    _ignore,
  );

  Future<RiskResult<Json>> activity(
    String eventType,
    RiskActivitySource source, {
    String? caseId,
    String? notificationId,
    String? popupId,
  }) {
    final eventTime = _nowIso();
    return _call(
      (d) async => d.post<dynamic>(
        'activity',
        data: {
          'eventType': eventType,
          'source': source.value,
          'eventTime': eventTime,
          'caseId': ?caseId,
          'notificationId': ?notificationId,
          'popupId': ?popupId,
          'platform': _platform,
          'appVersion': await _appVersion(),
        },
      ),
      _ignore,
    );
  }

  Future<void> registerDeviceToken(String fcmToken) async {
    if (fcmToken.isEmpty) return;
    await _call(
      (d) async => d.post<dynamic>(
        'device-token',
        data: {'fcmToken': fcmToken, 'platform': _platform, 'appVersion': await _appVersion()},
      ),
      _ignore,
    );
  }

  Future<void> unregisterDeviceToken(String fcmToken) async {
    if (fcmToken.isEmpty) return;
    await _call((d) => d.delete<dynamic>('device-token', data: {'fcmToken': fcmToken}), _ignore);
  }

  Future<RiskResult<RiskUploadResponse>> uploadAttachments(
    String caseId, {
    required String documentCode,
    required List<RiskUploadFile> files,
    String? remarks,
    String flowContext = contextRequestSettlement,
    void Function(int percent)? onProgress,
  }) async {
    final rules = _master?.upload;
    final maxBytes = (rules?.maxFileSizeMB ?? 5) * 1024 * 1024;
    final allowed = rules?.allowedMimeTypes ?? allowedMimeTypes;
    final maxCount = rules?.maxFilesPerDocument ?? maxFiles;
    if (files.length > maxCount) {
      return RiskError(code: 'TOO_MANY_FILES', message: 'You can upload up to $maxCount files');
    }
    for (final f in files) {
      if (!allowed.contains(f.mimeType)) {
        return RiskError(code: 'FILE_TYPE_NOT_SUPPORTED', message: '${f.name}: only JPG, PNG or PDF files are allowed');
      }
      if (f.bytes.length > maxBytes) {
        return RiskError(
          code: 'FILE_SIZE_EXCEEDED',
          message: '${f.name} is larger than ${maxBytes ~/ (1024 * 1024)} MB',
        );
      }
    }
    final form = FormData.fromMap({
      'documentCode': documentCode,
      'files': [
        for (final f in files)
          MultipartFile.fromBytes(f.bytes, filename: f.name, contentType: DioMediaType.parse(f.mimeType)),
      ],
      if (remarks != null && remarks.isNotEmpty) 'remarks': remarks,
      'context': flowContext,
    }, ListFormat.multiCompatible);
    var last = -1;
    return _call(
      (d) => d.post<dynamic>(
        'cases/${Uri.encodeComponent(caseId)}/attachments',
        data: form,
        onSendProgress: (sent, total) {
          if (total <= 0) return;
          final p = (sent * 100 ~/ total).clamp(0, 100);
          if (p != last) onProgress?.call(last = p);
        },
      ),
      RiskUploadResponse.fromJson,
    );
  }

  // ------------------------------------------------------------------- helpers

  static String get _platform => Platform.isIOS ? 'IOS' : 'ANDROID';

  static String _nowIso() {
    final now = DateTime.now();
    final off = now.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final hh = off.inHours.abs().toString().padLeft(2, '0');
    final mm = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '${DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(now)}$sign$hh:$mm';
  }

  static String? _version;
  static Future<String> _appVersion() async {
    try {
      return _version ??= (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '';
    }
  }
}

String newIdempotencyKey() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

final riskApiProvider = Provider<RiskApi>((ref) => RiskApi(ref.watch(riskTokenManagerProvider)));
