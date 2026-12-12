import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'trip_cover.dart';
import 'trip_summary.dart';

enum TripMenuAction { open, rename, tags, delete }

/// 내 여행 목록 한 줄: 동그란 사진 · 제목 · 날짜 · 도시 수 · 태그 · ⋯ 메뉴
class TripListTile extends StatelessWidget {
  const TripListTile({
    super.key,
    required this.trip,
    required this.onTap,
    this.onMenu,
    this.selected = false,
    this.selecting = false,
    this.checked = false,
    this.today,
  });

  final TripSummary trip;
  final VoidCallback onTap;
  final ValueChanged<TripMenuAction>? onMenu;
  final bool selected, selecting, checked;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final now = today ?? DateTime.now();
    final status = trip.status(now);
    final upcoming = status.startsWith('D-') || status == '여행 중';
    return Material(
      color: selected ? AppColors.primarySoft : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey('trip-tile-${trip.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (selecting) ...[
                Checkbox(value: checked, onChanged: (_) => onTap()),
                const SizedBox(width: 4),
              ],
              TripCover(trip: trip, size: 68),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: trip.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            trip.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusBadge(text: status, strong: upcoming),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        trip.dateLabel,
                        if (trip.cityLabel.isNotEmpty) trip.cityLabel,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (trip.tags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TripTagChips(tags: trip.tags, maxCount: 4),
                    ],
                  ],
                ),
              ),
              if (onMenu != null && !selecting)
                PopupMenuButton<TripMenuAction>(
                  tooltip: '여행 메뉴',
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onSelected: onMenu,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: TripMenuAction.open,
                      child: Text('일정 열기'),
                    ),
                    PopupMenuItem(
                      value: TripMenuAction.rename,
                      child: Text('제목 바꾸기'),
                    ),
                    PopupMenuItem(
                      value: TripMenuAction.tags,
                      child: Text('태그 편집'),
                    ),
                    PopupMenuItem(
                      value: TripMenuAction.delete,
                      child: Text(
                        '삭제',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.text, required this.strong});
  final String text;
  final bool strong;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: strong ? AppColors.accentSoft : AppColors.divider,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: strong ? AppColors.accent : AppColors.textTertiary,
      ),
    ),
  );
}

/// #힐링 #가족여행 처럼 작은 태그들
class TripTagChips extends StatelessWidget {
  const TripTagChips({super.key, required this.tags, this.maxCount});
  final List<String> tags;
  final int? maxCount;
  @override
  Widget build(BuildContext context) {
    final shown = maxCount == null ? tags : tags.take(maxCount!).toList();
    final hidden = tags.length - shown.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final tag in shown)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '#$tag',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '+$hidden',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textTertiary,
              ),
            ),
          ),
      ],
    );
  }
}
