import 'package:flutter_test/flutter_test.dart';
import 'package:vyapaar/features/reports/report_download.dart';

void main() {
  test('report file names: single extension + timestamp', () {
    final pdf = timestampedReportName('https://x.test/files/Settlement_42.pdf', pdf: true);
    expect(pdf, matches(RegExp(r'^Settlement_42_\d{8}_\d{6}\.pdf$')));
    final xlsx = timestampedReportName('reports/T1.xlsx', pdf: false);
    expect(xlsx, matches(RegExp(r'^T1_\d{8}_\d{6}\.xlsx$')));
    expect(timestampedReportName('', pdf: true), startsWith('Settlement_'));
  });
}
