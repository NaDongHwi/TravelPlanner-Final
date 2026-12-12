import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_router.dart';
import '../theme/app_colors.dart';

/// 대형 앱처럼 화면 아래에 고정되는 탭 메뉴.
/// 홈 · 내 여행 · 여행 정보 · 긴급 · 마이 화면을 감싼다.
class AppTabShell extends StatelessWidget {
  const AppTabShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  // 홈을 가운데에 둔다: 내 여행 · 여행 정보 · 홈 · 긴급 · 마이
  static const tabs = <_Tab>[
    _Tab(
      AppRoutes.schedule,
      '내 여행',
      Icons.luggage_outlined,
      Icons.luggage_rounded,
    ),
    _Tab(
      AppRoutes.information,
      '여행 정보',
      Icons.menu_book_outlined,
      Icons.menu_book_rounded,
    ),
    _Tab(AppRoutes.home, '홈', Icons.home_outlined, Icons.home_rounded),
    _Tab(
      AppRoutes.emergency,
      '긴급',
      Icons.local_hospital_outlined,
      Icons.local_hospital_rounded,
    ),
    _Tab(
      AppRoutes.mypage,
      '마이',
      Icons.person_outline_rounded,
      Icons.person_rounded,
    ),
  ];

  static bool isTab(String path) => tabs.any((t) => t.path == path);

  @override
  Widget build(BuildContext context) {
    final index = tabs.indexWhere((t) => t.path == location);
    return Scaffold(
      body: child,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          key: const ValueKey('app-tab-bar'),
          height: 64,
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          indicatorColor: Colors.transparent,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: index < 0 ? 2 : index,
          onDestinationSelected: (i) {
            if (i != index) context.go(tabs[i].path);
          },
          destinations: [
            for (final tab in tabs)
              NavigationDestination(
                icon: Icon(
                  tab.icon,
                  color: tab.path == AppRoutes.emergency
                      ? AppColors.emergency
                      : AppColors.textTertiary,
                ),
                selectedIcon: Icon(
                  tab.selectedIcon,
                  color: tab.path == AppRoutes.emergency
                      ? AppColors.emergency
                      : AppColors.navy,
                ),
                label: tab.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.path, this.label, this.icon, this.selectedIcon);
  final String path, label;
  final IconData icon, selectedIcon;
}
