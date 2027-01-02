import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/routes.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/app_storage.dart';
import '../../core/ui/feedback.dart';
import '../../data/mock/mock_manager_view.dart';
import '../../data/models/merchant_user.dart';
import '../../data/session.dart';

// Test-only buttons. Shown only with Env.userMgmtMock, so never in production.

/// Fetches the profile, which the mock rewrites, and reopens Home with it.
Future<void> _reload(WidgetRef ref) async {
  // Read first: this widget may be gone once the profile has changed.
  final GoRouter router = ref.read(routerProvider);
  switch (await ref.read(sessionServiceProvider).refreshProfile()) {
    case ApiSuccess():
      router.go(Routes.home);
    case ApiFailure(:final message):
      AppToast.error(message);
  }
}

class MockStartButton extends ConsumerWidget {
  const MockStartButton(this.user, {super.key});
  final MerchantUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () async {
      await MockManagerView(ref.read(appStorageProvider)).start(user);
      await _reload(ref);
    },
    child: const Text('TEST: VIEW APP AS THIS MANAGER'),
  );
}

/// Shown on My Account while the app is being viewed as a Manager.
class MockOptionsButton extends ConsumerWidget {
  const MockOptionsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = MockManagerView(ref.read(appStorageProvider));
    if (view.user == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: () async {
        final choice = await showDialog<Future<void> Function()>(
          context: context,
          builder: (ctx) => SimpleDialog(
            children: [
              for (final (label, action) in <(String, Future<void> Function())>[
                ('Back to Owner', view.backToOwner),
                ('Get deactivated', () => view.block(deleted: false)),
                ('Get deleted', () => view.block(deleted: true)),
              ])
                SimpleDialogOption(onPressed: () => Navigator.pop(ctx, action), child: Text(label)),
            ],
          ),
        );
        if (choice == null) return;
        await choice();
        await _reload(ref);
      },
      child: const Text('TEST OPTIONS'),
    );
  }
}
