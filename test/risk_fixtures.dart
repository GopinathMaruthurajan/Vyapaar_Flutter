import 'dart:convert';

import 'package:dio/dio.dart';

class FakeRiskServer implements HttpClientAdapter {
  FakeRiskServer({this.unauthorizedOnce = false});

  bool unauthorizedOnce;
  final calls = <String>[];

  final activities = <Map<dynamic, dynamic>>[];
  final auth = <String?>[];
  int tokensIssued = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? _) async {
    final q = o.uri.query;
    final path = o.uri.path.replaceFirst('/v1/merchant/risk/', '');
    calls.add('${o.method} $path${q.isEmpty ? '' : '?$q'}');
    if (path == 'dev/token') {
      tokensIssued++;
      final mid = '${(o.data as Map?)?['merchantId'] ?? 'M1'}';
      return _json({'expiresInHours': 12, 'merchantId': mid, 'tokenType': 'Bearer', 'token': 'tok$tokensIssued'});
    }
    auth.add(o.headers['Authorization'] as String?);
    if (unauthorizedOnce) {
      unauthorizedOnce = false;
      return _json({'code': 'UNAUTHORIZED', 'message': 'Token expired'}, 401);
    }
    if (path == 'activity') {
      activities.add(o.data as Map);
      return _json({'activityId': 'ACT1', 'recorded': true});
    }
    if (path == 'notifications') {
      return _json({
        'page': 0,
        'size': 50,
        'totalElements': 1,
        'items': [
          {
            'notificationId': 'N1',
            'title': 'Documents required',
            'message': 'Upload documents for the risk held amount',
            'caseId': 'RH1',
            'createdOn': '2026-11-12T10:30:00+05:30',
            'read': false,
            'ctaLabel': 'View Risk',
          },
        ],
      });
    }
    if (path == 'reminder-popup') {
      return _json({'success': true, 'code': 'NO_PENDING_REMINDER', 'message': 'Nothing', 'data': null});
    }
    if (path == 'master-data') {
      return _json({
        'refundReasons': [
          {'code': 'DUPLICATE', 'label': 'Duplicate transaction'},
        ],
        'upload': {'maxFileSizeMB': 5, 'maxFilesPerDocument': 5},
        'documentTypes': [
          {'code': 'BANK_STATEMENT', 'name': 'Bank Statement (6 months)'},
        ],
      });
    }
    if (path == 'cases' && o.uri.queryParameters['status'] == 'APPROVED,COMPLETED') {
      return _json({'success': true, 'code': 'NO_RISK_CASES', 'message': 'No cases', 'data': null});
    }
    if (path == 'cases') return _json(o.uri.queryParameters['page'] == '1' ? casesPage2 : casesPage1);
    if (path == 'cases/RH1') return _json(caseDetail);
    if (path == 'cases/RH5') return _json(caseDetailByStepNo);
    if (path == 'cases/RH6') return _json(caseDetailExpired);
    if (path == 'cases/RH7') return _json(caseDetailClosed);
    if (path == 'cases/MISSING') return _json({'code': 'CASE_NOT_FOUND', 'message': 'Risk case not found'}, 404);
    return _json({
      'success': true,
      'code': 'OK',
      'message': 'done',
      'data': {'ok': true},
    });
  }

  static ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

