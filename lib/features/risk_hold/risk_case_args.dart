import '../../data/risk/risk_activity.dart';

class RiskCaseArgs {
  const RiskCaseArgs({required this.caseId, this.tid, this.source = RiskActivitySource.quickLink});
  final String caseId;

  final String? tid;

  final RiskActivitySource source;
}
