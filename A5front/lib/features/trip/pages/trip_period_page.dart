import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../widgets/trip_step_indicator.dart';
import '../widgets/trip_step_header.dart';
import '../widgets/trip_bottom_navigation.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/state/draft_autosave.dart';

// ===========================================================
// 여행 기간 입력 방식
//
// dateRange  : 정확한 여행 시작일 / 종료일 선택
// nightsOnly : 날짜가 정해지지 않은 경우 숙박 일수만 선택
// ===========================================================

enum TripPeriodInputType { dateRange, nightsOnly }

class TripPeriodPage extends StatefulWidget {
  const TripPeriodPage({super.key});

  @override
  State<TripPeriodPage> createState() => _TripPeriodPageState();
}

class _TripPeriodPageState extends State<TripPeriodPage>
    with DraftAutosave<TripPeriodPage> {
  @override
  void saveDraft() {
    if (!canSaveDraft) return;
    final d = TripDraft.instance;
    d.start = startDate;
    d.end = endDate;
    d.periodMode = inputType.name;
    d.nights = selectedNights;
    if (d.period != null) d.constrainDependentDates();
  }

  DateTime? startDate;
  DateTime? endDate;

  // =========================================================
  // 여행 기간 입력 상태
  //
  // 기본 입력 방식은 날짜 선택입니다.
  // 날짜 미선택하는 경우 기본값은 0박 1일입니다.
  // =========================================================

  TripPeriodInputType inputType = TripPeriodInputType.dateRange;
  int selectedNights = 0;

  late DateTime visibleMonth;

  @override
  void initState() {
    super.initState();
    final d = TripDraft.instance;
    startDate = d.start;
    endDate = d.end;
    selectedNights = d.nights;
    inputType = d.periodMode == 'nightsOnly'
        ? TripPeriodInputType.nightsOnly
        : TripPeriodInputType.dateRange;

    // 달력은 현재 달부터 표시
    final now = DateTime.now();
    visibleMonth = DateTime(now.year, now.month);
  }

  // =========================================================
  // 날짜 표시
  //
  // 예:
  // 2026-10-03(토)
  // =========================================================

  String _formatDate(DateTime? date) {
    if (date == null) return '날짜를 선택하세요';

    final weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final weekday = weekdays[date.weekday - 1];

    return '${DateFormat('yyyy-MM-dd').format(date)}($weekday)';
  }

  // =========================================================
  // 여행 일수 / 숙박일 계산
  //
  // 시작일과 종료일이 같은 경우:
  // 0박 1일
  // =========================================================

  int? get _tripDays {
    if (startDate == null || endDate == null) return null;
    return endDate!.difference(startDate!).inDays + 1;
  }

  int? get _tripNights {
    if (_tripDays == null) return null;
    return _tripDays! - 1;
  }

  // =========================================================
  // 다음 단계 이동 가능 여부
  //
  // 날짜 선택:
  // 시작일과 종료일이 모두 선택되어야 함
  //
  // 숙박 일정:
  // 0박 ~ 29박까지 허용
  // =========================================================

  bool get _canGoNext {
    if (inputType == TripPeriodInputType.dateRange) {
      return startDate != null && endDate != null;
    }

    return selectedNights >= 0 && selectedNights <= 29;
  }

  String get _nightsOnlyText {
    final days = selectedNights + 1;
    return '$selectedNights박 $days일 여행';
  }

  // =========================================================
  // 입력 방식 전환
  // =========================================================

  void _selectDateRangeMode() {
    setState(() {
      inputType = TripPeriodInputType.dateRange;
    });
  }

  void _selectNightsOnlyMode() {
    setState(() {
      inputType = TripPeriodInputType.nightsOnly;
    });
  }

  // =========================================================
  // 숙박 일정 증감
  //
  // 최소: 0박 1일
  // 최대: 29박 30일
  // =========================================================

  void _increaseNights() {
    if (selectedNights >= 29) return;

    setState(() {
      selectedNights++;
      inputType = TripPeriodInputType.nightsOnly;
    });
  }

  /// 숫자를 직접 입력 (0~29박)
  void _setNights(int nights) {
    setState(() {
      selectedNights = nights.clamp(0, 29);
      inputType = TripPeriodInputType.nightsOnly;
    });
  }

  void _decreaseNights() {
    if (selectedNights <= 0) return;

    setState(() {
      selectedNights--;
      inputType = TripPeriodInputType.nightsOnly;
    });
  }

  // =========================================================
  // 달력 월 이동
  //
  // 이전:
  // 현재 달 이전으로는 이동할 수 없음
  //
  // 다음:
  // 현재 시점 기준 최대 2년 뒤까지 이동 가능
  // =========================================================

  void _goPreviousMonth() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);

    if (visibleMonth.year == currentMonth.year &&
        visibleMonth.month == currentMonth.month) {
      return;
    }

    setState(() {
      visibleMonth = DateTime(visibleMonth.year, visibleMonth.month - 1);
    });
  }

  void _goNextMonth() {
    final now = DateTime.now();
    final limitMonth = DateTime(now.year + 2, now.month);

    if (visibleMonth.year == limitMonth.year &&
        visibleMonth.month == limitMonth.month) {
      return;
    }

    setState(() {
      visibleMonth = DateTime(visibleMonth.year, visibleMonth.month + 1);
    });
  }

  // =========================================================
  // 날짜 선택
  //
  // 처음 누른 날짜 → 당일치기 (시작일 = 종료일)
  // 그다음부터는 기간을 늘리거나 줄인다:
  //   시작일보다 앞 날짜 → 시작일을 앞으로
  //   종료일보다 뒤 날짜 → 종료일을 뒤로
  //   기간 안의 날짜     → 종료일을 그 날짜로 (시작일을 누르면 당일치기)
  // 완전히 새로 고르려면 "취소"를 누른다.
  // =========================================================

  void _selectDate(DateTime date) {
    final today = _dateOnly(DateTime.now());

    // 과거 날짜는 선택 불가
    if (date.isBefore(today)) return;

    setState(() {
      inputType = TripPeriodInputType.dateRange;
      final picked = nextDateRange(startDate, endDate, date);
      startDate = picked.$1;
      endDate = picked.$2;
    });
  }

  // =========================================================
  // 날짜 선택 취소 (처음부터 다시 고르기)
  // =========================================================

  void _resetDateRange() {
    setState(() {
      startDate = null;
      endDate = null;
    });
  }

  // 시간 정보를 제거하고 날짜만 비교하기 위한 함수
  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  // =========================================================
  // 다음 단계 이동
  //
  // 변경된 전체 흐름:
  // 1단계 여행 기간 → 2단계 여행 지역
  // =========================================================

  Future<void> _goNext() async {
    if (!_canGoNext) {
      showTripMessage(
        context,
        '여행 날짜를 선택하거나 날짜 미선택으로 여행 일수를 입력해주세요.',
        kind: TripMessageKind.error,
      );
      return;
    }

    if (inputType == TripPeriodInputType.nightsOnly) {
      startDate = null;
      endDate = null;
    }
    saveDraft();
    context.go(AppRoutes.tripRegion);
  }

  // =========================================================
  // 화면 구성
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final tripDays = _tripDays;
    final tripNights = _tripNights;

    final isDateRangeMode = inputType == TripPeriodInputType.dateRange;

    final isNightsOnlyMode = inputType == TripPeriodInputType.nightsOnly;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // =================================================
            // 1단계 상단 헤더
            //
            // 전체 단계 수는 TripStepHeader의 기본값이
            // 9단계로 변경되므로 여기서는 currentStep만 지정합니다.
            // =================================================

            const TripStepHeader(currentStep: 1),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TripStepIndicator(currentStep: 1),

                    const SizedBox(height: 34),

                    Text(
                      '여행 기간을\n선택해주세요.',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900, height: 1.25),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      '정확한 날짜를 선택하거나, 아직 날짜가 정해지지 않았다면 날짜 미선택할 수 있습니다.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),

                    const SizedBox(height: 28),

                    // =================================================
                    // 날짜 선택 / 날짜 미선택 모드 전환
                    // =================================================
                    _InputTypeSelector(
                      selectedType: inputType,
                      onDateRangeTap: _selectDateRangeMode,
                      onNightsOnlyTap: _selectNightsOnlyMode,
                    ),

                    const SizedBox(height: 22),

                    // =================================================
                    // 정확한 날짜 선택
                    // =================================================
                    if (isDateRangeMode)
                      _DateRangeCard(
                        visibleMonth: visibleMonth,
                        startDate: startDate,
                        endDate: endDate,
                        startDateText: _formatDate(startDate),
                        endDateText: _formatDate(endDate),
                        startSelected: startDate != null,
                        endSelected: endDate != null,
                        tripNights: tripNights,
                        tripDays: tripDays,
                        onPreviousMonth: _goPreviousMonth,
                        onNextMonth: _goNextMonth,
                        onDateTap: _selectDate,
                        onResetTap: _resetDateRange,
                      ),

                    // =================================================
                    // 날짜 미선택
                    // =================================================
                    if (isNightsOnlyMode) ...[
                      _NightsOnlyCard(
                        nights: selectedNights,
                        displayText: _nightsOnlyText,
                        onDecrease: _decreaseNights,
                        onIncrease: _increaseNights,
                        onTyped: _setNights,
                      ),

                      const SizedBox(height: 14),

                      const _NoticeBox(
                        text: '날짜를 선택하지 않을 경우 최대 29박 30일까지 선택할 수 있습니다.',
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // =================================================
            // 다음 → 2단계 여행 지역
            // =================================================
            TripBottomNavigation(onNext: _goNext),
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// 여행 기간 입력 방식 선택
//
// [날짜 선택] [날짜 미선택]
// ===========================================================

class _InputTypeSelector extends StatelessWidget {
  final TripPeriodInputType selectedType;
  final VoidCallback onDateRangeTap;
  final VoidCallback onNightsOnlyTap;

  const _InputTypeSelector({
    required this.selectedType,
    required this.onDateRangeTap,
    required this.onNightsOnlyTap,
  });

  @override
  Widget build(BuildContext context) {
    // 회색 바탕 위에 고른 쪽만 흰색으로 떠 있는 얇은 탭 (대형 앱 방식)
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.divider,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
      children: [
        Expanded(
          child: _InputTypeButton(
            title: '날짜 선택',
            selected: selectedType == TripPeriodInputType.dateRange,
            onTap: onDateRangeTap,
          ),
        ),

        const SizedBox(width: 4),

        Expanded(
          child: _InputTypeButton(
            title: '날짜 미선택',
            selected: selectedType == TripPeriodInputType.nightsOnly,
            onTap: onNightsOnlyTap,
          ),
        ),
      ],
      ),
    );
  }
}

