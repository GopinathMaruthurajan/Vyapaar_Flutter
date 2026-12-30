sealed class ApiResult<T> {
  const ApiResult();
}

class ApiSuccess<T> extends ApiResult<T> {
  const ApiSuccess(this.data);
  final T data;
}

class ApiFailure<T> extends ApiResult<T> {
  const ApiFailure({required this.code, required this.message, this.body});

  final int code;
  final String message;

  final Object? body;

  bool get isUnauthorized => code == HttpCode.unauthorized;
}

class HttpCode {
  HttpCode._();

  static const success = 200;
  static const badRequest = 400;
  static const unauthorized = 401;
  static const notFound = 404;
  static const timeout = 408;
  static const unprocessableEntity = 422;
  static const internalServerError = 500;
  static const serviceUnavailable = 502;
  static const badGateway = 503;
  static const networkTimeout = 504;

  // Synthetic codes for transport failures (same values as Android).
  static const socketTimeout = 1504;
  static const connectionError = 1503;
  static const ioException = 1500;
}

class HttpMessage {
  HttpMessage._();

  static const unauthorized = 'User has been logged out';
  static const internalServerError = 'OOPS!!! Something went wrong';
  static const timeout = 'OOPS!!! Please Try again Later';
  static const serviceUnavailable = 'We are busy updating the Website for you and will be back shortly';
  static const networkTimeout = 'Cannot connect to the server. Please try again later.';
  static const socketTimeout = 'Request timed out. Please check your internet connection and try again.';
  static const connectionError = 'Cannot connect to the server. Please try again later.';
  static const ioException = 'Something went wrong. Please try again later.';
}