final casesPage1 = {
  'page': 0,
  'totalPages': 2,
  'totalElements': 4,
  'groups': [
    {
      'label': 'Today',
      'date': '2026-11-04',
      'cases': [
        {
          'caseId': 'RH1',
          'holdType': 'RISK_HOLD',
          'terminalId': '16778559',
          'amount': 620000,
          'status': 'ACTION_PENDING',
          'statusLabel': 'Action Pending',
          'statusColor': 'RED',
          'reason': 'Same card used multiple times',
          'actionLabel': 'Upload Document',
          'showUploadButton': true,
          'daysLeft': 4,
        },
        {
          'caseId': 'CB1',
          'holdType': 'CHARGEBACK',
          'terminalId': '16778559',
          'amount': 34800,
          'status': 'IN_REVIEW',
          'statusLabel': 'In Review',
          'statusColor': 'YELLOW',
          'reason': 'Cardholder disputes the transaction',
          'eta': '2026-11-05T13:03:00+05:30',
        },
      ],
    },
    {
      'label': '20 Apr 2026',
      'date': '2026-04-20',
      'cases': [
        {
          'caseId': 'RH2',
          'holdType': 'RISK_HOLD',
          'terminalId': '40578667',
          'amount': 99900,
          'status': 'APPROVED',
          'statusLabel': 'Approved',
          'statusColor': 'GREEN',
          'reason': 'High value transaction',
        },
      ],
    },
  ],
};

final casesPage2 = {
  'page': 1,
  'totalPages': 2,
  'groups': [
    {
      'label': '20 Apr 2026',
      'date': '2026-04-20',
      'cases': [
        {
          'caseId': 'RH3',
          'holdType': 'RISK_HOLD',
          'terminalId': '40578667',
          'amount': 1000,
          'status': 'EXPIRED',
          'statusLabel': 'Expired',
          'statusColor': 'RED',
          'reason': 'No documents',
          'daysLeft': 0,
        },
      ],
    },
    {
      'label': '10 Apr 2026',
      'date': '2026-04-10',
      'cases': [
        {
          'caseId': 'RH4',
          'holdType': 'RISK_HOLD',
          'terminalId': '40578667',
          'amount': 5000,
          'status': 'ON_HOLD',
          'statusLabel': 'On Hold',
          'statusColor': 'YELLOW',
          'reason': 'Docs mismatch',
        },
      ],
    },
  ],
};

const _invoice = {
  'documentCode': 'INVOICE',
  'documentName': 'Invoice',
  'mandatory': true,
  'status': 'UPLOADED',
  'uploadAllowed': true,
  'attachments': [
    {'attachmentId': 'A1', 'fileName': 'invoice_oct.pdf', 'remarks': 'October invoice', 'removable': true},
  ],
};

final caseDetail = {
  'caseId': 'RH1',
  'holdType': 'CHARGEBACK',
  'status': 'ACTION_PENDING',
  'statusLabel': 'Action Pending',
  'statusColor': 'RED',
  'header': {
    'terminalId': '16778559',
    'daysLeft': 4,
    'deadlineLabel': '4 Days Left',
    'showDaysLeft': true,
    'maxHoldDays': 90,
  },
  'chargebackBanner': {'raisedOn': '2026-10-29T13:03:00+05:30', 'documentDueBy': '2026-11-08T23:59:59+05:30'},
  'holdDetails': {
    'amount': 620000,
    'transactionDateTime': '2026-10-29T13:03:00+05:30',
    'terminalId': '16778559',
    'holdType': 'CHARGEBACK',
    'holdTypeLabel': 'Chargeback',
    'transactionType': 'CARD_SALE',
    'reason': 'Same card used multiple times',
  },
  'documents': {'uploadEnabled': true, 'daysLeft': 4},
  'actions': {
    'uploadDocument': {'visible': true, 'enabled': true},
    'requestSettlement': {'visible': true, 'enabled': true},
    'cardHolderRefund': {'visible': true, 'enabled': true},
  },
  'timeline': [
    {
      'stepNo': 4,
      'stepType': 'ADDITIONAL_DOCUMENTS_REQUIRED',
      'description': 'Additional documents requested by Risk team',
      'documents': [
        {
          'documentCode': 'CARD_HOLDER_DECLARATION',
          'documentName': 'Card Holder Declaration',
          'mandatory': true,
          'status': 'NO_UPLOADS',
          'uploadAllowed': true,
        },
      ],
    },
    {
      'stepNo': 2,
      'stepType': 'DOCUMENT_COLLECTION',
      'description': 'You have 4 days left to upload the documents',
      'documents': [_invoice],
    },
    {
      'stepNo': 3,
      'stepType': 'DOCUMENTS_REJECTED',
      'description': 'Documents rejected by Risk team. Kindly check the reason below and re-upload the documents',
      'documents': [
        {
          'documentCode': 'CHARGE_SLIP',
          'documentName': 'Charge Slip',
          'mandatory': true,
          'status': 'REJECTED',
          'uploadAllowed': true,
          'opsRemarks': 'Not clear - Slip unreadable',
          'rejectedOn': '2026-11-01T10:00:00+05:30',
          'rejectedAttachments': [
            {'attachmentId': 'R1', 'fileName': 'slip_old.jpg'},
          ],
        },
      ],
    },
  ],
};

