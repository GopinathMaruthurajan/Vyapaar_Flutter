import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../storage/app_storage.dart';
import '../storage/pref_keys.dart';
import 'api_result.dart';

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
    Dio? dio,
  }) : dio = dio ?? Dio() {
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

  Future<ApiResult<T>> send<T>(
    Future<Response<dynamic>> Function(Dio dio) request,
    T Function(dynamic json) parse, {
    bool isLoginRequest = false,
  }) async {
    final Response<dynamic> res;
    try {
      res = await request(dio);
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
    return _httpFailure<T>(code, res.data, isLoginRequest);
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
  return ApiClient(
    baseUrl: Env.baseUrl,
    token: () => storage.accessToken,
    deviceToken: () => ref.read(deviceTokenProvider),
  );
});

final maintenanceClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(appStorageProvider);
  return ApiClient(
    baseUrl: Env.maintenanceApiUrl,
    token: () => storage.accessToken,
    deviceToken: () => ref.read(deviceTokenProvider),
  );
});
