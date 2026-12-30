import '../../app/routes.dart';
import '../../data/risk/risk_activity.dart';
import '../../data/risk/risk_push.dart';
import '../../features/risk_hold/risk_case_args.dart';

({String route, Object? extra})? routeForPush(Map<String, dynamic> data) {
  if (isRiskPush(data)) {
    final caseId = riskCaseIdOf(data);
    return caseId == null
        ? (route: Routes.riskHold, extra: RiskActivitySource.push)
        : (route: Routes.riskCase, extra: RiskCaseArgs(caseId: caseId, source: RiskActivitySource.push));
  }
  final redirect = '${data['redirectTo'] ?? ''}'.trim().toLowerCase();
  return switch (redirect) {
    'transaction' => (route: Routes.transactions, extra: null),
    'settlement' => (route: Routes.requestReport, extra: '${data['settlementUrl'] ?? ''}'),
    _ => null,
  };
}