// ===========================================================
// 입력 방식 선택 버튼
// ===========================================================

class _InputTypeButton extends StatelessWidget {
  final String title;
  final bool selected;
  final VoidCallback onTap;

  const _InputTypeButton({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      elevation: selected ? 1 : 0,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          child: Text(
            title,
            style: TextStyle(
              color: selected ? AppColors.navy : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 정확한 날짜 선택 카드
//
// 시작일 / 종료일 표시
// 달력 표시
// 선택한 여행 기간 표시
// ===========================================================

class _DateRangeCard extends StatelessWidget {
  final DateTime visibleMonth;
  final DateTime? startDate;
  final DateTime? endDate;

  final String startDateText;
  final String endDateText;

  final bool startSelected;
  final bool endSelected;

  final int? tripNights;
  final int? tripDays;

  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;

  final ValueChanged<DateTime> onDateTap;
  final VoidCallback onResetTap;

  const _DateRangeCard({
    required this.visibleMonth,
    required this.startDate,
    required this.endDate,
    required this.startDateText,
    required this.endDateText,
    required this.startSelected,
    required this.endSelected,
    required this.tripNights,
    required this.tripDays,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onDateTap,
    required this.onResetTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasSelectedRange = startDate != null || endDate != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // =================================================
          // 카드 제목 + 초기화
          // =================================================

          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                color: AppColors.primary,
                size: 22,
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Text(
                  '정확한 날짜 선택',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),

              if (hasSelectedRange)
                TextButton(
                  onPressed: onResetTap,
                  child: const Text(
                    '취소',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 18),

          // 시작일
          _DateRow(label: '시작일', value: startDateText, selected: startSelected),

          const SizedBox(height: 14),

          // 종료일
          _DateRow(label: '종료일', value: endDateText, selected: endSelected),

          const SizedBox(height: 18),

          // 달력
          _CalendarView(
            visibleMonth: visibleMonth,
            startDate: startDate,
            endDate: endDate,
            onPreviousMonth: onPreviousMonth,
            onNextMonth: onNextMonth,
            onDateTap: onDateTap,
          ),

          const SizedBox(height: 12),
          const _TapHint(),

          // 시작일과 종료일이 모두 선택되면
          // 계산된 숙박 기간 표시
          if (tripDays != null && tripNights != null) ...[
            const SizedBox(height: 14),

            _SelectedPeriodBox(
              text: tripNights == 0
                  ? '당일치기 (0박 1일) 여행'
                  : '$tripNights박 $tripDays일 여행',
            ),
          ],
        ],
      ),
    );
  }
}

// ===========================================================
// 달력
//
// 현재 달부터 최대 2년 뒤까지 표시합니다.
// ===========================================================

class _CalendarView extends StatelessWidget {
  final DateTime visibleMonth;
  final DateTime? startDate;
  final DateTime? endDate;

  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;

  final ValueChanged<DateTime> onDateTap;

  const _CalendarView({
    required this.visibleMonth,
    required this.startDate,
    required this.endDate,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onDateTap,
  });

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  bool _isSameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  // 시작일과 종료일 사이에 있는 날짜인지 확인
  bool _isInRange(DateTime date) {
    if (startDate == null || endDate == null) {
      return false;
    }

    final current = _dateOnly(date);
    final start = _dateOnly(startDate!);
    final end = _dateOnly(endDate!);

    return current.isAfter(start) && current.isBefore(end);
  }

  // 시작일 또는 종료일인지 확인
  bool _isRangeEdge(DateTime date) {
    if (startDate != null && _isSameDate(date, startDate!)) {
      return true;
    }

    if (endDate != null && _isSameDate(date, endDate!)) {
      return true;
    }

    return false;
  }

  // =========================================================
  // 현재 달의 달력 셀 생성
  //
  // 일요일부터 시작하도록 앞쪽 빈 칸을 추가하고
  // 마지막 주도 7칸이 되도록 빈 칸을 채웁니다.
  // =========================================================

  List<DateTime?> _buildMonthCells() {
    final firstDay = DateTime(visibleMonth.year, visibleMonth.month, 1);

    final lastDay = DateTime(visibleMonth.year, visibleMonth.month + 1, 0);

    final leadingEmptyCount = firstDay.weekday % 7;

    final cells = <DateTime?>[];

    for (int i = 0; i < leadingEmptyCount; i++) {
      cells.add(null);
    }

    for (int day = 1; day <= lastDay.day; day++) {
      cells.add(DateTime(visibleMonth.year, visibleMonth.month, day));
    }

    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    return cells;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = _dateOnly(now);

    final currentMonth = DateTime(now.year, now.month);

    final limitMonth = DateTime(now.year + 2, now.month);

    final canGoPrevious =
        !(visibleMonth.year == currentMonth.year &&
            visibleMonth.month == currentMonth.month);

    final canGoNext =
        !(visibleMonth.year == limitMonth.year &&
            visibleMonth.month == limitMonth.month);

    final monthTitle = DateFormat('yyyy년 M월').format(visibleMonth);

    final cells = _buildMonthCells();

    final weekdays = ['일', '월', '화', '수', '목', '금', '토'];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
      child: Column(
        children: [
          // =================================================
          // 월 이동
          // =================================================

          Row(
            children: [
              _MonthMoveButton(
                icon: Icons.chevron_left_rounded,
                onTap: canGoPrevious ? onPreviousMonth : null,
              ),

              Expanded(
                child: Text(
                  monthTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),

              _MonthMoveButton(
                icon: Icons.chevron_right_rounded,
                onTap: canGoNext ? onNextMonth : null,
              ),
            ],
          ),

          const SizedBox(height: 14),

          // =================================================
          // 요일
          // =================================================
          Row(
            children: weekdays.map((weekday) {
              final isSunday = weekday == '일';

              final isSaturday = weekday == '토';

              return Expanded(
                child: Text(
                  weekday,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSunday
                        ? AppColors.error
                        : isSaturday
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 8),

          // =================================================
          // 날짜 셀
          // =================================================
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cells.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 4,
              mainAxisExtent: 48,
            ),
            itemBuilder: (context, index) {
              final date = cells[index];

              if (date == null) {
                return const SizedBox.shrink();
              }

              final dateOnly = _dateOnly(date);

              final isPast = dateOnly.isBefore(today);

              final isToday = _isSameDate(dateOnly, today);

              final isSelectedEdge = _isRangeEdge(dateOnly);

              final isInSelectedRange = _isInRange(dateOnly);

              return _CalendarDayCell(
                date: dateOnly,
                isPast: isPast,
                isToday: isToday,
                isSelectedEdge: isSelectedEdge,
                isInSelectedRange: isInSelectedRange,
                onTap: () {
                  onDateTap(dateOnly);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// 달력 날짜 셀
//
// 과거 날짜       → 선택 불가
// 오늘            → 테두리 표시
// 시작일 / 종료일 → 파란색
// 기간 내부       → 연한 파란색
// ===========================================================

class _CalendarDayCell extends StatelessWidget {
  final DateTime date;
  final bool isPast;
  final bool isToday;
  final bool isSelectedEdge;
  final bool isInSelectedRange;

  final VoidCallback onTap;

  const _CalendarDayCell({
    required this.date,
    required this.isPast,
    required this.isToday,
    required this.isSelectedEdge,
    required this.isInSelectedRange,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isSelectedEdge
        ? Colors.white
        : isPast
        ? AppColors.textSecondary.withOpacity(0.45)
        : AppColors.textPrimary;

    final backgroundColor = isSelectedEdge
        ? AppColors.primary
        : isInSelectedRange
        ? AppColors.primary.withOpacity(0.12)
        : Colors.transparent;

    // 넓은 화면에서도 날짜 동그라미가 커지지 않도록 크기를 고정한다
    return Center(
      child: SizedBox(
        width: 44,
        height: 44,
        child: Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: isPast ? null : onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: isToday && !isSelectedEdge
                ? Border.all(color: AppColors.primary)
                : null,
          ),
          child: Text(
            '${date.day}',
            style: TextStyle(
              color: textColor,
              fontWeight: isSelectedEdge || isToday
                  ? FontWeight.w900
                  : FontWeight.w700,
            ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}

// ===========================================================
// 이전 달 / 다음 달 이동 버튼
// ===========================================================

class _MonthMoveButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _MonthMoveButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;

    return Material(
      color: disabled ? AppColors.border.withOpacity(0.45) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            color: disabled ? AppColors.textSecondary : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 날짜 미선택 카드
//
// 정확한 날짜가 정해지지 않은 경우
// 0박 1일 ~ 29박 30일까지 선택할 수 있습니다.
// ===========================================================

class _NightsOnlyCard extends StatelessWidget {
  final int nights;
  final String displayText;

  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final ValueChanged<int> onTyped;

  const _NightsOnlyCard({
    required this.nights,
    required this.displayText,
    required this.onDecrease,
    required this.onIncrease,
    required this.onTyped,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.hotel_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    '날짜 미선택',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '정확한 날짜가 정해지지 않았을 때 사용할 수 있습니다.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ),

            const SizedBox(height: 20),

            // =================================================
            // 숙박일 증감
            // =================================================
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _RoundIconButton(
                  icon: Icons.remove_rounded,
                  onTap: onDecrease,
                  disabled: nights <= 0,
                ),

                const SizedBox(width: 24),

                Column(
                  children: [
                    // 숫자를 눌러 직접 입력할 수도 있다
                    _NightsField(nights: nights, onTyped: onTyped),

                    const SizedBox(height: 4),

                    Text(
                      '${nights + 1}일',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),

                const SizedBox(width: 24),

                _RoundIconButton(
                  icon: Icons.add_rounded,
                  onTap: onIncrease,
                  disabled: nights >= 29,
                ),
              ],
            ),

            const SizedBox(height: 18),

            const SizedBox(height: 10),

            Text(
              '− + 버튼을 누르거나, 숫자를 눌러 직접 입력할 수 있어요.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),

            const SizedBox(height: 14),

            _SelectedPeriodBox(text: displayText),
          ],
        ),
      ),
    );
  }
}

/// 숙박 수 입력칸: "3 박" 처럼 보이고, 누르면 숫자 키보드로 바로 고칠 수 있다
class _NightsField extends StatefulWidget {
  const _NightsField({required this.nights, required this.onTyped});
  final int nights;
  final ValueChanged<int> onTyped;

  @override
  State<_NightsField> createState() => _NightsFieldState();
}

class _NightsFieldState extends State<_NightsField> {
  late final _controller = TextEditingController(text: '${widget.nights}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // 입력을 마치면(포커스가 빠지면) 0~29 범위로 맞춰 다시 보여 준다
    _focus.addListener(() {
      if (!_focus.hasFocus) _controller.text = '${widget.nights}';
    });
  }

  @override
  void didUpdateWidget(covariant _NightsField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // − + 버튼으로 바뀐 값은 칸에도 반영 (입력 중일 때는 건드리지 않음)
    if (!_focus.hasFocus && _controller.text != '${widget.nights}') {
      _controller.text = '${widget.nights}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 64,
          child: TextField(
            key: const ValueKey('period-nights-input'),
            controller: _controller,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 2,
            style: style,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              counterText: '',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
            onChanged: (text) {
              final n = int.tryParse(text);
              if (n != null) widget.onTyped(n);
            },
            onSubmitted: (_) => _focus.unfocus(),
          ),
        ),
        const SizedBox(width: 4),
        Text('박', style: style),
      ],
    );
  }
}

/// 달력 아래 사용법 한 줄
class _TapHint extends StatelessWidget {
  const _TapHint();

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(
        Icons.touch_app_rounded,
        size: 18,
        color: AppColors.textSecondary,
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          '날짜를 한 번 누르면 당일치기로 정해져요. 다른 날짜를 누르면 그 날짜까지 기간이 늘어나요.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ),
    ],
  );
}

/// 달력에서 날짜를 눌렀을 때 새 (시작일, 종료일).
/// 처음엔 당일치기, 그다음부터는 누른 날짜까지 기간을 늘리거나 줄인다.
/// 숙소 숙박 기간 달력도 같은 규칙을 쓴다.
(DateTime, DateTime) nextDateRange(
  DateTime? start,
  DateTime? end,
  DateTime tapped,
) {
  final d = DateTime(tapped.year, tapped.month, tapped.day);
  if (start == null) return (d, d);
  final s = DateTime(start.year, start.month, start.day);
  final e = end == null ? s : DateTime(end.year, end.month, end.day);
  if (d.isBefore(s)) return (d, e); // 앞으로 늘리기
  if (d.isAfter(e)) return (s, d); // 뒤로 늘리기
  return (s, d); // 기간 안: 종료일을 그 날짜로 (시작일이면 당일치기)
}

// ===========================================================
// 안내 박스
// ===========================================================

class _NoticeBox extends StatelessWidget {
  final String text;

  const _NoticeBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppColors.primary,
            size: 20,
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// 숙박일 증감 원형 버튼
// ===========================================================

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool disabled;

  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: disabled
          ? AppColors.border.withOpacity(0.45)
          : AppColors.primary.withOpacity(0.1),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: disabled ? null : onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(
            icon,
            color: disabled ? AppColors.textSecondary : AppColors.primary,
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 선택된 여행 기간 표시
// ===========================================================

class _SelectedPeriodBox extends StatelessWidget {
  final String text;

  const _SelectedPeriodBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 16,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

// ===========================================================
// 시작일 / 종료일 표시 행
// ===========================================================

class _DateRow extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;

  const _DateRow({
    required this.label,
    required this.value,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800),
          ),

          const Spacer(),

          Text(
            value,
            style: TextStyle(
              color: selected ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
