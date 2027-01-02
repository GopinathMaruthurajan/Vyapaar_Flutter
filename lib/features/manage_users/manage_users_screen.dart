import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/merchant_users.dart';
import '../../data/models/merchant_user.dart';
import 'user_widgets.dart';

/// The Owner's list of Managers.
class ManageUsersScreen extends ConsumerStatefulWidget {
  const ManageUsersScreen({super.key});

  @override
  ConsumerState<ManageUsersScreen> createState() => _ManageUsersScreenState();
}

class _ManageUsersScreenState extends ConsumerState<ManageUsersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(silent: ref.read(merchantUsersProvider).users != null);
    });
  }

  Future<void> _load({bool silent = false}) => ref.read(merchantUsersProvider.notifier).load(silent: silent);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(merchantUsersProvider);
    final users = state.users;

    return UserPage(
      title: 'Manage Users',
      busy: state.busy,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (users != null)
              Row(
                children: [
                  Expanded(child: Text('${users.length} of ${state.limit} users added', style: umValue)),
                  UmButton('+ ADD USER', onPressed: state.isFull ? null : () => context.push(Routes.editUser)),
                ],
              ),
            if (users != null && state.isFull)
              UmError('You can add up to ${state.limit} users. Delete a user to add a new one'),
            const SizedBox(height: 12),
            Expanded(
              child: users == null
                  ? (state.loadFailed
                        ? _Message('Unable to load users. Please try again.', onRetry: _load)
                        : const SizedBox.shrink())
                  : users.isEmpty
                  ? const _Message('No users added yet. Add a Manager to share access to your terminals.')
                  : RefreshIndicator(
                      color: AppColors.appThemeDark,
                      onRefresh: () => _load(silent: true),
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: users.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _UserTile(users[i]),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            const Text('Managers log in with their own mobile number', textAlign: TextAlign.center, style: umHint),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center, style: umValue),
        if (onRetry != null) ...[const SizedBox(height: 12), UmButton('RETRY', outlined: true, onPressed: onRetry)],
      ],
    ),
  );
}

class _UserTile extends StatelessWidget {
  const _UserTile(this.user);
  final MerchantUser user;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: AppColors.gainsboro),
    );
    return Material(
      color: AppColors.white,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: () => context.push(Routes.userDetails, extra: user.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            user.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx),
                          ),
                        ),
                        UserStatusBadge(active: user.isActive),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${maskMobileForProfile(user.mobileNo)} · Manager', style: umValue),
                    const SizedBox(height: 4),
                    Text(
                      'Access: ${user.accessText(', ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: umHint,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, size: 20, color: AppColors.appThemeDark),
            ],
          ),
        ),
      ),
    );
  }
}
