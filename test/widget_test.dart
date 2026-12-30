import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/core/network/api_client.dart';
import 'package:vyapaar/core/network/api_result.dart';
import 'package:vyapaar/data/models/common.dart';
import 'package:vyapaar/data/models/transactions.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body, {this.error});

  final int status;
  final String body;
  final DioExceptionType? error;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? _, Future<void>? _) async {
    last = options;
    if (error != null) throw DioException(requestOptions: options, type: error!);
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

ApiClient _client(_FakeAdapter a, {String token = ''}) => ApiClient(
      baseUrl: 'https://example.test/',
      token: () => token,
      deviceToken: () => 'fcm-123',
      dio: Dio()..httpClientAdapter = a,
    );

void main() {
  group('ApiClient', () {
    test('sends X-DEVICE-TOKEN before login, Bearer after', () async {
      final a = _FakeAdapter(200, '{"status":"OK"}');
      await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect(a.last!.headers['X-DEVICE-TOKEN'], 'fcm-123');
      expect(a.last!.headers.containsKey('Authorization'), isFalse);

      await _client(a, token: 'abc').send((d) => d.get('x'), BaseResponse.fromJson);
      expect(a.last!.headers['Authorization'], 'Bearer abc');
    });

    test('parses success body', () async {
      final a = _FakeAdapter(200, '{"status":"OK","message":"done"}');
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect(r, isA<ApiSuccess<BaseResponse>>());
      expect((r as ApiSuccess<BaseResponse>).data.message, 'done');
    });

    test('400 surfaces server message', () async {
      final a = _FakeAdapter(400, '{"status":"BAD_REQUEST","message":"User not found"}');
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect((r as ApiFailure).message, 'User not found');
    });

    test('nested data.message wins over top-level message', () async {
      final a = _FakeAdapter(409, '{"message":"outer","data":{"message":"inner"}}');
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect((r as ApiFailure).message, 'inner');
    });

    test('401 on login shows server message without logout event', () async {
      var fired = false;
      final sub = unauthorizedEvents.stream.listen((_) => fired = true);
      final a = _FakeAdapter(401, '{"message":"Invalid PIN"}');
      final r = await _client(a).send((d) => d.post('x'), BaseResponse.fromJson, isLoginRequest: true);
      await Future<void>.delayed(Duration.zero);
      expect((r as ApiFailure).message, 'Invalid PIN');
      expect(fired, isFalse);
      await sub.cancel();
    });

    test('401 elsewhere fires logout event', () async {
      final events = unauthorizedEvents.stream.first;
      final a = _FakeAdapter(401, '{}');
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect((r as ApiFailure).message, HttpMessage.unauthorized);
      await events.timeout(const Duration(seconds: 1));
    });

    test('timeouts map to synthetic 1504', () async {
      final a = _FakeAdapter(0, '', error: DioExceptionType.connectionTimeout);
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect((r as ApiFailure).code, HttpCode.socketTimeout);
    });

    test('connection errors map to synthetic 1503', () async {
      final a = _FakeAdapter(0, '', error: DioExceptionType.connectionError);
      final r = await _client(a).send((d) => d.get('x'), BaseResponse.fromJson);
      expect((r as ApiFailure).code, HttpCode.connectionError);
    });
  });

  group('PosTransaction.status (same rules as Android)', () {
    PosTransaction txn(String mti, String type, String code) => PosTransaction.fromJson({
          'mti': mti,
          'txnType': type,
          'txnResponseCode': code,
          'txnAmount': '12.50', // string amount must still parse
        });

    test('sale success / failure', () {
      expect(txn('0200', '00', '00').status, TxnStatus.success);
      expect(txn('0200', '00', '05').status, TxnStatus.failed);
    });
    test('void and reversal', () {
      expect(txn('0200', '02', '00').status, TxnStatus.voided);
      expect(txn('0400', '00', '00').status, TxnStatus.reversal);
    });
    test('0100 pre-auth types 38/48 are always failed', () {
      expect(txn('0100', '38', '00').status, TxnStatus.failed);
      expect(txn('0100', '00', '00').status, TxnStatus.success);
    });
    test('lenient amount parsing', () {
      expect(txn('0200', '00', '00').txnAmount, 12.5);
    });
  });

  test('Page parses Spring page envelope', () {
    final p = Page.fromJson({
      'content': [
        {'rrn': '1', 'gatewayResponseCode': '00'},
      ],
      'totalElements': 1,
      'totalPages': 1,
      'last': true,
    }, QrTransaction.fromJson);
    expect(p.content.single.status, TxnStatus.success);
    expect(p.last, isTrue);
  });
}
