import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_dialog_actions.dart';
import 'trip_summary.dart';

/// 메인 화면과 내 여행 전체 목록이 함께 쓰는 동작

/// 다가오는·진행 중 여행(가까운 순) → 날짜 미정 → 지난 여행(최근 순)
List<TripSummary> sortTrips(List<TripSummary> trips, DateTime today) {
  int group(TripSummary t) => !t.dated ? 1 : (t.isPast(today) ? 2 : 0);
  final sorted = [...trips];
  sorted.sort((a, b) {
    final g = group(a).compareTo(group(b));
    if (g != 0) return g;
    if (group(a) == 0) return a.start!.compareTo(b.start!);
    if (group(a) == 2) return b.end!.compareTo(a.end!);
    return b.id.compareTo(a.id);
  });
  return sorted;
}

/// 처음 고를 여행: 진행 중이거나 가장 가까운 다가오는 여행, 없으면 목록 첫 번째
TripSummary? defaultTrip(List<TripSummary> sorted, DateTime today) {
  for (final t in sorted) {
    if (t.dated && !t.isPast(today)) return t;
  }
  return sorted.firstOrNull;
}

Future<void> openTrip(BuildContext context, PlannerApi api, int id) async {
  try {
    final data = await api.getPlan(id);
    if (context.mounted) context.go(AppRoutes.generated, extra: data);
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('일정을 열지 못했습니다. $e')));
  }
}

Future<bool> deleteTrip(
  BuildContext context,
  PlannerApi api,
  TripSummary trip,
) async {
  final ok = await showAppConfirmDialog(
    context: context,
    title: '여행을 삭제할까요?',
    message: '${trip.title} 일정이 삭제됩니다. 되돌릴 수 없어요.',
    confirmText: '삭제',
    type: AppConfirmDialogType.danger,
  );
  if (!ok || !context.mounted) return false;
  try {
    await api.deletePlan(trip.id);
    return true;
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('삭제하지 못했습니다. $e')));
    return false;
  }
}

/// 여행 제목 바꾸기: 지금 제목이 채워진 입력창을 띄우고, 저장하면 서버에 반영한다. 바꿨으면 true
Future<bool> renameTrip(
  BuildContext context,
  PlannerApi api,
  TripSummary trip,
) async {
  final controller = TextEditingController(text: trip.title);
  final title = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('제목 바꾸기'),
      content: TextField(
        key: const ValueKey('trip-title-input'),
        controller: controller,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: '예: 가족 오사카 여행',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        AppDialogActions(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, controller.text),
              child: const Text('저장'),
            ),
          ],
        ),
      ],
    ),
  );
  controller.dispose();
  final value = title?.trim() ?? '';
  if (value.isEmpty || value == trip.title || !context.mounted) return false;
  try {
    await api.updatePlanTitle(trip.id, value);
    if (context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('제목을 바꿨어요.')));
    return true;
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('제목을 바꾸지 못했습니다. $e')));
    return false;
  }
}

/// 모든 여행의 태그 (자주 쓴 순)
List<String> allTags(List<TripSummary> trips) {
  final count = <String, int>{};
  for (final t in trips) {
    for (final tag in t.tags) {
      count[tag] = (count[tag] ?? 0) + 1;
    }
  }
  final tags = count.keys.toList()
    ..sort((a, b) => count[b]!.compareTo(count[a]!));
  return tags;
}
