class Env {
  Env._();

  static const flavor = String.fromEnvironment('FLAVOR', defaultValue: 'staging');
  static const baseUrl = String.fromEnvironment('BASE_URL', defaultValue: 'https://uatapp2.bijlipay.co.in:9027/');
  static const maintenanceApiUrl = String.fromEnvironment(
    'MAINTENANCE_API_URL',
    defaultValue: 'https://bportal.bijlipay.co.in:9031/',
  );

  static const appStoreId = String.fromEnvironment('APP_STORE_ID');

  static const riskApiUrl = String.fromEnvironment(
    'RISK_API_URL',
    defaultValue: 'https://test-risk.bijlipay.co.in/v1/merchant/risk/',
  );

  static const riskDevMerchantId = String.fromEnvironment('RISK_DEV_MERCHANT_ID', defaultValue: 'BPY1234');

  static const zippyUrl = String.fromEnvironment('ZIPPY_URL', defaultValue: 'https://test-zippy.bijlipay.co.in/');

  /// Stands in for the User Management APIs until they are live. Never on in production.
  static const userMgmtMock = flavor != 'production' && bool.fromEnvironment('USER_MGMT_MOCK');

  static bool get isStaging => flavor == 'staging';
}
