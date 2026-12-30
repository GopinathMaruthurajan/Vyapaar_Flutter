import 'dart:async';

final riskCaseChanges = StreamController<String>.broadcast();

String? _first(Map<String, dynamic> data, List<String> keys) {
  for (final k in keys) {
    final v = '${data[k] ?? ''}'.trim();
    if (v.isNotEmpty) return v;
  }
  return null;
}

String? riskCaseIdOf(Map<String, dynamic> data) {
  final id = _first(data, const ['caseId', 'case_id', 'riskCaseId']);
  if (id != null) return id;
  final link = _first(data, const ['deepLink', 'deep_link', 'link']);
  final m = link == null ? null : RegExp(r'cases?/([^/?#]+)', caseSensitive: false).firstMatch(link);
  if (m == null) return null;
  try {
    return Uri.decodeComponent(m.group(1)!);
  } on ArgumentError {
    return m.group(1); // stray "%" in the link
  }
}

String? riskNotificationIdOf(Map<String, dynamic> data) {
  final id = _first(data, const ['notificationId', 'notification_id']);
  if (id != null) return id;
  final link = _first(data, const ['deepLink', 'deep_link', 'link']);
  return link == null ? null : RegExp('[?&]nid=([^&#]+)').firstMatch(link)?.group(1);
}

({int id, String title, String body}) pushDisplay(Map<String, dynamic> data, {String? title, String? body}) {
  final caseId = riskCaseIdOf(data);
  return (
    // Not String.hashCode: the id must match between the app and its background isolate.
    id: caseId == null ? 0 : caseId.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7fffffff),
    title: title ?? _first(data, const ['title']) ?? 'Bijlipay Vyapaar New',
    body: body ?? _first(data, const ['body', 'message']) ?? '',
  );
}

bool needsAppDisplay(Map<String, dynamic> data, {required bool hasNotificationBlock}) =>
    !hasNotificationBlock && (isRiskPush(data) || _first(data, const ['title', 'body']) != null);

bool isRiskPush(Map<String, dynamic> data) =>
    '${data['category'] ?? ''}'.trim().toUpperCase() == 'RISK' || riskCaseIdOf(data) != null;
