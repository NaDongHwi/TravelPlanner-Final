import 'package:flutter/material.dart';

import '../../../core/state/display_settings.dart';
import '../../../core/theme/app_colors.dart';

/// 마이페이지 "글씨 보기 설정": 글씨 크기(보통·크게·아주 크게)와 굵은 글씨
class TextDisplaySettingsCard extends StatelessWidget {
  const TextDisplaySettingsCard({super.key});

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<({double scale, bool bold})>(
        valueListenable: DisplaySettings.value,
        builder: (context, prefs, _) => Container(
          key: const ValueKey('text-display-settings'),
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.text_fields_rounded, color: AppColors.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '글씨 보기 설정',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '글씨가 작거나 흐리게 보이면 크게 하거나 굵게 바꿔 보세요. 앱 전체에 바로 적용돼요.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '글씨 크기',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SegmentedButton<double>(
                key: const ValueKey('text-scale'),
                showSelectedIcon: false,
                segments: [
                  for (final (i, scale) in DisplaySettings.scales.indexed)
                    ButtonSegment(
                      value: scale,
                      label: Text(
                        DisplaySettings.scaleNames[i],
                        style: TextStyle(fontSize: 13 + i * 1.5),
                      ),
                    ),
                ],
                selected: {prefs.scale},
                onSelectionChanged: (v) =>
                    DisplaySettings.update(scale: v.first),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                key: const ValueKey('text-bold'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '굵은 글씨',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('모든 글씨를 굵게 보여 줘요.'),
                value: prefs.bold,
                onChanged: (v) => DisplaySettings.update(bold: v),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '미리 보기',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textTertiary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '오사카 3박 4일 여행',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '도톤보리 · 오전 10:00 ~ 오전 11:30',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
