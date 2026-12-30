import 'package:intl/intl.dart';

import '../models/json.dart';


const holdTypeChargeback = 'CHARGEBACK';
const docChrSupporting = 'CHR_SUPPORTING_DOC';
const contextRequestSettlement = 'REQUEST_SETTLEMENT';
const contextCardHolderRefund = 'CARD_HOLDER_REFUND';

// ---------------------------------------------------------------- master data

class RiskCodeLabel {
  const RiskCodeLabel({this.code, this.label, this.color});

  final String? code;
  final String? label;
  final String? color;

  factory RiskCodeLabel.fromJson(Json j) =>
      RiskCodeLabel(code: str(j, 'code'), label: str(j, 'label'), color: str(j, 'color'));
}

class RiskUploadRules {
  const RiskUploadRules({this.maxFileSizeMB, this.maxFilesPerDocument, this.allowedMimeTypes});

  final int? maxFileSizeMB;
  final int? maxFilesPerDocument;
  final List<String>? allowedMimeTypes;

  factory RiskUploadRules.fromJson(Json j) => RiskUploadRules(
    maxFileSizeMB: intOrNull(j, 'maxFileSizeMB'),
    maxFilesPerDocument: intOrNull(j, 'maxFilesPerDocument'),
    allowedMimeTypes: j['allowedMimeTypes'] == null ? null : stringList(j['allowedMimeTypes']),
  );
}

class RiskMasterData {
  const RiskMasterData({this.refundReasons, this.upload, this.reviewEtaHours, this.documentNames = const {}});

  final List<RiskCodeLabel>? refundReasons;
  final RiskUploadRules? upload;
  final int? reviewEtaHours;

  final Map<String, String> documentNames;

  factory RiskMasterData.fromJson(Json j) => RiskMasterData(
    refundReasons: listOf(j['refundReasons'], RiskCodeLabel.fromJson),
    upload: j['upload'] is Map ? RiskUploadRules.fromJson(asJson(j['upload'])) : null,
    reviewEtaHours: intOrNull(j, 'reviewEtaHours'),
    documentNames: {
      for (final t in listOf(j['documentTypes'], (Json t) => t))
        if ((str(t, 'code') ?? str(t, 'documentCode'), str(t, 'name')) case (final code?, final name?)) code: name,
    },
  );
}

// ------------------------------------------------------------------- reminder

class RiskReminderPopup {
  const RiskReminderPopup({
    this.showPopup,
    this.popupId,
    this.notificationId,
    this.title,
    this.message,
    this.closable,
    this.dismissOnOutsideTap,
    this.ctaLabel,
  });

  final bool? showPopup;
  final String? popupId;
  final String? notificationId;
  final String? title;
  final String? message;
  final bool? closable;
  final bool? dismissOnOutsideTap;
  final String? ctaLabel;

  factory RiskReminderPopup.fromJson(Json j) => RiskReminderPopup(
    showPopup: boolOrNull(j, 'showPopup'),
    popupId: str(j, 'popupId'),
    notificationId: str(j, 'notificationId'),
    title: str(j, 'title'),
    message: str(j, 'message'),
    closable: boolOrNull(j, 'closable'),
    dismissOnOutsideTap: boolOrNull(j, 'dismissOnOutsideTap'),
    ctaLabel: str(j, 'ctaLabel'),
  );
}

// ------------------------------------------------------------------ case list

class RiskCaseListResponse {
  const RiskCaseListResponse({this.page, this.totalElements, this.totalPages, this.groups = const []});

  final int? page;
  final int? totalElements;
  final int? totalPages;
  final List<RiskCaseGroup> groups;

  factory RiskCaseListResponse.fromJson(Json j) => RiskCaseListResponse(
    page: intOrNull(j, 'page'),
    totalElements: intOrNull(j, 'totalElements'),
    totalPages: intOrNull(j, 'totalPages'),
    groups: listOf(j['groups'], RiskCaseGroup.fromJson),
  );
}

class RiskCaseGroup {
  const RiskCaseGroup({this.label, this.date, this.cases = const []});

  final String? label;

  final String? date;
  final List<RiskCaseSummary> cases;

