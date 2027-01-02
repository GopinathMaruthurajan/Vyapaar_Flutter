import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../storage/app_storage.dart';
import '../storage/pref_keys.dart';
import '../../data/mock/user_management_mock.dart';
import 'api_result.dart';
import 'session_guard.dart';

final deviceTokenProvider = NotifierProvider<DeviceTokenNotifier, String>(DeviceTokenNotifier.new);

class DeviceTokenNotifier extends Notifier<String> {
  @override
  String build() => ref.read(appStorageProvider).getString(PrefKeys.deviceToken);

  void set(String token) => state = token;
}

final unauthorizedEvents = StreamController<void>.broadcast();

class ApiClient {
  ApiClient({
    required String baseUrl,
    required String Function() token,
    required String Function() deviceToken,
    SessionGuard? guard,
    Dio? dio,
  }) : _token = token,
       _guard = guard,
       dio = dio ?? Dio() {
    this.dio.options
      ..baseUrl = baseUrl
      ..connectTimeout = const Duration(seconds: 120)
      ..receiveTimeout = const Duration(seconds: 120)
      // Let every status through; we map it in [send].
      ..validateStatus = (_) => true;

    this.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final t = token();
          if (t.isEmpty) {
            options.headers['X-DEVICE-TOKEN'] = deviceToken();
            options.headers['Content-Type'] ??= 'application/json';
          } else {
            options.headers['Authorization'] = 'Bearer $t';
          }
          handler.next(options);
        },
      ),
    );
    if (kDebugMode) {
      this.dio.interceptors.add(LogInterceptor(requestBody: true, responseBody: true));
    }
  }

  final Dio dio;
  final String Function() _token;

  /// Handles blocked users and token renewal; without it a 401 simply logs the user out.
  final SessionGuard? _guard;

  Future<ApiResult<T>> send<T>(
    Future<Response<dynamic>> Function(Dio dio) request,
    T Function(dynamic json) parse, {
    bool isLoginRequest = false,
  }) async {
    Response<dynamic> res;
    try {
      res = await request(dio);
      if (res.statusCode == HttpCode.unauthorized) res = await _retryWithNewToken(res);
    } on DioException catch (e) {
      return _transportFailure(e);
    }

    final code = res.statusCode ?? HttpCode.ioException;
    if (code >= 200 && code < 300) {
      try {
        return ApiSuccess(parse(res.data));
      } catch (e) {
        debugPrint('Parse error for ${res.requestOptions.path}: $e');
        return ApiFailure(code: code, message: HttpMessage.ioException, body: res.data);
      }
    }
    final sentAuth = _sentAuth(res);
    if (await _guard?.handleReply(res.data, sentAuth: sentAuth) ?? false) return _sessionEnded(code, res.data);
    // The session ended while this call was running; whatever ended it has told the user.
    if (_guard != null && code == HttpCode.unauthorized && sentAuth != null && _token().isEmpty) {
      return _sessionEnded(code, res.data);
    }
    return _httpFailure<T>(code, res.data, isLoginRequest);
  }

  static String? _sentAuth(Response<dynamic> res) => res.requestOptions.headers['Authorization'] as String?;

  /// No message, so screens that toast it show nothing over the "access removed" popup.
  static ApiFailure<T> _sessionEnded<T>(int code, Object? body) => ApiFailure(code: code, message: '', body: body);

  /// Renews the access token once and repeats the request; returns [res] when that is not possible.
  Future<Response<dynamic>> _retryWithNewToken(Response<dynamic> res) async {
    final guard = _guard;
    final sentAuth = _sentAuth(res);
    if (guard == null || sentAuth == null) return res;
    if (await guard.renewToken(sentAuth) == null) return res;
    final options = res.requestOptions;
    final body = options.data;
    if (body is FormData) options.data = body.clone(); // a form can be sent only once
    return dio.fetch<dynamic>(options);
  }

  ApiFailure<T> _httpFailure<T>(int code, dynamic body, bool isLoginRequest) {
    final serverMessage = _serverMessage(body);
    switch (code) {
      case HttpCode.internalServerError:
        return ApiFailure(code: code, message: HttpMessage.internalServerError, body: body);
      case HttpCode.serviceUnavailable:
      case HttpCode.badGateway:
        return ApiFailure(code: code, message: HttpMessage.serviceUnavailable, body: body);
      case HttpCode.timeout:
        return ApiFailure(code: code, message: HttpMessage.timeout, body: body);
      case HttpCode.networkTimeout:
        return ApiFailure(code: code, message: HttpMessage.networkTimeout, body: body);
      case HttpCode.unauthorized:
        if (isLoginRequest) {
          return ApiFailure(code: code, message: serverMessage ?? HttpMessage.unauthorized, body: body);
        }
        unauthorizedEvents.add(null);
        return ApiFailure(code: code, message: HttpMessage.unauthorized, body: body);
      default:
        return ApiFailure(code: code, message: serverMessage ?? HttpMessage.internalServerError, body: body);
    }
  }

  ApiFailure<T> _transportFailure<T>(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiFailure(code: HttpCode.socketTimeout, message: HttpMessage.socketTimeout);
      case DioExceptionType.connectionError:
        return ApiFailure(code: HttpCode.connectionError, message: HttpMessage.connectionError);
      default:
        return ApiFailure(code: HttpCode.ioException, message: HttpMessage.ioException);
    }
  }

  static String? _serverMessage(dynamic body) {
    if (body is! Map) return null;
    final data = body['data'];
    if (data is Map && data['message'] is String && (data['message'] as String).isNotEmpty) {
      return data['message'] as String;
    }
    final msg = body['message'];
    return msg is String && msg.isNotEmpty ? msg : null;
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(appStorageProvider);
  final client = ApiClient(
    baseUrl: Env.baseUrl,
    token: () => storage.accessToken,
    deviceToken: () => ref.read(deviceTokenProvider),
    guard: ref.watch(sessionGuardProvider),
  );
  if (Env.userMgmtMock) client.dio.interceptors.add(UserManagementMockInterceptor(storage));
  return client;
});

final maintenanceClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(appStorageProvider);
  return ApiClient(
    baseUrl: Env.maintenanceApiUrl,
    token: () => storage.accessToken,
    deviceToken: () => ref.read(deviceTokenProvider),
  );
});
