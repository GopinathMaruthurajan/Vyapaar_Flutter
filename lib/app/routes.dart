class Routes {
  Routes._();

  // Start-up & auth
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const maintenance = '/maintenance';
  static const login = '/login';
  static const loginPin = '/login/pin';
  static const loginWithPref = '/login/saved';
  static const register = '/register';
  static const verifyOtp = '/verify-otp';
  static const forgotPin = '/forgot-pin';
  static const setPin = '/set-pin';

  // Bottom-bar tabs
  static const home = '/home';
  static const transactions = '/transactions';
  static const reports = '/reports';
  static const profile = '/profile';

  static const support = '/support';

  // Inner pages (inside a tab: logo bar + bottom bar stay visible)
  static const transactionDetail = '/transactions/detail';
  static const staticQrTransactionDetail = '/transactions/static-qr';

  static const requestReport = '/reports/request';

  static const riskHold = '/risk-hold';
  static const riskCase = '/risk-case';

  // Full-screen pages
  static const notifications = '/notifications';
  static const qrScanner = '/scan';

  // Manage Users (Owner only)
  static const manageUsers = '/users';
  static const userDetails = '/users/details';
  static const editUser = '/users/edit';
}