  factory RiskCaseGroup.fromJson(Json j) =>
      RiskCaseGroup(label: str(j, 'label'), date: str(j, 'date'), cases: listOf(j['cases'], RiskCaseSummary.fromJson));
}

class RiskCaseSummary {
  const RiskCaseSummary({
    this.caseId,
    this.holdType,
    this.terminalId,
    this.rrn,
    this.amount,
    this.status,
    this.statusLabel,
    this.statusColor,
    this.reason,
    this.action,
    this.actionLabel,
    this.showUploadButton,
    this.daysLeft,
    this.deadline,
    this.eta,
  });

  final String? caseId;
  final String? holdType;
  final String? terminalId;
  final String? rrn;

  final int? amount;
  final String? status;
  final String? statusLabel;
  final String? statusColor;
  final String? reason;
  final String? action;
  final String? actionLabel;
  final bool? showUploadButton;
  final int? daysLeft;
  final String? deadline;
  final String? eta;

  bool get isChargeback => holdType?.toUpperCase() == holdTypeChargeback;

  factory RiskCaseSummary.fromJson(Json j) => RiskCaseSummary(
    caseId: str(j, 'caseId'),
    holdType: str(j, 'holdType'),
    terminalId: str(j, 'terminalId'),
    rrn: str(j, 'rrn'),
    amount: intOrNull(j, 'amount'),
    status: str(j, 'status'),
    statusLabel: str(j, 'statusLabel'),
    statusColor: str(j, 'statusColor'),
    reason: str(j, 'reason'),
    action: str(j, 'action'),
    actionLabel: str(j, 'actionLabel'),
    showUploadButton: boolOrNull(j, 'showUploadButton'),
    daysLeft: intOrNull(j, 'daysLeft'),
    deadline: str(j, 'deadline'),
    eta: str(j, 'eta'),
  );
}

// ---------------------------------------------------------------- case detail

class RiskCaseDetail {
  const RiskCaseDetail({
    this.caseId,
    this.holdType,
    this.status,
    this.statusLabel,
    this.statusColor,
    this.header,
    this.chargebackBanner,
    this.timeExtensionPopup,
    this.settlementFailureAlert,
    this.holdDetails,
    this.documents,
    this.actions,
    this.outcome,
    this.completed,
    this.timeline = const [],
  });

  final String? caseId;
  final String? holdType;
  final String? status;
  final String? statusLabel;
  final String? statusColor;
  final RiskCaseHeader? header;
  final RiskChargebackBanner? chargebackBanner;
  final RiskTimeExtensionPopup? timeExtensionPopup;
  final RiskSettlementFailure? settlementFailureAlert;
  final RiskHoldDetails? holdDetails;
  final RiskCaseDocuments? documents;
  final RiskCaseActions? actions;
  final RiskOutcome? outcome;
  final bool? completed;
  final List<RiskTimelineStep> timeline;

  bool get isChargeback => holdType?.toUpperCase() == holdTypeChargeback;

  factory RiskCaseDetail.fromJson(Json j) {
    T? obj<T>(String k, T Function(Json) f) => j[k] is Map ? f(asJson(j[k])) : null;
    return RiskCaseDetail(
      caseId: str(j, 'caseId'),
      holdType: str(j, 'holdType'),
      status: str(j, 'status'),
      statusLabel: str(j, 'statusLabel'),
      statusColor: str(j, 'statusColor'),
      header: obj('header', RiskCaseHeader.fromJson),
      chargebackBanner: obj('chargebackBanner', RiskChargebackBanner.fromJson),
      timeExtensionPopup: obj('timeExtensionPopup', RiskTimeExtensionPopup.fromJson),
      settlementFailureAlert: obj('settlementFailureAlert', RiskSettlementFailure.fromJson),
      holdDetails: obj('holdDetails', RiskHoldDetails.fromJson),
      documents: obj('documents', RiskCaseDocuments.fromJson),
      actions: obj('actions', RiskCaseActions.fromJson),
      outcome: obj('outcome', RiskOutcome.fromJson),
      completed: boolOrNull(j, 'completed'),
      timeline: listOf(j['timeline'], RiskTimelineStep.fromJson),
    );
  }
}

