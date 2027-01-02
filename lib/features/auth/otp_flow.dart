class OtpFlowArgs {
  const OtpFlowArgs({required this.mobileNo, required this.isForgotPin, this.isFirstPin = false});

  final String mobileNo;

  final bool isForgotPin;

  /// A new Manager choosing their first PIN: the forgot-PIN flow, worded as "Set PIN".
  final bool isFirstPin;
}
