class RiskActivityEvent {
  RiskActivityEvent._();
  static const riskDetailViewed = 'RISK_DETAIL_VIEWED';
  static const notificationClicked = 'NOTIFICATION_CLICKED';
  static const popupViewRisk = 'POPUP_VIEW_RISK';
  static const popupClosed = 'POPUP_CLOSED';
}

enum RiskActivitySource {
  push('PUSH'),
  email('EMAIL'),
  popup('POPUP'),
  support('SUPPORT'),
  notifications('NOTIFICATIONS'),
  quickLink('QUICK_LINK'),
  chargeSlip('CHARGE_SLIP');

  const RiskActivitySource(this.value);
  final String value;
}