class RiskCaseHeader {
  const RiskCaseHeader({
    this.terminalId,
    this.daysLeft,
    this.deadlineLabel,
    this.showDaysLeft,
    this.isExpired,
    this.maxHoldDays,
  });

  final String? terminalId;
  final int? daysLeft;
  final String? deadlineLabel;
  final bool? showDaysLeft;
  final bool? isExpired;

  final int? maxHoldDays;

  factory RiskCaseHeader.fromJson(Json j) => RiskCaseHeader(
    terminalId: str(j, 'terminalId'),
    daysLeft: intOrNull(j, 'daysLeft'),
    deadlineLabel: str(j, 'deadlineLabel'),
    showDaysLeft: boolOrNull(j, 'showDaysLeft'),
    isExpired: boolOrNull(j, 'isExpired'),
    maxHoldDays: intOrNull(j, 'maxHoldDays'),
  );
}

class RiskChargebackBanner {
  const RiskChargebackBanner({this.raisedOn, this.documentDueBy, this.daysLeft, this.reason});

  final String? raisedOn;
  final String? documentDueBy;
  final int? daysLeft;
  final String? reason;

  factory RiskChargebackBanner.fromJson(Json j) => RiskChargebackBanner(
    raisedOn: str(j, 'raisedOn'),
    documentDueBy: str(j, 'documentDueBy'),
    daysLeft: intOrNull(j, 'daysLeft'),
    reason: str(j, 'reason'),
  );
}

class RiskTimeExtensionPopup {
  const RiskTimeExtensionPopup({this.extensionId, this.title, this.message, this.ctaLabel, this.newDeadline});

  final String? extensionId;
  final String? title;
  final String? message;
  final String? ctaLabel;
  final String? newDeadline;

  factory RiskTimeExtensionPopup.fromJson(Json j) => RiskTimeExtensionPopup(
    extensionId: str(j, 'extensionId'),
    title: str(j, 'title'),
    message: str(j, 'message'),
    ctaLabel: str(j, 'ctaLabel'),
    newDeadline: str(j, 'newDeadline'),
  );
}

class RiskSettlementFailure {
  const RiskSettlementFailure({this.message, this.reasonCode, this.buttons = const []});

  final String? message;
  final String? reasonCode;
  final List<String> buttons;

  factory RiskSettlementFailure.fromJson(Json j) => RiskSettlementFailure(
    message: str(j, 'message'),
    reasonCode: str(j, 'reasonCode'),
    buttons: stringList(j['buttons']),
  );
}

class RiskHoldDetails {
  const RiskHoldDetails({
    this.amount,
    this.transactionDateTime,
    this.holdDateTime,
    this.terminalId,
    this.holdType,
    this.holdTypeLabel,
    this.transactionType,
    this.reason,
  });

  final int? amount;
  final String? transactionDateTime;
  final String? holdDateTime;
  final String? terminalId;
  final String? holdType;
  final String? holdTypeLabel;
  final String? transactionType;
  final String? reason;

  factory RiskHoldDetails.fromJson(Json j) => RiskHoldDetails(
    amount: intOrNull(j, 'amount'),
    transactionDateTime: str(j, 'transactionDateTime'),
    holdDateTime: str(j, 'holdDateTime'),
    terminalId: str(j, 'terminalId'),
    holdType: str(j, 'holdType'),
    holdTypeLabel: str(j, 'holdTypeLabel'),
    transactionType: str(j, 'transactionType'),
    reason: str(j, 'reason'),
  );
}

class RiskCaseDocuments {
  const RiskCaseDocuments({
    this.uploadEnabled,
    this.daysLeft,
    this.submissionDeadline,
    this.message,
    this.requested = const [],
  });

  final bool? uploadEnabled;
  final int? daysLeft;
  final String? submissionDeadline;
  final String? message;
  final List<RiskRequestedDocument> requested;

  factory RiskCaseDocuments.fromJson(Json j) => RiskCaseDocuments(
    uploadEnabled: boolOrNull(j, 'uploadEnabled'),
    daysLeft: intOrNull(j, 'daysLeft'),
    submissionDeadline: str(j, 'submissionDeadline'),
    message: str(j, 'message'),
    requested: listOf(j['requested'], RiskRequestedDocument.fromJson),
  );
}

