import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_shell.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_api.dart';
import '../../data/risk/risk_models.dart';
import '../../data/risk/risk_push.dart';
import 'risk_document_viewer.dart';
import 'risk_case_args.dart';
import 'risk_upload_dialog.dart';
import 'risk_widgets.dart';

class RiskCaseScreen extends ConsumerStatefulWidget {
  const RiskCaseScreen({super.key, required this.args});
  final RiskCaseArgs args;

  @override
  ConsumerState<RiskCaseScreen> createState() => _RiskCaseScreenState();
}

const _onyx = AppColors.onyx;
const _red = AppColors.bostonUniversityRed;
const _orange = AppColors.vividTangelo;

class _RiskCaseScreenState extends ConsumerState<RiskCaseScreen> with WidgetsBindingObserver {
  RiskCaseDetail? _d;
  bool _loading = true;

  bool _busy = false;

  String? _shownExtensionId;
  bool _shownSettlementFailure = false;

  late final StreamSubscription<String> _pushes;

  String get _caseId => widget.args.caseId;
  RiskApi get _api => ref.read(riskApiProvider);
  String _nameOf(RiskRequestedDocument doc) => doc.displayName(_api.masterData?.documentNames ?? const {});

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api.loadMasterData().then((_) {
      if (mounted) setState(() {}); // document names
    });
    _load();
    _trackViewed();
    _pushes = riskCaseChanges.stream.listen((id) {
      if (id.toLowerCase() == _caseId.toLowerCase()) _load();
    });
  }

  Future<void> _trackViewed() async {
    if (_caseId.isEmpty) return;
    final r = await _api.activity(RiskActivityEvent.riskDetailViewed, widget.args.source, caseId: _caseId);
    if (r case RiskError(:final message)) debugPrint('RISK_DETAIL_VIEWED not recorded for $_caseId: $message');
  }

  @override
  void dispose() {
    _pushes.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await _api.caseDetail(_caseId);
    if (!mounted) return;
    setState(() => _loading = false);
    switch (r) {
      case RiskSuccess(:final data):
        setState(() => _d = data);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showPopups(data);
        });
      case RiskEmpty(:final message):
        AppToast.error(message ?? 'Risk case not found');
      case RiskError(:final message):
        AppToast.error(message);
    }
  }

  Future<void> _write(
    Future<RiskResult<Object?>> Function() call, {
    String? success,
    bool emptyIsSuccess = true,
  }) async {
    setState(() => _busy = true);
    final r = await call();
    if (!mounted) return;
    setState(() => _busy = false);
    if (r case RiskError(:final message)) return AppToast.error(message);
    if (success != null && (r is RiskSuccess || emptyIsSuccess)) AppToast.success(success);
    await _load();
  }

  // ------------------------------------------------------------------ pop-ups

  Future<void> _showPopups(RiskCaseDetail d) async {
    final ext = d.timeExtensionPopup;
    final extId = ext?.extensionId;
    if (ext != null && extId != null && _shownExtensionId != extId) {
      _shownExtensionId = extId;
      await showRiskInfoDialog(
        context,
        icon: RiskIcon.timeExtension.build(size: 24),
        title: ext.title ?? 'Time Extension',
        message: ext.message ?? '',
        positiveText: ext.ctaLabel ?? 'Continue',
        dismissible: false,
        onPositive: () async {
          await _api.acknowledgeExtension(_caseId, extId);
          if (mounted) await _load();
        },
      );
    }
    final fail = d.settlementFailureAlert;
    if (fail != null && !_shownSettlementFailure && mounted) {
      _shownSettlementFailure = true;
      await showRiskInfoDialog(
        context,
        icon: Container(
          width: 22,
          height: 22,
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(color: _red, shape: BoxShape.circle),
          child: RiskIcon.alert.build(size: 14, color: AppColors.white),
        ),
        title: 'Settlement failed',
        message: fail.message ?? 'We could not process the settlement to your account',
        positiveText: 'OK',
      );
    }
  }

  // ------------------------------------------------------------------ actions

  List<String> _missingMandatory(RiskCaseDetail d) {
    final seen = <String>{};
    return [
      for (final doc in _allStepDocuments(d))
        if (doc.mandatory == true &&
            _uploadAllowed(doc) &&
            doc.attachments.isEmpty &&
            seen.add(doc.documentCode ?? doc.documentName ?? ''))
          _nameOf(doc),
    ];
  }

  Future<void> _requestSettlement() async {
    final d = _d;
    if (d == null) return;
    final settle = d.actions?.requestSettlement;
    final reason = settle?.disabledReason ?? '';
    if (settle?.enabled != true && reason.isNotEmpty) return AppToast.error(reason);
    final missing = _missingMandatory(d);
    if (missing.isNotEmpty) {
      return AppToast.error('Please upload the mandatory documents: ${missing.join(', ')}');
    }
    if (settle?.enabled != true) return AppToast.error('Documents cannot be submitted right now');
    // DUPLICATE_REQUEST comes back empty: already submitted, just reload.
    await _write(
      () => _api.requestSettlement(_caseId),
      success: 'Documents submitted for review',
      emptyIsSuccess: false,
    );
  }

  Future<void> _cardHolderRefund() async {
    final isChargeback = _d?.isChargeback ?? false;
    await showRiskInfoDialog(
      context,
      icon: RiskIcon.tangeloError.build(size: 22),
      title: 'Refund to the Card holder',
      message: 'Are you sure you want to refund the risk held amount to the Card holder?',
      positiveText: 'Confirm',
      negativeText: 'Close',
      onPositive: () async {
        if (await showRiskRefundDialog(context, caseId: _caseId, isChargeback: isChargeback) && mounted) {
          await _load();
        }
      },
    );
  }

  Future<void> _upload(RiskRequestedDocument doc) async {
    final code = doc.documentCode;
    if (code == null) return;
    // Adding more files to a document that already has some: remarks were given on the first upload.
    if (await showRiskUploadDialog(
          context,
          caseId: _caseId,
          documentCode: code,
          documentName: _nameOf(doc),
          hideRemarks: doc.attachments.isNotEmpty,
        ) &&
        mounted) {
      await _load();
    }
  }

  Future<void> _remove(String attachmentId) =>
      _write(() => _api.removeAttachment(_caseId, attachmentId), success: 'Document removed');

  Future<void> _open(String attachmentId, String name) async {
    final r = await _api.viewAttachment(_caseId, attachmentId);
    if (!mounted) return;
    switch (r) {
      case RiskSuccess(:final data):
        final url = data.viewUrl ?? data.downloadUrl;
        if (url != null && url.isNotEmpty) await showRemoteRiskFile(context, name: name, url: url);
      case RiskError(:final message):
        AppToast.error(message);
      case RiskEmpty():
        break;
    }
  }

  Future<void> _editRemarks(String attachmentId, String current) async {
    final controller = TextEditingController(text: current);
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide(color: AppColors.gainsboro),
    );
    // Same card, outlined remarks box and buttons as the upload dialog (Android dialog_edit_risk_remarks).
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Edit Remarks',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 500,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
                decoration: const InputDecoration(
                  hintText: 'Remarks',
                  hintStyle: TextStyle(color: AppColors.sonicSilver),
                  counterText: '',
                  enabledBorder: outline,
                  focusedBorder: outline,
                  border: outline,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  RiskOutlinedButton(label: 'Cancel', onPressed: () => Navigator.pop(ctx)),
                  const SizedBox(width: 12),
                  RiskFilledButton(label: 'Save', onPressed: () => Navigator.pop(ctx, controller.text.trim())),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (saved == null) return;
    await _write(() => _api.updateAttachmentRemarks(_caseId, attachmentId, saved), success: 'Remarks updated');
  }

  Future<void> _downloadTemplate(String documentCode) async {
    setState(() => _busy = true);
    final r = await _api.documentTemplate(_caseId, documentCode);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case RiskSuccess(:final data) when (data.downloadUrl ?? '').isNotEmpty:
        final name = data.fileName ?? '${documentCode}_Template.pdf';
        if (await launchUrl(Uri.parse(data.downloadUrl!), mode: LaunchMode.externalApplication)) {
          AppToast.success('Downloading $name');
        } else {
          AppToast.error('Template not available for this document');
        }
      case RiskError(:final message):
        AppToast.error(message); // e.g. TEMPLATE_NOT_AVAILABLE
      case RiskEmpty(:final message):
        AppToast.error(message ?? 'Template not available for this document');
      default:
        AppToast.error('Template not available for this document');
    }
  }

  // ---------------------------------------------------------------- documents

  static bool _canUpload(RiskRequestedDocument doc) =>
      const {'NO_UPLOADS', 'UPLOADED', 'REJECTED'}.contains(doc.status?.toUpperCase());

  static bool _uploadAllowed(RiskRequestedDocument doc) => doc.uploadAllowed ?? _canUpload(doc);

  static RiskTimelineStep? _documentStep(RiskCaseDetail d) =>
      d.timeline.where((s) => s.stepType?.toUpperCase() == 'DOCUMENT_COLLECTION').firstOrNull ??
      d.timeline.where((s) => s.stepNo == 2).firstOrNull;

  static List<RiskRequestedDocument>? _stepDocuments(RiskCaseDetail d, RiskTimelineStep s) {
    final own = s.documents;
    if (own != null && own.isNotEmpty) return own;
    final no = s.stepNo;
    if (no != null) {
      final byStep = [
        for (final doc in d.documents?.requested ?? const <RiskRequestedDocument>[])
          if (doc.stepNo == no) doc,
      ];
      if (byStep.isNotEmpty) return byStep;
    }
    return own;
  }

  static List<RiskRequestedDocument> _allStepDocuments(RiskCaseDetail d) {
    final fromSteps = [for (final s in d.timeline) ...?s.documents];
    return fromSteps.isNotEmpty ? fromSteps : (d.documents?.requested ?? const []);
  }

  static Widget _highlightDaysLeft(String text) {
    final m = RegExp(r'\d+\s+days?\s+left', caseSensitive: false).firstMatch(text);
    if (m == null) return Text(text);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, m.start)),
          TextSpan(
            text: m.group(0),
            style: const TextStyle(color: _red),
          ),
          TextSpan(text: text.substring(m.end)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final header = d?.header;
    final title = header?.terminalId ?? d?.holdDetails?.terminalId ?? widget.args.tid ?? _caseId;

    Widget? trailing;
    if (d != null) {
      final showDeadline = header?.showDaysLeft != false && (header?.deadlineLabel ?? '').isNotEmpty;
      final text = showDeadline ? header!.deadlineLabel! : (d.statusLabel ?? '');
      if (text.isNotEmpty) {
        trailing = Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: showDeadline ? (header!.isExpired == true ? _red : _orange) : riskStatusColor(d.statusColor),
          ),
        );
      }
    }

    return Stack(
      children: [
        RiskPageScaffold(
          appBar: const BrandAppBar(),
          title: title,
          trailing: trailing,
          below: d?.chargebackBanner == null ? null : _ChargebackBanner(d!.chargebackBanner!),
          body: RefreshIndicator(
            color: AppColors.appThemeDark,
            onRefresh: _load,
            child: d == null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 80),
                        child: Center(
                          child: _loading
                              ? const CircularProgressIndicator(color: AppColors.appThemeDark)
                              : const Text('Risk case not found', style: TextStyle(color: AppColors.sonicSilver)),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: _content(d),
                  ),
          ),
          // Android shows the actions above the regular bottom navigation bar here.
          bottom: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (d != null) ?_bottomBar(d),
              AppBottomBar(selected: 0, onTap: (i) => context.go(AppBottomBar.routes[i])),
            ],
          ),
        ),
        if (_busy)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x33000000),
              child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
            ),
          ),
      ],
    );
  }

  List<Widget> _content(RiskCaseDetail d) {
    final hold = d.holdDetails;
    final docs = d.documents;
    final docStep = _documentStep(d);
    // Driven by actions.uploadDocument and documents.uploadEnabled, never by the status (EXPIRED
    // and ON_HOLD can still upload); per document by uploadAllowed.
    final uploadAction = d.actions?.uploadDocument?.enabled != false && docs?.uploadEnabled != false;
    // Step 2 shows only its own documents; rejections, re-uploads and additional documents stay
    // in their later steps, and the refund document is never here.
    final step2Docs = [
      for (final doc
          in (docStep == null ? null : _stepDocuments(d, docStep)) ??
              docs?.requested ??
              const <RiskRequestedDocument>[])
        if (doc.documentCode != docChrSupporting) doc,
    ];

    // Steps 3+ in stepNo order; EXPIRED shows only as the grey note at the bottom.
    final steps = [
      for (final s in d.timeline)
        if (!identical(s, docStep) && (s.stepNo ?? 0) > 2 && !(s.stepType ?? '').toUpperCase().contains('EXPIR')) s,
    ]..sort((a, b) => (a.stepNo ?? 1 << 30).compareTo(b.stepNo ?? 1 << 30));

    // Extra outcome step only for a real approval the timeline doesn't already show.
    final outcome = d.outcome;
    final decision = outcome?.decision?.toUpperCase();
    final isApproval = decision == 'MERCHANT_SETTLEMENT' || decision == 'CARD_HOLDER_REFUND';
    final outcomeInTimeline =
        d.status?.toUpperCase() == 'EXPIRED' ||
        steps.any(
          (s) =>
              (s.stepType ?? '').toUpperCase().contains('APPROV') ||
              ((outcome?.message ?? '').isNotEmpty && s.description == outcome?.message),
        );
    final showOutcome = outcome != null && isApproval && !outcomeInTimeline;
    final dynamicSteps = steps.length + (showOutcome ? 1 : 0);

    // ---- Step 1: hold details
    final txn = riskDate(hold?.transactionDateTime ?? hold?.holdDateTime);
    // From holdType only: an RH case can be a chargeback, so never derive it from the case ID.
    final holdTypeCode = d.holdType ?? hold?.holdType;
    final isCb = holdTypeCode?.toUpperCase() == holdTypeChargeback;
    final holdTypeText = (hold?.holdTypeLabel ?? '').isNotEmpty
        ? hold!.holdTypeLabel!
        : (holdTypeCode == null ? 'Risk Hold' : prettifyCode(holdTypeCode));
    final step1 = _StepRow(
      marker: const RiskStepNumber('1'),
      lineBelow: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Transaction of Rs. ${riskAmount(hold?.amount)}/- on ${txn == null ? '-' : riskDay(txn)} '
              'at ${txn == null ? '-' : riskTime(txn)} is on hold',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _onyx),
            ),
            _detailRow('TID: ', hold?.terminalId),
            _detailRow('Hold Type: ', holdTypeText, color: isCb ? _red : _orange),
            _detailRow('Transaction Type: ', prettifyCode(hold?.transactionType)),
            _detailRow('Reason: ', hold?.reason),
          ],
        ),
      ),
    );

    // ---- Step 2: documents
    final Widget desc;
    final stepText = docStep?.description ?? '';
    if (stepText.trim().isNotEmpty) {
      desc = _highlightDaysLeft(stepText);
    } else if (!uploadAction) {
      desc = const Text('Document upload window has closed');
    } else if (docs?.daysLeft != null) {
      desc = _highlightDaysLeft(
        d.isChargeback
            ? 'Last ${docs!.daysLeft} days left to upload documents'
            : 'You have ${docs!.daysLeft} days left to upload document and revise the payment or it will be on '
                  'hold for ${d.header?.maxHoldDays ?? 120} days',
      );
    } else {
      desc = Text(docs?.submissionDeadline == null ? '' : 'Documents due by ${riskDayOf(docs!.submissionDeadline)}');
    }
    final step2 = _StepRow(
      marker: const RiskStepNumber('2'),
      lineBelow: dynamicSteps > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Documents',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _onyx),
          ),
          const SizedBox(height: 2),
          DefaultTextStyle.merge(
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.sonicSilver,
              height: 1.4,
            ),
            child: desc,
          ),
          for (final doc in step2Docs) ...[
            _docRow(doc, uploadAction && _uploadAllowed(doc)),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Divider(height: 1, color: AppColors.gainsboro),
            ),
          ],
        ],
      ),
    );

    // ---- Steps 3+
    final rows = <Widget>[step1, step2];
    for (var i = 0; i < steps.length; i++) {
      rows.add(_timelineStep(d, steps[i], uploadAction, last: i == dynamicSteps - 1));
    }
    if (showOutcome) {
      rows.add(
        _StepRow(
          marker: RiskIcon.roundTick.build(size: 22),
          topGap: 20,
          lineAbove: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stepText(outcome.message ?? outcome.decisionLabel ?? ''),
              ..._actionValue(outcome.decisionLabel, AppColors.laSalleGreen),
            ],
          ),
        ),
      );
    }
    return rows;
  }

  Widget _timelineStep(RiskCaseDetail d, RiskTimelineStep s, bool uploadAction, {required bool last}) {
    final type = (s.stepType ?? '').toUpperCase();
    // Each step draws its own documents (DOCUMENTS_REJECTED, ADDITIONAL_DOCUMENTS_REQUIRED, ON_HOLD,
    // REFUND_REQUEST_INITIATED …); the refund step shows the merchant's remarks on its rows.
    final stepDocs = _stepDocuments(d, s) ?? const <RiskRequestedDocument>[];
    final stepRemarks = type == 'REFUND_REQUEST_INITIATED' ? s.remarks : null;
    bool open(RiskRequestedDocument doc) => uploadAction && _uploadAllowed(doc);
    final text = (s.description ?? '').isNotEmpty
        ? s.description!
        : (type.contains('ON_HOLD') ? d.outcome?.message : null) ?? s.title ?? '';
    final Widget marker;
    if (type.contains('SETTLED') || type.contains('COMPLETED')) {
      marker = RiskIcon.roundSettled.build(size: 22);
    } else if (type.contains('APPROV')) {
      marker = RiskIcon.roundTick.build(size: 22);
    } else if (type.contains('CLOSURE') || type.contains('CASE_CLOSED')) {
      marker = RiskIcon.roundSettled.build(size: 22); // CLOSURE_NOTICE: "120 days completed"
    } else if (type.contains('ON_HOLD') || type.contains('REJECT') || type.contains('FAIL') || type.contains('EXPIR')) {
      marker = RiskIcon.cancelCircle.build(size: 22);
    } else {
      marker = RiskStepNumber('${s.stepNo ?? ''}');
    }
    final templateDocs = [
      for (final doc in stepDocs)
        if (doc.templateAvailable == true && open(doc)) doc,
    ];
    return _StepRow(
      marker: marker,
      topGap: 20,
      lineAbove: true,
      lineBelow: !last,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Only the message: no heading and no date line (as Android).
          _stepText(text),
          if (type.contains('APPROV') && d.outcome?.decisionLabel != null)
            ..._actionValue(d.outcome!.decisionLabel, riskStatusColor(d.statusColor)),
          for (var i = 0; i < stepDocs.length; i++) ...[
            _docRow(stepDocs[i], open(stepDocs[i]), stepRemarks: stepRemarks),
            if (i < stepDocs.length - 1)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Divider(height: 1, color: AppColors.gainsboro),
              ),
          ],
          if (templateDocs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: TextButton(
                  onPressed: () {
                    for (final doc in templateDocs) {
                      if (doc.documentCode != null) _downloadTemplate(doc.documentCode!);
                    }
                  },
                  child: const Text(
                    'DOWNLOAD TEMPLATE',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.appThemeDark),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static Widget _stepText(String text) => Text(
    text,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _onyx, height: 1.4),
  );

  static List<Widget> _actionValue(String? label, Color color) => [
    const SizedBox(height: 10),
    const Text(
      'Action',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _onyx),
    ),
    const SizedBox(height: 4),
    Row(
      children: [
        RiskIcon.roundGreen.build(size: 14),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label ?? '',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
        ),
      ],
    ),
  ];

  static Widget _detailRow(String label, String? value, {Color color = _onyx}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: label),
          TextSpan(
            text: (value ?? '').isEmpty ? '-' : value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _onyx),
    ),
  );

  Widget _docRow(RiskRequestedDocument doc, bool uploadOpen, {String? stepRemarks}) {
    final files = doc.attachments;
    final rejectedFiles = doc.rejectedAttachments;
    final editable = files.where((a) => a.removable == true && a.attachmentId != null).firstOrNull;
    final remark = (stepRemarks ?? '').trim().isNotEmpty
        ? stepRemarks
        : files.map((a) => a.remarks).firstWhere((r) => (r ?? '').trim().isNotEmpty, orElse: () => null);
    final showRemark = files.isNotEmpty || (stepRemarks ?? '').trim().isNotEmpty;
    const small = TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.sonicSilver);

    // opsRemarks = "<reason> - <remarks>"; the chip shows the reason and the rejection day.
    final ops = (doc.opsRemarks ?? '').trim();
    final dash = ops.indexOf(' - ');
    final reason = (dash < 0 ? ops : ops.substring(0, dash)).trim();
    final rejectRemarks = dash < 0 ? '' : ops.substring(dash + 3).trim();
    final rejectedOn = riskDayOf(doc.rejectedOn);
    final reasonChip =
        '${reason.isEmpty ? prettifyCode(doc.status) : reason}'
        '${rejectedOn == '-' ? '' : ' ($rejectedOn)'}';

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: _nameOf(doc)),
                      if (doc.mandatory == true)
                        const TextSpan(
                          text: ' *',
                          style: TextStyle(color: _red, fontWeight: FontWeight.w700),
                        )
                      else if (doc.mandatory == false)
                        const TextSpan(text: ' (Optional)'),
                    ],
                  ),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _onyx),
                ),
              ),
              Visibility(
                visible: uploadOpen,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: _LinkButton(icon: Icons.file_upload_outlined, label: 'Upload', onTap: () => _upload(doc)),
              ),
            ],
          ),
          if (doc.status?.toUpperCase() == 'REJECTED')
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: rejectBoxBg,
                border: Border.all(color: rejectBoxBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 56, child: Text('Reason', style: small)),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(50)),
                          child: Text(
                            reasonChip,
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(width: 56, child: Text('Remarks', style: small)),
                      Expanded(
                        child: Text(
                          rejectRemarks.isEmpty ? '-' : rejectRemarks,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: _onyx, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (files.isEmpty && rejectedFiles.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Opacity(
                    opacity: 0.5,
                    child: Icon(Icons.inventory_2_outlined, size: 22, color: AppColors.sonicSilver),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'No uploads',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
                  ),
                ],
              ),
            )
          else ...[
            // Rejected files stay visible (view only, faded) above the new uploads.
            for (final a in rejectedFiles)
              RiskFileChip(
                name: a.fileName ?? a.attachmentId ?? 'Document',
                faded: true,
                onTap: a.attachmentId == null ? null : () => _open(a.attachmentId!, a.fileName ?? 'Document'),
              ),
            for (final a in files)
              RiskFileChip(
                name: a.fileName ?? a.attachmentId ?? 'Document',
                onTap: a.attachmentId == null ? null : () => _open(a.attachmentId!, a.fileName ?? 'Document'),
                onRemove: uploadOpen && a.removable != false && a.attachmentId != null
                    ? () => _remove(a.attachmentId!)
                    : null,
              ),
          ],
          if (showRemark) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Remark',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _onyx),
                  ),
                ),
                if (uploadOpen && editable != null)
                  _LinkButton(
                    icon: Icons.edit,
                    label: 'Edit',
                    onTap: () => _editRemarks(editable.attachmentId!, editable.remarks ?? ''),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              remark ?? '-',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: _onyx),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _bottomBar(RiskCaseDetail d) {
    final settle = d.actions?.requestSettlement;
    final refund = d.actions?.cardHolderRefund;
    final expiredStep = d.timeline.where((s) => (s.stepType ?? '').toUpperCase().contains('EXPIR')).firstOrNull;
    final expired = d.header?.isExpired == true || expiredStep != null;
    final hasButtons = settle?.visible == true || refund?.visible == true;
    if (!expired && !hasButtons) return null;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, -2))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      // An expired case doesn't block the merchant: the buttons follow actions.* alone and the note
      // is shown with them.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (expired)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.brightGray, borderRadius: BorderRadius.circular(8)),
              child: Text(
                (expiredStep?.description ?? '').isNotEmpty
                    ? expiredStep!.description!
                    : 'Time limit for uploading document is been expired, the Risk held transaction will be '
                          'released and amount will be deposited to your account in 7 working days',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _onyx, height: 1.4),
              ),
            ),
          if (expired && hasButtons) const SizedBox(height: 10),
          if (hasButtons)
            Row(
              children: [
                if (refund?.visible == true)
                  Expanded(
                    flex: 14,
                    child: RiskOutlinedButton(
                      label: 'Card Holder Refund',
                      onPressed: refund?.enabled == true ? _cardHolderRefund : null,
                    ),
                  ),
                if (refund?.visible == true && settle?.visible == true) const SizedBox(width: 12),
                if (settle?.visible == true)
                  Expanded(
                    flex: 10,
                    child: RiskFilledButton(
                      label: 'Request Settlement',
                      // Faded until the server allows it (every mandatory document uploaded); still
                      // tappable, to show the server's disabledReason.
                      faded: settle?.enabled != true || _missingMandatory(d).isNotEmpty,
                      onPressed: _requestSettlement,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ChargebackBanner extends StatelessWidget {
  const _ChargebackBanner(this.b);
  final RiskChargebackBanner b;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: chargebackBannerBg,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.all(3), child: RiskIcon.tangeloError.build(size: 18)),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Chargeback requested',
                  style: TextStyle(color: _orange, fontWeight: FontWeight.w700),
                ),
                TextSpan(text: ' on ${riskDayOf(b.raisedOn)}\nupload document before '),
                TextSpan(
                  text: riskDayOf(b.documentDueBy),
                  style: const TextStyle(color: _orange, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _onyx, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.marker,
    required this.child,
    this.topGap = 0,
    this.lineAbove = false,
    this.lineBelow = false,
  });

  final Widget marker;
  final Widget child;

  final double topGap;
  final bool lineAbove;
  final bool lineBelow;

  @override
  Widget build(BuildContext context) {
    const line = ColoredBox(color: AppColors.gainsboro, child: SizedBox(width: 1));
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                if (topGap > 0) SizedBox(height: topGap, child: lineAbove ? line : null),
                SizedBox(width: 22, height: 22, child: Center(child: marker)),
                Expanded(
                  child: lineBelow ? const Padding(padding: EdgeInsets.only(top: 4), child: line) : const SizedBox(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: topGap),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.appThemeDark),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.appThemeDark),
          ),
        ],
      ),
    ),
  );
}
