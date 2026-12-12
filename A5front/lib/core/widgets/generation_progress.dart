import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';

import '../network/planner_api.dart';
import '../theme/app_colors.dart';

/// 서버가 알려 주는 진행 문장(task.message)을 화면의 단계 목록으로 바꾼다.
/// 단계 이름은 판넬의 알고리즘 순서와 맞췄다. 가짜 애니메이션이 아니라 서버 문장에 맞춰 넘어간다.
class GenerationStage {
  const GenerationStage(this.title, this.detail, this.pattern);
  final String title, detail;
  final Pattern pattern;

  static final stages = <GenerationStage>[
    GenerationStage('여행 조건 확인', '날짜·도시·공항·숙소를 검사해요', RegExp(r'요청|순서|조건')),
    GenerationStage(
      '도시·일차 배정과 하루 동선',
      '가까운 곳끼리 묶고 방문 순서를 정해요',
      RegExp(r'동선과 방문 시간'),
    ),
    GenerationStage('관광지 보충', '빈 시간에 주변 관광지를 채워요', RegExp(r'관광지를 보충')),
    GenerationStage('식당 찾기', '식사 시간에 맞는 실제 식당을 찾아요', RegExp(r'식당')),
    GenerationStage(
      '이동 시간 확인',
      '철도·버스 경로와 도착 시각을 맞춰요',
      RegExp(r'이동 시간|도착 시각|종료 시각|대안'),
    ),
    GenerationStage('교통 패스·결과 정리', '패스 비교와 일정 저장을 마무리해요', RegExp(r'결과를 정리|이동 정보')),
  ];

  /// 문장이 가리키는 단계 번호. 모르는 문장이면 -1
  static int indexOf(String message) {
    for (var i = stages.length - 1; i >= 0; i--) {
      if (message.contains(stages[i].pattern)) return i;
    }
    return -1;
  }

  /// "3/30일차" 같은 문장이면 0~1 진행률
  static double? dayFraction(String message) {
    final m = RegExp(r'(\d+)\s*/\s*(\d+)\s*일차').firstMatch(message);
    if (m == null) return null;
    final done = int.parse(m[1]!), total = int.parse(m[2]!);
    return total <= 0 ? null : (done / total).clamp(0.0, 1.0);
  }

  /// 홈 위에 띄우는 짧은 글자
  static String shortLabel(GenerationTask task, int reached) {
    if (task.status == 'WAITING_APPROVAL') return '확인 필요';
    if (!task.active) return task.status == 'SUCCEEDED' ? '생성 완료' : '생성 결과';
    if (reached < 0) return '생성 준비 중';
    return '${stages[reached].title} 중';
  }
}

/// 생성 작업 하나의 진행 카드: 단계 체크 목록 · 일차 진행 막대 · 걸린 시간
class GenerationProgressCard extends StatelessWidget {
  const GenerationProgressCard({
    super.key,
    required this.task,
    required this.reached,
    required this.startedAt,
    this.actions = const [],
  });

  final GenerationTask task;

  /// 지금까지 도달한 가장 먼 단계 (서버 문장이 잠깐 앞 단계로 돌아가도 체크는 유지)
  final int reached;
  final DateTime startedAt;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final stages = GenerationStage.stages;
    final done = task.status == 'SUCCEEDED';
    final failed = task.status == 'FAILED' || task.status == 'CANCELLED';
    final fraction = GenerationStage.dayFraction(task.message);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (task.active)
                StreamBuilder<int>(
                  stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
                  builder: (context, _) {
                    final s = DateTime.now().difference(startedAt).inSeconds;
                    return Text(
                      '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w700,
                        color: AppColors.textTertiary,
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            done
                ? '완성되어 자동 저장했어요.'
                : failed
                ? (task.status == 'CANCELLED'
                      ? '취소됐어요.'
                      : task.error ?? '생성에 실패했어요.')
                : task.message,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: failed ? AppColors.error : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          for (final (i, stage) in stages.indexed)
            _StageRow(
              stage: stage,
              state: done || i < reached
                  ? _StageState.done
                  : i == reached && task.active
                  ? _StageState.running
                  : _StageState.waiting,
              last: i == stages.length - 1,
              fraction: i == reached && task.active ? fraction : null,
            ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(alignment: WrapAlignment.end, spacing: 4, children: actions),
          ],
        ],
      ),
    );
  }
}

enum _StageState { done, running, waiting }

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.stage,
    required this.state,
    required this.last,
    this.fraction,
  });
  final GenerationStage stage;
  final _StageState state;
  final bool last;
  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      _StageState.done => AppColors.primary,
      _StageState.running => AppColors.primary,
      _StageState.waiting => AppColors.border,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state == _StageState.done
                        ? AppColors.primary
                        : Colors.white,
                    border: Border.all(color: color, width: 2),
                  ),
                  child: switch (state) {
                    _StageState.done => const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    _StageState.running => const Padding(
                      padding: EdgeInsets.all(3),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    _StageState.waiting => null,
                  },
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: state == _StageState.done
                          ? AppColors.primary
                          : AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stage.title,
                    style: TextStyle(
                      fontWeight: state == _StageState.waiting
                          ? FontWeight.w500
                          : FontWeight.w800,
                      color: state == _StageState.waiting
                          ? AppColors.textTertiary
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (state == _StageState.running) ...[
                    const SizedBox(height: 2),
                    Text(
                      stage.detail,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (fraction != null) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 6,
                          backgroundColor: AppColors.divider,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
