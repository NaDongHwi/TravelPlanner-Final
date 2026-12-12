import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_router.dart';
import '../theme/app_colors.dart';
import 'app_tab_shell.dart';

class AppPageHeader extends StatelessWidget {
  final String title;
  final VoidCallback onMenuTap;
  final String backRoute;

  const AppPageHeader({
    super.key,
    required this.title,
    required this.onMenuTap,
    this.backRoute = AppRoutes.home,
  });

  @override
  Widget build(BuildContext context) {
    // 아래 탭 메뉴로 들어오는 화면은 뒤로가기·메뉴 버튼 없이 큰 제목만 보여 준다
    var path = '';
    try {
      path = GoRouterState.of(context).uri.path;
    } catch (_) {}
    if (AppTabShell.isTab(path)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.4,
          ),
        ),
      );
    }
    return Row(
      children: [
        IconButton(
          tooltip: '뒤로',
          onPressed: () => context.go(backRoute),
          icon: const Icon(
            Icons.arrow_back_rounded,
            size: 24,
            color: AppColors.textPrimary,
          ),
        ),

        const SizedBox(width: 4),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ),

        IconButton(
          tooltip: '메뉴',
          onPressed: onMenuTap,
          icon: const Icon(
            Icons.menu_rounded,
            color: AppColors.textPrimary,
            size: 26,
          ),
        ),
      ],
    );
  }
}