class RiskRequestedDocument {
  const RiskRequestedDocument({
    this.documentCode,
    this.documentName,
    this.mandatory,
    this.status,
    this.opsRemarks,
    this.rejectedOn,
    this.requestRound,
    this.templateAvailable,
    this.attachments = const [],
    this.rejectedAttachments = const [],
    this.uploadAllowed,
    this.stepNo,
  });

  final String? documentCode;
  final String? documentName;
  final bool? mandatory;

  final String? status;

  final String? opsRemarks;
  final String? rejectedOn;
  final int? requestRound;
  final bool? templateAvailable;
  final List<RiskAttachment> attachments;

  final List<RiskAttachment> rejectedAttachments;

  final bool? uploadAllowed;

  final int? stepNo;

  String displayName([Map<String, String> names = const {}]) =>
      documentName ?? names[documentCode] ?? prettifyCode(documentCode);

  factory RiskRequestedDocument.fromJson(Json j) => RiskRequestedDocument(
    documentCode: str(j, 'documentCode'),
    documentName: str(j, 'documentName'),
    mandatory: boolOrNull(j, 'mandatory'),
    status: str(j, 'status'),
    opsRemarks: str(j, 'opsRemarks'),
    rejectedOn: str(j, 'rejectedOn'),
    requestRound: intOrNull(j, 'requestRound'),
    templateAvailable: boolOrNull(j, 'templateAvailable'),
    attachments: listOf(j['attachments'], RiskAttachment.fromJson),
    rejectedAttachments: listOf(j['rejectedAttachments'], RiskAttachment.fromJson),
    uploadAllowed: boolOrNull(j, 'uploadAllowed'),
    stepNo: intOrNull(j, 'stepNo'),
  );
}

class RiskAttachment {
  const RiskAttachment({this.attachmentId, this.fileName, this.mimeType, this.remarks, this.removable});

  final String? attachmentId;
  final String? fileName;
  final String? mimeType;
  final String? remarks;
  final bool? removable;

  factory RiskAttachment.fromJson(Json j) => RiskAttachment(
    attachmentId: str(j, 'attachmentId'),
    fileName: str(j, 'fileName'),
    mimeType: str(j, 'mimeType'),
    remarks: str(j, 'remarks'),
    removable: boolOrNull(j, 'removable'),
  );
}

class RiskActionState {
  const RiskActionState({this.visible, this.enabled, this.disabledReason});

  final bool? visible;
  final bool? enabled;
  final String? disabledReason;

  factory RiskActionState.fromJson(Json j) => RiskActionState(
    visible: boolOrNull(j, 'visible'),
    enabled: boolOrNull(j, 'enabled'),
    disabledReason: str(j, 'disabledReason'),
  );
}

class RiskCaseActions {
  const RiskCaseActions({this.uploadDocument, this.requestSettlement, this.cardHolderRefund});

  final RiskActionState? uploadDocument;
  final RiskActionState? requestSettlement;
  final RiskActionState? cardHolderRefund;

  factory RiskCaseActions.fromJson(Json j) {
    RiskActionState? s(String k) => j[k] is Map ? RiskActionState.fromJson(asJson(j[k])) : null;
    return RiskCaseActions(
      uploadDocument: s('uploadDocument'),
      requestSettlement: s('requestSettlement'),
      cardHolderRefund: s('cardHolderRefund'),
    );
  }
}

class RiskOutcome {
  const RiskOutcome({this.decision, this.decisionLabel, this.decidedOn, this.message});

  final String? decision;
  final String? decisionLabel;
  final String? decidedOn;
  final String? message;

  factory RiskOutcome.fromJson(Json j) => RiskOutcome(
    decision: str(j, 'decision'),
    decisionLabel: str(j, 'decisionLabel'),
    decidedOn: str(j, 'decidedOn'),
    message: str(j, 'message'),
  );
}

class RiskTimelineStep {
  const RiskTimelineStep({
    this.stepNo,
    this.stepType,
    this.title,
    this.description,
    this.status,
    this.occurredOn,
    this.eta,
    this.uploadEnabled,
    this.documents,
    this.remarks,
  });

  final int? stepNo;
  final String? stepType;
  final String? title;
  final String? description;
  final String? status;
  final String? occurredOn;
  final String? eta;

