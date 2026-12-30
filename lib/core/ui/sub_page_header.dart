import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_colors.dart';

class SubPageHeader extends StatelessWidget {
  const SubPageHeader({super.key, required this.title, this.trailing, this.onBack});

  final String title;
  final Widget? trailing;

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      padding: const EdgeInsets.only(right: 16),
      child: Row(
        children: [
          InkWell(
            onTap: onBack ?? () => context.canPop() ? context.pop() : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              child: Row(
                children: [
                  const Icon(Icons.chevron_left, color: AppColors.onyx, size: 24),
                  const SizedBox(width: 4),
                  Text(
                    title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.onyx),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.title, required this.child, this.trailing, this.onBack, this.background});

  final String title;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onBack;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    // Material (not just a colour) so ink splashes / text fields work even outside the shell.
    return Material(
      color: background ?? const Color(0xFFFAFAFA),
      child: Column(
        children: [
          SubPageHeader(title: title, trailing: trailing, onBack: onBack),
          Expanded(child: child),
        ],
      ),
    );
  }
}
