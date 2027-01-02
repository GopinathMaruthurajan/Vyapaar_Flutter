import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/config/env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/merchant_users.dart';
import '../../data/models/merchant_user.dart';
import '../risk_hold/risk_widgets.dart';
import 'mock_test_buttons.dart';
import 'user_widgets.dart';

/// One Manager's details, with edit, activate / deactivate and delete.
class UserDetailsScreen extends ConsumerStatefulWidget {
  const UserDetailsScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<UserDetailsScreen> createState() => _UserDetailsScreenState();
}

class _UserDetailsScreenState extends ConsumerState<UserDetailsScreen> {
  bool _left = false;

  MerchantUsersNotifier get _users => ref.read(merchantUsersProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(merchantUsersProvider).users == null) _users.load();
    });
  }

  Future<void> _confirm({
    required String title,
    required String message,
    required String action,
    required VoidCallback onConfirm,
    bool destructive = false,
  }) => showRiskInfoDialog(
    context,
    title: title,
    message: message,
    positiveText: action,
    positiveColor: destructive ? AppColors.bostonUniversityRed : null,
    onPositive: onConfirm,
    negativeText: 'CANCEL',
  );

  Future<void> _changeStatus(MerchantUser user) => user.isActive
      ? _confirm(
          title: 'Deactivate user?',
          message: '${user.name} will be logged out immediately and cannot log in until you activate again.',
          action: 'DEACTIVATE',
          onConfirm: () async {
            if (await _users.setActive(user.id, active: false)) AppToast.success('User deactivated');
          },
        )
      : _confirm(
          title: 'Activate user?',
          message: '${user.name} can log in again with the same access.',
          action: 'ACTIVATE',
          onConfirm: () => _users.setActive(user.id, active: true),
        );

  Future<void> _delete(MerchantUser user) => _confirm(
    title: 'Delete user?',
    message: '${user.name} will lose access immediately and will be logged out. This cannot be undone.',
    action: 'DELETE',
    destructive: true,
    // The listener returns to the list once the user is gone.
    onConfirm: () => _users.delete(user.id),
  );

  static String _addedOn(String value) {
    final date = DateTime.tryParse(value);
    return date == null ? value : DateFormat('dd-MM-yyyy, hh:mm a').format(date.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(merchantUsersProvider);
    ref.listen(merchantUsersProvider, (_, next) {
      // Deleted here or elsewhere
      if (_left || next.users == null || next.user(widget.userId) != null) return;
      _left = true;
      context.pop();
    });
    final user = state.user(widget.userId);

    return UserPage(
      title: 'User Details',
      busy: state.busy,
      child: user == null ? const SizedBox.shrink() : _content(user),
    );
  }

  Widget _content(MerchantUser user) => Column(
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    user.name,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.onyx),
                  ),
                ),
                UserStatusBadge(active: user.isActive),
              ],
            ),
            for (final (label, value) in [
              ('Mobile Number', user.mobileNo),
              ('Role', 'Manager'),
              ('Terminal ID / VPA access', user.accessText('\n')),
              ('Added on', _addedOn(user.addedOn)),
              ('Added by', user.addedBy),
            ]) ...[UmLabel(label), const SizedBox(height: 4), Text(value, style: umValue)],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UmButton('EDIT', onPressed: () => context.push(Routes.editUser, extra: user.id)),
            const SizedBox(height: 12),
            UmButton(user.isActive ? 'DEACTIVATE' : 'ACTIVATE', outlined: true, onPressed: () => _changeStatus(user)),
            const SizedBox(height: 12),
            UmButton(
              'DELETE USER',
              outlined: true,
              color: AppColors.bostonUniversityRed,
              onPressed: () => _delete(user),
            ),
            if (Env.userMgmtMock) MockStartButton(user),
          ],
        ),
      ),
    ],
  );
}
