import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_result.dart';
import '../../core/ui/feedback.dart';
import '../../data/api/vyapaar_api.dart';
import '../transactions/txn_widgets.dart';

String timestampedReportName(String url, {required bool pdf}) {
  final last = Uri.tryParse(url)?.pathSegments.lastOrNull ?? '';
  final base = last.contains('.') ? last.substring(0, last.lastIndexOf('.')) : (last.isEmpty ? 'Settlement' : last);
  return '${base}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.${pdf ? 'pdf' : 'xlsx'}';
}

Future<void> downloadReport(
  BuildContext context,
  WidgetRef ref,
  String url, {
  required bool pdf,
  required String prompt,
}) async {
  if (url.trim().isEmpty) return AppToast.error('Invalid URL');
  final r = await ref.read(vyapaarApiProvider).downloadFile(url.trim());
  if (!context.mounted) return;
  switch (r) {
    case ApiSuccess(:final data):
      await saveAndOfferFile(
        context,
        data,
        fileName: timestampedReportName(url, pdf: pdf),
        prompt: prompt,
      );
    case ApiFailure():
      AppToast.error('Download Failed');
  }
}
