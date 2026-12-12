import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// 숙소·고정 일정 장소 확인 결과 한 줄 (입력칸 바로 아래, 다음 버튼을 가리지 않게)
class PlaceCheckStatus extends StatelessWidget {
  const PlaceCheckStatus({
    super.key,
    required this.registered,
    required this.notFound,
    required this.typed,
    this.label,
    this.pendingText = '"등록"을 눌러 구글 지도에 있는 곳인지 확인해 주세요.',
  });

  final bool registered, notFound, typed;
  final String? label;

  /// 글자만 적고 아직 확인하지 않았을 때 안내
  final String pendingText;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, Color bg, String text) = registered
        ? (
            Icons.check_circle_rounded,
            AppColors.success,
            AppColors.success.withValues(alpha: .08),
            '등록됨 · ${label ?? ''}',
          )
        : notFound
        ? (
            Icons.error_outline_rounded,
            AppColors.error,
            AppColors.error.withValues(alpha: .07),
            '구글 지도에서 찾지 못했어요. 이름·주소를 다시 확인하거나 "지도에서 찾기"로 골라 주세요.',
          )
        : (
            Icons.info_outline_rounded,
            AppColors.textSecondary,
            AppColors.background,
            typed
                ? pendingText
                : '정확한 이름을 모르면 "지도에서 찾기"로 지도에서 골라도 돼요.',
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: registered || notFound
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: registered || notFound ? color : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
