import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class TripBottomNavigation extends StatelessWidget {
  final String? previousText;
  final String nextText;
  final VoidCallback? onPrevious;
  final VoidCallback onNext;

  const TripBottomNavigation({
    super.key,
    this.previousText = '이전',
    this.nextText = '다음',
    this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final hasPrevious = onPrevious != null;

    // 아래에 붙은 흰 바. '이전':'다음' = 4:6 (휴대폰·태블릿 모두 같은 비율)
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: hasPrevious
            ? Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                    height: 54,
                    child: OutlinedButton(
                      onPressed: onPrevious,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        backgroundColor: AppColors.background,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        previousText ?? '이전',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 6,
                    child: FilledButton(
                      onPressed: onNext,
                      child: Text(nextText),
                    ),
                  ),
                ],
              )
            : FilledButton(onPressed: onNext, child: Text(nextText)),
      ),
    );
  }
}

enum TripMessageKind { success, error, info }

/// 일정 만들기 화면의 알림 메시지.
/// 아래 "이전·다음" 버튼을 가리지 않도록 그 위에 떠서 보이고, 종류마다 색과 아이콘이 다르다.
void showTripMessage(
  BuildContext context,
  String text, {
  TripMessageKind kind = TripMessageKind.info,
}) {
  final (IconData icon, Color color) = switch (kind) {
    TripMessageKind.success => (Icons.check_circle_rounded, AppColors.success),
    TripMessageKind.error => (Icons.error_rounded, AppColors.error),
    TripMessageKind.info => (Icons.info_rounded, AppColors.navy),
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        // 아래 "이전·다음" 버튼 줄 위에 뜨게
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
        backgroundColor: color,
        duration: Duration(seconds: kind == TripMessageKind.error ? 4 : 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
