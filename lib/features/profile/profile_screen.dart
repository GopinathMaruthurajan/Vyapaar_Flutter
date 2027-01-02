import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../../core/theme/app_colors.dart';
import '../../app/routes.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/sub_page_header.dart';
import '../../core/utils/formatters.dart';
import '../../core/voice/voice_settings_bridge.dart';
import '../../data/api/vyapaar_api.dart';
import '../../data/merchant_users.dart';
import '../../data/models/requests.dart';
import '../../data/session.dart';
import '../auth/verify_email_dialog.dart';
import '../home/home_data.dart';
import '../manage_users/mock_test_buttons.dart';
import '../splash/splash_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  static const _languages = ['English', 'Tamil', 'Hindi'];

  late final AppStorage _storage = ref.read(appStorageProvider);
  late bool _speakOut = _storage.getBool(PrefKeys.speakOutEnable);
  late String _language = _languages.contains(_storage.getString(PrefKeys.language))
      ? _storage.getString(PrefKeys.language)
      : _languages.first;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final r = await ref.read(sessionServiceProvider).refreshProfile();
    if (!mounted) return;
    if (r case ApiSuccess(:final data)) {
      setState(() {
        _speakOut = data.speakOutEnable;
        if (_languages.contains(data.language)) _language = data.language;
      });
    }
    // For the count beside "Manage Users".
    if (!ref.readSession().isManager) await ref.read(merchantUsersProvider.notifier).load(silent: true);
  }

  Future<void> _updateUser() async {
    await _storage.put(PrefKeys.speakOutEnable, _speakOut);
    await _storage.put(PrefKeys.language, _language);
    await VoiceSettingsBridge.sync(enabled: _speakOut, language: _language);
    // Android sends an always-empty language here (its field is never set); we send the chosen one.
    final r = await ref
        .read(vyapaarApiProvider)
        .updateUser(UpdateUserRequest(speakOutEnable: _speakOut, language: _language));
    if (r case ApiFailure(:final message) when !r.isUnauthorized) AppToast.error(message);
  }

  Future<void> _verifyEmail(String email) async {
    if (!email.contains('@')) return AppToast.error('Email address is not available');
    if (await showVerifyEmailDialog(context, email)) await _refresh();
  }

  Future<void> _logout() async {
    AppToast.success('Successfully logged out.');
    await ref.read(sessionServiceProvider).logout();
    if (mounted) context.go(startRoute(_storage));
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(profileProvider);
    final session = ref.watchSession();
    final manager = session.isManager;
    final users = ref.watch(merchantUsersProvider);
    String pref(String key) => _storage.getString(key);

    final name = p?.merchantName ?? pref(PrefKeys.merchantName);
    final mobile = p?.mobileNo ?? pref(PrefKeys.mobileNo);
    final email = (p?.email ?? pref(PrefKeys.email)).trim();
    final address = p?.merchantAddress ?? pref(PrefKeys.merchantAddress);
    final account = p?.accountNo ?? pref(PrefKeys.accountNo);
    final bank = account.isEmpty
        ? ''
        : [
            maskAccountNumber(account),
            p?.bankName ?? pref(PrefKeys.bankName),
            p?.branch ?? pref(PrefKeys.branch),
            p?.ifscCode ?? pref(PrefKeys.ifscCode),
          ].join('\n');
    final emailVerified = p?.emailOtpVerified == true;

    // Layout per the Android Profile screenshots: voice-out switch (+ language when on),
    // divider, bold label / value pairs, "Log out" row pinned above the bottom bar.
    return SubPage(
      title: 'Profile',
      onBack: () => context.go(Routes.home),
      background: AppColors.white,
      child: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              color: AppColors.appThemeDark,
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'QR Sticker Voice Out (Soundbox)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: AppColors.onyx),
                        ),
                      ),
                      // Slim Android-style switch: light track, dark-purple / white thumb.
                      Switch(
                        value: _speakOut,
                        activeThumbColor: AppColors.appThemeDark,
                        activeTrackColor: AppColors.tropicalViolet.withValues(alpha: 0.6),
                        inactiveThumbColor: AppColors.white,
                        inactiveTrackColor: AppColors.lightSilver,
                        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                        thumbIcon: const WidgetStatePropertyAll(Icon(null)),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) {
                          setState(() => _speakOut = v);
                          if (v) AppToast.success('Speak Out feature is now enabled.');
                          _updateUser();
                        },
                      ),
                    ],
                  ),
                  if (_speakOut) ...[
                    const SizedBox(height: 18),
                    DropdownButtonFormField<String>(
                      initialValue: _language,
                      style: const TextStyle(
                        fontFamily: 'Montserrat',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onyx,
                      ),
                      icon: const Icon(Icons.arrow_drop_down, color: AppColors.onyx),
                      decoration: InputDecoration(
                        labelText: 'Language',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        labelStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.sonicSilver,
                        ),
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFF8E8A93)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.appThemeDark, width: 1.5),
                        ),
                      ),
                      items: [for (final l in _languages) DropdownMenuItem(value: l, child: Text(l))],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _language = v);
                        AppToast.success('Chosen Language $v');
                        _updateUser();
                      },
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.only(top: 16, bottom: 16),
                    child: Divider(height: 1, color: AppColors.lightSilver),
                  ),
                  _Field(manager ? 'Name' : 'Merchant Name', manager ? session.userName : name),
                  _Field('Contact Number', maskMobileForProfile(mobile)),
                  // A Manager sees their own details and access, never the merchant's.
                  if (manager) ...[
                    const _Field('Role', 'Manager'),
                    _Field('Merchant Name', name),
                    _Field(
                      'Terminal ID / VPA access',
                      session.hasAllAccess
                          ? 'All terminals'
                          : session.hasNothingAssigned
                          ? MerchantIds.nothingAssigned
                          : [...session.tids, ...session.vpas].join('\n'),
                    ),
                    if (Env.userMgmtMock) const MockOptionsButton(),
                  ] else ...[
                    _Field(
                      'Email',
                      maskEmail(email),
                      trailing: email.isEmpty
                          ? null
                          : _Pill(
                              label: emailVerified ? 'Verified' : 'Verify',
                              color: emailVerified ? AppColors.laSalleGreen : AppColors.appThemeDark,
                              onTap: emailVerified ? null : () => _verifyEmail(email),
                            ),
                    ),
                    _Field('Address', address),
                    _Field('Bank Details', bank),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                const Divider(height: 1, color: AppColors.lightSilver),
                if (!manager)
                  InkWell(
                    onTap: () => context.push(Routes.manageUsers),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          const Icon(Icons.account_circle_outlined, size: 22, color: AppColors.onyx),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Manage Users',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.onyx),
                            ),
                          ),
                          if (users.users case final list?)
                            Text(
                              '${list.length}/${users.limit}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.sonicSilver,
                              ),
                            ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, size: 20, color: AppColors.appThemeDark),
                        ],
                      ),
                    ),
                  ),
                InkWell(
                  onTap: _logout,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Row(
                      children: [
                        Icon(Icons.logout, size: 22, color: AppColors.onyx),
                        SizedBox(width: 12),
                        Text(
                          'Log out',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.onyx),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx),
                ),
                const SizedBox(height: 4),
                Text(
                  value.isEmpty ? '—' : value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.onyx,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) Padding(padding: const EdgeInsets.only(right: 16), child: trailing),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color, this.onTap});

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color, width: 1.5),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
        ),
      ),
    );
  }
}
