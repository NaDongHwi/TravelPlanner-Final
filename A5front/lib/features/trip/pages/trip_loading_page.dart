import '../../../core/widgets/app_dialog_actions.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/theme/app_colors.dart';

class TripLoadingPage extends StatefulWidget {
  const TripLoadingPage({super.key, this.api});
  final PlannerApi? api;
  @override
  State<TripLoadingPage> createState() => _TripLoadingPageState();
}

class _TripLoadingPageState extends State<TripLoadingPage> {
  PlannerApi get api => widget.api ?? PlannerApi.instance;
  GenerationTask? _task;
  String? _error;
  bool _checking = true, _cancelling = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generate());
  }

  Future<void> _generate() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await TripDraft.instance.persistPinnedInputs();
      if (!mounted) return;
      final request = TripDraft.instance.toRequest();
      final validation = await api.validatePlan(request);
      if (!mounted) return;
      if (validation['isWarning'] == true) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('일정 검토'),
            content: Text('${validation['warningMessage']}'),
            actions: [
              AppDialogActions(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('조건 수정'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('계속 생성'),
                  ),
                ],
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (proceed != true) {
          context.go(AppRoutes.tripPeriod);
          return;
        }
      }
      final task = api.startGeneration(request);
      TripDraft.instance.resetInputs();
      _task = task;
      if (mounted) context.go(AppRoutes.home);
    } catch (e) {
      if (mounted)
        setState(() {
          _checking = false;
          _error = e.toString();
        });
    }
  }

  /// 서버 오류 앞에 붙는 "HTTP 400:" 같은 꼬리표는 사용자에게 보여 주지 않는다
  static String _plain(String text) => text
      .replaceFirst(RegExp(r'^(PlannerApiException:\s*)?(HTTP \d+:\s*)?'), '')
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .trim();

  Future<void> _cancel() async {
    setState(() => _cancelling = true);
    try {
      await api.cancelGeneration(_task!.id);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) context.go(AppRoutes.home);
    },
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('일정 생성'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(AppRoutes.home),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
            child: ListenableBuilder(
              listenable: api,
              builder: (context, _) {
                final failed = _error != null || _task?.status == 'FAILED';
                final message = _plain(
                  _error ??
                      (_checking
                          ? '날짜·도시·공항·숙소가 맞는지 확인하고 있어요.'
                          : _task?.status == 'FAILED'
                          ? (_task?.error ?? '생성에 실패했습니다.')
                          : _task?.status == 'SUCCEEDED'
                          ? '일정이 완성되었습니다.'
                          : _task?.message ?? ''),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: failed
                              ? AppColors.emergencyBackground
                              : AppColors.primarySoft,
                        ),
                        child: failed
                            ? const Icon(
                                Icons.error_outline_rounded,
                                size: 36,
                                color: AppColors.error,
                              )
                            : const Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      failed ? '일정을 만들 수 없어요' : '여행 조건을 확인하고 있어요',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          height: 1.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (failed) ...[
                      const SizedBox(height: 8),
                      const Text(
                        '조건을 고친 뒤 다시 생성해 주세요. 입력한 내용은 그대로 남아 있어요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (_task?.active == true)
                      OutlinedButton(
                        onPressed: _cancelling || _task?.status == 'CANCELLING'
                            ? null
                            : _cancel,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 54),
                        ),
                        child: Text(
                          _cancelling || _task?.status == 'CANCELLING'
                              ? '취소 처리 중…'
                              : '생성 취소',
                        ),
                      ),
                    if (_task?.result != null)
                      FilledButton(
                        onPressed: () => context.go(
                          AppRoutes.generated,
                          extra: _task!.result,
                        ),
                        child: const Text('완성된 일정 보기'),
                      ),
                    if (_error != null) ...[
                      FilledButton(
                        onPressed: () => context.go(AppRoutes.tripPeriod),
                        child: const Text('조건 수정하기'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextButton(
                      onPressed: () => context.go(AppRoutes.home),
                      child: const Text('홈으로'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
