import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import 'routes.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: const BrandAppBar(),
      body: shell,
      // Re-tapping the current tab pops back to its root (Android popBackStack).
      bottomNavigationBar: AppBottomBar(
        selected: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}

class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key, required this.selected, required this.onTap});

  final int selected;
  final ValueChanged<int> onTap;

  static const tabs = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.compare_arrows, Icons.compare_arrows, 'Transaction'),
    (Icons.insert_chart_outlined, Icons.insert_chart, 'Report'),
    (Icons.account_circle_outlined, Icons.account_circle, 'Profile'),
    (Icons.phone_in_talk_outlined, Icons.phone_in_talk, 'Support'),
  ];

  static const routes = [Routes.home, Routes.transactions, Routes.reports, Routes.profile, Routes.support];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (final (i, (icon, selectedIcon, label)) in tabs.indexed)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: _TabItem(icon: i == selected ? selectedIcon : icon, label: label, selected: i == selected),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.icon, required this.label, required this.selected});

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.appThemeDark : AppColors.sonicSilver;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 22, color: color),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: color),
        ),
      ],
    );
  }
}

class BrandAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BrandAppBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: 60,
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      elevation: 1,
      shadowColor: const Color(0x22000000),
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: Image.asset('assets/images/ic_logo.png', height: 34),
      actions: [
        IconButton(
          tooltip: 'Notifications',
          onPressed: () => context.push(Routes.notifications),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_none, color: AppColors.appThemeDark, size: 26),
              Positioned(
                right: 2,
                top: 1,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.appThemeLight,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}