final caseDetailByStepNo = {
  'caseId': 'RH5',
  'holdType': 'RISK_HOLD',
  'status': 'ACTION_PENDING',
  'statusColor': 'RED',
  'header': {'terminalId': '16778559', 'deadlineLabel': '3 Days Left', 'showDaysLeft': true},
  'holdDetails': {'amount': 100000, 'terminalId': '16778559', 'holdType': 'RISK_HOLD'},
  'documents': {
    'requested': [
      {'documentCode': 'INVOICE', 'documentName': 'Invoice', 'status': 'NO_UPLOADS', 'stepNo': 2},
      {'documentCode': 'ID_PROOF', 'documentName': 'ID Proof', 'status': 'NO_UPLOADS', 'stepNo': 4},
    ],
  },
  'actions': {
    'uploadDocument': {'visible': true, 'enabled': true},
  },
  'timeline': [
    {'stepNo': 2, 'stepType': 'DOCUMENT_COLLECTION', 'description': 'Upload documents'},
    {'stepNo': 4, 'stepType': 'ADDITIONAL_DOCUMENTS_REQUIRED', 'description': 'More documents needed'},
  ],
};

final caseDetailExpired = {
  'caseId': 'RH6',
  'holdType': 'RISK_HOLD',
  'status': 'EXPIRED',
  'header': {'terminalId': '16778559', 'deadlineLabel': 'Expired', 'showDaysLeft': true, 'isExpired': true},
  'holdDetails': {'amount': 100000, 'terminalId': '16778559', 'holdType': 'RISK_HOLD'},
  'documents': {'uploadEnabled': true, 'daysLeft': 0},
  'actions': {
    'uploadDocument': {'visible': true, 'enabled': true},
    'requestSettlement': {'visible': true, 'enabled': true},
    'cardHolderRefund': {'visible': true, 'enabled': false},
  },
  'timeline': [
    {
      'stepNo': 2,
      'stepType': 'DOCUMENT_COLLECTION',
      'documents': [
        {'documentCode': 'INVOICE', 'documentName': 'Invoice', 'mandatory': true, 'uploadAllowed': true},
        {'documentCode': 'ID_PROOF', 'documentName': 'ID Proof', 'mandatory': false, 'uploadAllowed': true},
        {'documentCode': 'OTHER', 'documentName': 'Other', 'uploadAllowed': true},
      ],
    },
    {'stepNo': 3, 'stepType': 'EXPIRED', 'description': 'Time limit is over'},
    {'stepNo': 4, 'stepType': 'CLOSURE_NOTICE', 'description': '120 days completed'},
  ],
};

final caseDetailClosed = {
  'caseId': 'RH7',
  'holdType': 'RISK_HOLD',
  'status': 'IN_REVIEW',
  'documents': {
    'uploadEnabled': false,
    'requested': [
      {'documentCode': 'INVOICE', 'documentName': 'Invoice', 'uploadAllowed': true},
      {'documentCode': 'BANK_STATEMENT', 'uploadAllowed': true},
    ],
  },
  'actions': {
    'uploadDocument': {'visible': true, 'enabled': true},
    'requestSettlement': {'visible': true, 'enabled': false, 'disabledReason': 'Upload Invoice to continue'},
  },
  'timeline': [
    {'stepNo': 2, 'stepType': 'DOCUMENT_COLLECTION'},
  ],
};
