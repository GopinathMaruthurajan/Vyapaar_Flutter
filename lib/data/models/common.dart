import 'json.dart';

class BaseResponse {
  const BaseResponse({this.status, this.message, this.data});

  final String? status;
  final String? message;
  final dynamic data;

  bool get isOk => status?.toUpperCase() == 'OK';

  String? get dataMessage => data is Map ? str(asJson(data), 'message') : null;

  /// verify-user: false when the user must set a PIN before the first login.
  bool? get pinSet => boolOrNull(asJson(data), 'pinSet');

  factory BaseResponse.fromJson(dynamic json) {
    final j = asJson(json);
    return BaseResponse(status: str(j, 'status'), message: str(j, 'message'), data: j['data']);
  }
}

class Page<T> {
  const Page({
    required this.content,
    required this.totalElements,
    required this.totalPages,
    required this.number,
    required this.size,
    required this.first,
    required this.last,
    required this.empty,
  });

  final List<T> content;
  final int totalElements;
  final int totalPages;
  final int number;
  final int size;
  final bool first;
  final bool last;
  final bool empty;

  factory Page.fromJson(dynamic json, T Function(Json) item) {
    final j = asJson(json);
    return Page(
      content: listOf(j['content'], item),
      totalElements: intOr(j, 'totalElements'),
      totalPages: intOr(j, 'totalPages'),
      number: intOr(j, 'number'),
      size: intOr(j, 'size'),
      first: boolOr(j, 'first', true),
      last: boolOr(j, 'last', true),
      empty: boolOr(j, 'empty', true),
    );
  }
}

T dataOf<T>(dynamic json, T Function(dynamic data) f) => f(asJson(json)['data']);
