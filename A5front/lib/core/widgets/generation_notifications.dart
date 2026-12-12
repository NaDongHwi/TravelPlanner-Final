import 'dart:async';
import 'app_dialog_actions.dart';
import 'end_time_approval_dialog.dart';
import '../services/generation_background.dart';
import 'package:flutter/material.dart';
import '../network/planner_api.dart';
import '../router/app_router.dart';
import '../theme/app_colors.dart';
import 'generation_progress.dart';

class GenerationNotifications extends StatefulWidget {
  const GenerationNotifications({super.key, required this.child, this.api});
  final Widget child;
  final PlannerApi? api;
  @override
  State<GenerationNotifications> createState() =>
      _GenerationNotificationsState();
}

class _GenerationNotificationsState extends State<GenerationNotifications>
    with WidgetsBindingObserver {
  PlannerApi get api => widget.api ?? PlannerApi.instance;
  final _notified = <String>{};
  final _approvalShown = <String>{};
  final _hidden = <String>{};
  // 진행 화면용: 작업을 처음 본 시각, 지금까지 도달한 가장 먼 단계, 자동으로 연 작업
  final _startedAt = <String, DateTime>{};
  final _reached = <String, int>{};
  final _autoOpened = <String>{};
  bool _jobsOpen = false;
  // 열려 있는 진행 화면(아래에서 올라오는 판). 완료 창에서 "일정 보기"를 누르면 먼저 닫는다
  BuildContext? _jobsContext;
  final _expiry = <Timer>[];
  bool _showing = false, _resumed = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    api.addListener(_changed);
    _openSystemNotification();
  }

  @override
  void dispose() {
    for (final timer in _expiry) {
      timer.cancel();
    }
    api.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed) {
      _openSystemNotification();
      _changed();
    }
  }

  Future<void> _openSystemNotification() async {
    if (!GenerationBackground.enabled) return;
    try {
      final job = await GenerationBackground.channel.invokeMethod<String>(
        'takeTappedJob',
      );
      if (job != null && api.isLoggedIn) {
        await api.resumeGenerationJob(job);
        _changed();
        return;
      }
      final plan = await GenerationBackground.channel.invokeMethod<int>(
        'takeTappedPlan',
      );
      if (plan == null || !api.isLoggedIn) return;
      final revision = api.sessionRevision;
      final data = await api.getPlan(plan);
      if (!mounted || revision != api.sessionRevision) return;
      for (final task in api.generationTasks) {
        if ((task.result?['response'] as Map?)?['planId'] == plan)
          _notified.add(task.id);
      }
      appRouter.go(AppRoutes.generated, extra: data);
    } catch (_) {
      /* The saved itinerary remains available after reconnecting. */
    }
  }

  void _track() {
    for (final task in api.generationTasks) {
      _startedAt.putIfAbsent(task.id, DateTime.now);
      final stage = GenerationStage.indexOf(task.message);
      if (stage > (_reached[task.id] ?? -1)) _reached[task.id] = stage;
    }
  }

  void _changed() {
    if (!mounted) return;
    _track();
    setState(() {});
    // 새 생성 작업이 시작되면 진행 화면을 한 번 자동으로 띄운다 (닫고 홈에서 기다려도 된다)
    final fresh = api.generationTasks
        .where((t) => t.active && !_autoOpened.contains(t.id))
        .toList();
    if (fresh.isNotEmpty) {
      _autoOpened.addAll(fresh.map((t) => t.id));
      if (_resumed && !_jobsOpen)
        WidgetsBinding.instance.addPostFrameCallback((_) => _jobs());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _announce());
  }

  Future<void> _announce() async {
    if (!mounted || _showing || !_resumed) return;
    final waiting = api.generationTasks.where(
      (t) =>
          t.status == 'WAITING_APPROVAL' &&
          t.endTimeApproval != null &&
          !_approvalShown.contains(
            '${t.revision}:${t.id}:${t.endTimeApproval!['decisionId']}',
          ),
    );
    if (waiting.isNotEmpty) {
      await _showEndTimeApproval(waiting.first);
      return;
    }
    final ready = api.generationTasks.where(
      (t) =>
          (t.status == 'SUCCEEDED' || t.status == 'FAILED') &&
          !_notified.contains(t.id),
    );
    if (ready.isEmpty) return;
    final context = generationNavigatorKey.currentContext;
    if (context == null) return;
    final task = ready.first;
    _showing = true;
    _notified.add(task.id);
    final revision = api.sessionRevision;
    final open = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          task.status == 'SUCCEEDED'
              ? (task.request['researchPlanId'] != null
                    ? '교통비 계산 완료'
                    : task.request['regeneratePlanId'] != null
                    ? '일정 다시 짜기 완료'
                    : '일정 생성 완료')
              : '작업 실패',
        ),
        content: Text(
          task.status == 'SUCCEEDED'
              ? (task.request['researchPlanId'] != null
                    ? '${task.title} 거리 평균 교통비 계산이 끝났습니다.\n${(task.result?['response'] as Map?)?['transportResearch']?['message'] ?? '확인된 구간은 반영하고 미확인 구간은 유지했습니다.'}'
                    : task.request['regeneratePlanId'] != null
                    ? (task.request['regenerateMode'] == 'different'
                          ? '${task.title} 일정을 다른 장소 위주로 다시 짜서 기존 일정과 바꿨습니다.'
                          : '${task.title} 일정을 같은 조건으로 다시 짜서 기존 일정과 바꿨습니다.')
                    : '${task.title} 일정이 완성되어 저장되었습니다.')
              : task.error ?? '생성 중 오류가 발생했습니다.',
        ),
        actions: [
          AppDialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('닫기'),
              ),
              if (task.result != null)
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('일정 보기'),
                ),
            ],
          ),
        ],
      ),
    );
    _showing = false;
    _expiry.add(
      Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _hidden.add(task.id));
      }),
    );
    if (open == true && revision == api.sessionRevision) {
      _hidden.add(task.id);
      final sheet = _jobsContext;
      if (_jobsOpen && sheet != null && sheet.mounted) Navigator.pop(sheet);
      appRouter.go(AppRoutes.generated, extra: task.result);
    }
    _changed();
  }

  Future<void> _showEndTimeApproval(GenerationTask task) async {
    final context = generationNavigatorKey.currentContext;
    final approval = task.endTimeApproval;
    if (!mounted || _showing || context == null || approval == null) return;
    _approvalShown.add('${task.revision}:${task.id}:${approval['decisionId']}');
    _showing = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => EndTimeApprovalDialog(
          api: api,
          task: task,
          approval: Map<String, dynamic>.from(approval),
        ),
      );
    } finally {
      _showing = false;
      if (mounted) _changed();
    }
  }

  Future<void> _jobs() async {
    final context = generationNavigatorKey.currentContext;
    if (context == null || _jobsOpen) return;
    _jobsOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.background,
        builder: (c) {
          _jobsContext = c;
          return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .8,
            child: ListenableBuilder(
              listenable: api,
              builder: (c, _) {
                _track();
                // 이미 확인한 완료 결과는 빼고, 진행 중이거나 아직 안 본 결과만 보여 준다
                final tasks = api.generationTasks.reversed
                    .where((t) => t.active || !_hidden.contains(t.id))
                    .toList();
                final anyActive = tasks.any((t) => t.active);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                        children: [
                          Text(
                            anyActive ? '일정을 만들고 있어요' : '일정 생성 결과',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (anyActive)
                            const Text(
                              '긴 여행은 몇 분 걸릴 수 있어요. 이 창을 닫고 다른 화면을 써도 서버에서 계속 만들고, 끝나면 알려 드려요.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 16),
                          for (final task in tasks)
                            GenerationProgressCard(
                              task: task,
                              reached: _reached[task.id] ?? -1,
                              startedAt: _startedAt[task.id] ?? DateTime.now(),
                              actions: [
                                if (task.status == 'WAITING_APPROVAL' &&
                                    task.endTimeApproval != null)
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 40),
                                    ),
                                    onPressed: () {
                                      Navigator.pop(c);
                                      _showEndTimeApproval(task);
                                    },
                                    child: const Text('종료 시간 선택'),
                                  ),
                                if (task.active && task.status != 'CANCELLING')
                                  TextButton(
                                    onPressed: () async {
                                      try {
                                        await api.cancelGeneration(task.id);
                                      } catch (e) {
                                        if (c.mounted)
                                          ScaffoldMessenger.of(c).showSnackBar(
                                            SnackBar(
                                              content: Text(e.toString()),
                                            ),
                                          );
                                      }
                                    },
                                    child: const Text('생성 취소'),
                                  ),
                                if (task.result != null)
                                  TextButton(
                                    onPressed: () {
                                      _hidden.add(task.id);
                                      Navigator.pop(c);
                                      appRouter.go(
                                        AppRoutes.generated,
                                        extra: task.result,
                                      );
                                    },
                                    child: const Text('일정 보기'),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: FilledButton(
                        onPressed: () => Navigator.pop(c),
                        child: Text(anyActive ? '홈에서 기다리기' : '닫기'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
        },
      );
    } finally {
      _jobsOpen = false;
      _jobsContext = null;
      // 창을 닫으면 그 안에서 본 완료 결과는 확인한 것으로 보고 다음부터 숨긴다
      final seen = api.generationTasks
          .where((t) => !t.active)
          .map((t) => t.id)
          .toList();
      if (mounted && seen.isNotEmpty) setState(() => _hidden.addAll(seen));
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobs = api.generationTasks
        .where((t) => t.active || !_hidden.contains(t.id))
        .toList();
    final active = jobs.where((t) => t.active).length;
    final waiting = jobs.where((t) => t.status == 'WAITING_APPROVAL').length;
    return Stack(
      children: [
        widget.child,
        if (jobs.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            // 아래 탭 메뉴(64) 바로 위에 떠 있는 알약 모양 버튼
            bottom: MediaQuery.paddingOf(context).bottom + 76,
            child: Center(
              child: Material(
                color: AppColors.navy,
                elevation: 6,
                shadowColor: Colors.black38,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _jobs,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (active > 0)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        else
                          const Icon(
                            Icons.task_alt_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        const SizedBox(width: 10),
                        Text(
                          waiting > 0
                              ? '확인 필요 $waiting'
                              : active > 0
                              ? GenerationStage.shortLabel(
                                      jobs.firstWhere((t) => t.active),
                                      _reached[jobs
                                              .firstWhere((t) => t.active)
                                              .id] ??
                                          -1,
                                    ) +
                                    (active > 1 ? ' 외 ${active - 1}' : '')
                              : '생성 결과 보기',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
