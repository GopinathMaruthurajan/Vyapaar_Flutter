import 'json.dart';

class NotificationPayload {
  const NotificationPayload({
    required this.redirectTo,
    required this.tid,
    required this.categoryId,
    required this.categoryType,
    required this.message,
    this.vpa,
    required this.settlementUrl,
  });

  final String redirectTo;
  final String tid;
  final int categoryId;
  final int categoryType;
  final String message;
  final String? vpa;
  final String settlementUrl;

  factory NotificationPayload.fromJson(Json j) => NotificationPayload(
    redirectTo: strOr(j, 'redirectTo'),
    tid: strOr(j, 'tid'),
    categoryId: intOr(j, 'categoryId'),
    categoryType: intOr(j, 'categoryType'),
    message: strOr(j, 'message'),
    vpa: str(j, 'vpa'),
    settlementUrl: strOr(j, 'settlementUrl'),
  );
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.reason,
    required this.redirectTo,
    required this.seen,
    required this.date,
    required this.payload,
  });

  final int id;
  final String title;
  final String reason;
  final String redirectTo;
  final bool seen;

  final int date;
  final NotificationPayload payload;

  factory AppNotification.fromJson(Json j) => AppNotification(
    id: intOr(j, 'id'),
    title: strOr(j, 'notificationTitle'),
    reason: strOr(j, 'notificationReason'),
    redirectTo: strOr(j, 'notificationRedirectTo'),
    seen: boolOr(j, 'notificationSeen'),
    date: intOr(j, 'notificationDate'),
    payload: NotificationPayload.fromJson(asJson(j['notificationData'])),
  );
}

class SettlementReport {
  const SettlementReport({
    required this.id,
    required this.tid,
    required this.mid,
    this.vpa,
    required this.uniqueId,
    required this.fromDate,
    required this.toDate,
    this.availableDate,
    this.expiryDate,
    this.fileUrl,
    this.settlementS3Url,
    required this.createdAt,
    this.fileType,
    required this.fileExist,
  });

  final int id;
  final String tid;
  final String mid;
  final String? vpa;
  final String uniqueId;
  final String fromDate;
  final String toDate;
  final String? availableDate;
  final String? expiryDate;
  final String? fileUrl;
  final String? settlementS3Url;
  final int createdAt;
  final String? fileType;
  final bool fileExist;

  factory SettlementReport.fromJson(Json j) => SettlementReport(
    id: intOr(j, 'id'),
    tid: strOr(j, 'tid'),
    mid: strOr(j, 'mid'),
    vpa: str(j, 'vpa'),
    uniqueId: strOr(j, 'uniqueId'),
    fromDate: strOr(j, 'fromDate'),
    toDate: strOr(j, 'toDate'),
    availableDate: str(j, 'availableDate'),
    expiryDate: str(j, 'expiryDate'),
    fileUrl: str(j, 'fileUrl'),
    settlementS3Url: str(j, 'settlementS3Url'),
    createdAt: intOr(j, 'createdAt'),
    fileType: str(j, 'fileType'),
    fileExist: boolOr(j, 'fileExist'),
  );
}

class Ticket {
  const Ticket({
    required this.id,
    required this.createdAt,
    required this.ticketNumber,
    required this.ticketDueDate,
    required this.ticketTitle,
    required this.ticketDetails,
    this.mid,
    this.tid,
    this.attachments,
    required this.status,
    this.justification,
    required this.vpa,
    this.raisedByName,
    this.raisedByRole,
  });

  final int id;
  final String createdAt;
  final String ticketNumber;
  final int ticketDueDate;
  final String ticketTitle;
  final String ticketDetails;
  final String? mid;
  final String? tid;
  final String? attachments;
  final String status;
  final String? justification;
  final String vpa;
  final String? raisedByName;
  final String? raisedByRole;

  factory Ticket.fromJson(Json j) => Ticket(
    id: intOr(j, 'id'),
    createdAt: strOr(j, 'createdAt'),
    ticketNumber: strOr(j, 'ticketNumber'),
    ticketDueDate: intOr(j, 'ticketDueDate'),
    ticketTitle: strOr(j, 'ticketTitle'),
    ticketDetails: strOr(j, 'ticketDetails'),
    mid: str(j, 'mid'),
    tid: str(j, 'tid'),
    attachments: str(j, 'attachments'),
    status: strOr(j, 'status'),
    justification: str(j, 'justification'),
    vpa: strOr(j, 'vpa'),
    raisedByName: str(asJson(j['raisedBy']), 'name'),
    raisedByRole: str(asJson(j['raisedBy']), 'role'),
  );
}

class IssueType {
  const IssueType({required this.id, required this.issueType, required this.description, required this.active});
  final int id;
  final int issueType;
  final String description;
  final bool active;

  factory IssueType.fromJson(Json j) => IssueType(
    id: intOr(j, 'id'),
    issueType: intOr(j, 'issueType'),
    description: strOr(j, 'description'),
    active: boolOr(j, 'active'),
  );

  @override
  String toString() => description;
}