  final bool? uploadEnabled;

  final List<RiskRequestedDocument>? documents;

  final String? remarks;

  factory RiskTimelineStep.fromJson(Json j) => RiskTimelineStep(
    stepNo: intOrNull(j, 'stepNo'),
    stepType: str(j, 'stepType'),
    title: str(j, 'title'),
    description: str(j, 'description'),
    status: str(j, 'status'),
    occurredOn: str(j, 'occurredOn'),
    eta: str(j, 'eta'),
    uploadEnabled: boolOrNull(j, 'uploadEnabled'),
    documents: j['documents'] is List ? listOf(j['documents'], RiskRequestedDocument.fromJson) : null,
    remarks: str(j, 'remarks'),
  );
}

// -------------------------------------------------------------- notifications

class RiskNotificationsResponse {
  const RiskNotificationsResponse({this.page, this.size, this.totalElements, this.items = const []});

  final int? page;
  final int? size;
  final int? totalElements;
  final List<RiskNotificationItem> items;

  factory RiskNotificationsResponse.fromJson(Json j) => RiskNotificationsResponse(
    page: intOrNull(j, 'page'),
    size: intOrNull(j, 'size'),
    totalElements: intOrNull(j, 'totalElements'),
    items: listOf(j['items'], RiskNotificationItem.fromJson),
  );
}

class RiskNotificationItem {
  const RiskNotificationItem({
    required this.notificationId,
    this.title,
    this.message,
    this.caseId,
    this.createdOn,
    this.read = false,
    this.ctaLabel,
  });

  final String notificationId;
  final String? title;
  final String? message;
  final String? caseId;
  final String? createdOn;
  final bool read;
  final String? ctaLabel;

  RiskNotificationItem asRead() => RiskNotificationItem(
    notificationId: notificationId,
    title: title,
    message: message,
    caseId: caseId,
    createdOn: createdOn,
    read: true,
    ctaLabel: ctaLabel,
  );

  factory RiskNotificationItem.fromJson(Json j) => RiskNotificationItem(
    notificationId: strOr(j, 'notificationId'),
    title: str(j, 'title'),
    message: str(j, 'message'),
    caseId: str(j, 'caseId'),
    createdOn: str(j, 'createdOn'),
    read: boolOr(j, 'read'),
    ctaLabel: str(j, 'ctaLabel'),
  );
}

// ---------------------------------------------------------- write responses

class RiskUploadResponse {
  const RiskUploadResponse({this.documentStatus, this.attachments = const []});

  final String? documentStatus;
  final List<RiskAttachment> attachments;

  factory RiskUploadResponse.fromJson(Json j) => RiskUploadResponse(
    documentStatus: str(j, 'documentStatus'),
    attachments: listOf(j['attachments'], RiskAttachment.fromJson),
  );
}

class RiskViewLink {
  const RiskViewLink({this.fileName, this.viewUrl, this.downloadUrl});

  final String? fileName;
  final String? viewUrl;
  final String? downloadUrl;

  factory RiskViewLink.fromJson(Json j) =>
      RiskViewLink(fileName: str(j, 'fileName'), viewUrl: str(j, 'viewUrl'), downloadUrl: str(j, 'downloadUrl'));
}

class RiskTemplateLink {
  const RiskTemplateLink({this.fileName, this.downloadUrl});

  final String? fileName;
  final String? downloadUrl;

  factory RiskTemplateLink.fromJson(Json j) =>
      RiskTemplateLink(fileName: str(j, 'fileName'), downloadUrl: str(j, 'downloadUrl'));
}

// -------------------------------------------------------------------- helpers

String prettifyCode(String? code) => (code ?? '')
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
    .join(' ');

final _rupees = NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: 2);

String riskAmount(int? paise) => _rupees.format((paise ?? 0) / 100);

DateTime? riskDate(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  return DateTime.tryParse(iso)?.toLocal();
}

String _ordinal(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
}

String riskDay(DateTime d) => '${_ordinal(d.day)} ${DateFormat('MMM yyyy').format(d)}';

String riskTime(DateTime d) => DateFormat('hh:mm a').format(d);

String riskDayOf(String? iso) => riskDate(iso) == null ? '-' : riskDay(riskDate(iso)!);
