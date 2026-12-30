typedef Json = Map<String, dynamic>;

Json asJson(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

String? str(Json j, String k) {
  final v = j[k];
  if (v == null) return null;
  return v is String ? v : v.toString();
}

String strOr(Json j, String k, [String def = '']) => str(j, k) ?? def;

int? intOrNull(Json j, String k) {
  final v = j[k];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

int intOr(Json j, String k, [int def = 0]) => intOrNull(j, k) ?? def;

double? dblOrNull(Json j, String k) {
  final v = j[k];
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

double dblOr(Json j, String k, [double def = 0]) => dblOrNull(j, k) ?? def;

bool? boolOrNull(Json j, String k) {
  final v = j[k];
  if (v is bool) return v;
  if (v is String) return v.toLowerCase() == 'true';
  if (v is num) return v != 0;
  return null;
}

bool boolOr(Json j, String k, [bool def = false]) => boolOrNull(j, k) ?? def;

List<T> listOf<T>(dynamic v, T Function(Json) f) => v is List ? v.map((e) => f(asJson(e))).toList() : <T>[];

List<String> stringList(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];
