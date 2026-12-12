import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/state/draft_autosave.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/reveal_on_focus.dart';
import '../widgets/place_check_status.dart';
import '../widgets/place_picker_page.dart';
import '../widgets/trip_bottom_navigation.dart';
import '../widgets/trip_step_header.dart';
import '../widgets/trip_step_indicator.dart';

class TripFixedSchedulePage extends StatefulWidget {
  const TripFixedSchedulePage({super.key});

  @override
  State<TripFixedSchedulePage> createState() => _TripFixedSchedulePageState();
}

class _TripFixedSchedulePageState extends State<TripFixedSchedulePage>
    with DraftAutosave<TripFixedSchedulePage> {
  TimeOfDay? selectedEndTime;
  static TimeOfDay? readTime(dynamic value) {
    final p = value?.toString().split(':');
    return p == null
        ? null
        : TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  @override
  void saveDraft() {
    if (!canSaveDraft) return;
    final d = TripDraft.instance;
    d.fixedSchedules = fixedSchedules
        .map(
          (e) => <String, dynamic>{
            'name': e.place,
            'date': e.date == null ? null : TripDraft.date(e.date!),
            'startTime': '${TripDraft.time(e.time)}:00',
            'endTime': '${TripDraft.time(e.endTime)}:00',
            if (e.placeId != null) 'placeId': e.placeId,
            if (e.latitude != null) 'latitude': e.latitude,
            if (e.longitude != null) 'longitude': e.longitude,
            if (e.address != null) 'address': e.address,
          },
        )
        .toList();
    d.fixedScheduleInput = {
      'name': placeController.text,
      'date': selectedDate == null ? null : TripDraft.date(selectedDate!),
      'startTime': selectedTime == null ? null : TripDraft.time(selectedTime!),
      'endTime': selectedEndTime == null
          ? null
          : TripDraft.time(selectedEndTime!),
    };
  }

  @override
  void initState() {
    super.initState();
    final d = TripDraft.instance;
    for (final e in d.fixedSchedules) {
      fixedSchedules.add(
        _FixedScheduleItem(
          date: DateTime.tryParse(e['date']?.toString() ?? ''),
          time: readTime(e['startTime'])!,
          endTime: readTime(e['endTime'])!,
          place: e['name'].toString(),
          placeId: e['placeId']?.toString(),
          latitude: (e['latitude'] as num?)?.toDouble(),
          longitude: (e['longitude'] as num?)?.toDouble(),
          address: e['address']?.toString(),
        ),
      );
    }
    final f = d.fixedScheduleInput;
    selectedDate = DateTime.tryParse(f['date']?.toString() ?? '');
    selectedTime = readTime(f['startTime']);
    selectedEndTime = readTime(f['endTime']);
    placeController.text = f['name']?.toString() ?? '';
  }

  DateTime? selectedDate;
  TimeOfDay? selectedTime;

  final TextEditingController placeController = TextEditingController();

  final List<_FixedScheduleItem> fixedSchedules = [];

  /// 지금 입력 중인 장소의 확인 결과 (지도에서 고르거나 확인한 곳). 글자를 바꾸면 지운다
  Map<String, dynamic>? _confirmed;
  bool _inputNotFound = false;

  bool get _inputConfirmed =>
      _confirmed != null &&
      (_confirmed!['name']?.toString().trim() ?? '') ==
          placeController.text.trim();

  void _message(String text, {TripMessageKind kind = TripMessageKind.info}) =>
      showTripMessage(context, text, kind: kind);

  /// "지도에서 찾기": 지도에서 검색하거나 눌러서 장소를 고른다
  Future<void> _pickOnMap() async {
    final picked = await pickPlaceOnMap(
      context,
      initialQuery: placeController.text,
      title: '고정 일정 장소 찾기',
    );
    if (!mounted || picked == null) return;
    final name = picked['name']?.toString().trim() ?? '';
    if (name.isEmpty) return;
    setState(() {
      placeController.text = name;
      _confirmed = picked;
      _inputNotFound = false;
    });
    PlannerApi.instance.rememberPlace(name, picked);
    saveDraft();
    _message('장소를 골랐어요: $name', kind: TripMessageKind.success);
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  /// 같은 날 이미 넣은 고정 일정과 시간이 겹치면 그 일정
  _FixedScheduleItem? _overlapping(DateTime date, TimeOfDay from, TimeOfDay to) {
    for (final item in fixedSchedules) {
      if (item.date == null || !DateUtils.isSameDay(item.date, date)) continue;
      if (_minutes(from) < _minutes(item.endTime) &&
          _minutes(item.time) < _minutes(to)) {
        return item;
      }
    }
    return null;
  }

  @override
  void dispose() {
    placeController.dispose();
    super.dispose();
  }

  // =========================================================
  // 고정 일정 날짜 선택
  // =========================================================

  Future<void> _pickDate() async {
    final range = TripDraft.instance.period;
    if (range == null) {
      _message('먼저 여행 기간을 선택하세요.', kind: TripMessageKind.error);
      return;
    }
    if (TripDraft.instance.isUndated) {
      final picked = await showDialog<DateTime>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('여행 일차 선택'),
          children: [
            for (var day = 1; day <= TripDraft.instance.tripDays; day++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(
                  context,
                  TripDraft.instance.inputBase.add(Duration(days: day - 1)),
                ),
                child: Text('$day일차'),
              ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() => selectedDate = picked);
        saveDraft();
      }
      return;
    }
    final picked = await showDatePicker(
      context: context,
      firstDate: range.start,
      lastDate: range.end,
      initialDate:
          selectedDate != null && TripDraft.instance.containsDate(selectedDate!)
          ? selectedDate!
          : range.start,
      helpText: '고정 일정 날짜 선택',
      cancelText: '취소',
      confirmText: '선택',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );

    if (picked == null) {
      return;
    }

    setState(() {
      selectedDate = picked;
    });
  }

  // =========================================================
  // 고정 일정 시간 선택
  // =========================================================

  Future<void> _pickTime({bool isEnd = false}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (isEnd ? selectedEndTime : selectedTime) ??
          const TimeOfDay(hour: 10, minute: 0),
      helpText: '고정 일정 시간 선택',
      cancelText: '취소',
      confirmText: '선택',
    );

    if (picked == null) {
      return;
    }

    setState(() {
      if (isEnd) {
        selectedEndTime = picked;
      } else {
        selectedTime = picked;
      }
    });
  }

  // =========================================================
  // 날짜 표시
  // yyyy-MM-dd(요일) 형식
  // =========================================================

  String _formatDate(DateTime? date) {
    if (date == null) {
      return '날짜 선택';
    }

    if (TripDraft.instance.isUndated)
      return '${date.difference(TripDraft.instance.inputBase).inDays + 1}일차';
    final weekdays = ['월', '화', '수', '목', '금', '토', '일'];

    final weekday = weekdays[date.weekday - 1];

    return '${DateFormat('yyyy-MM-dd').format(date)}($weekday)';
  }

  // =========================================================
  // 시간 선택 화면 표시
  // 오전 / 오후 12시간 형식
  // =========================================================

  String _formatTime(TimeOfDay? time) {
    if (time == null) {
      return '시간 선택';
    }

    final isAm = time.hour < 12;

    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;

    final minute = time.minute.toString().padLeft(2, '0');

    return '${isAm ? '오전' : '오후'} $hour:$minute';
  }

  // =========================================================
  // 등록된 일정의 시간 표시
  // 24시간 형식
  // =========================================================

  String _formatTime24(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');

    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  // =========================================================
  // 현재 입력 중인 고정 일정 전체 초기화
  //
  // 고정 일정 추가 카드 우측 상단의 X 버튼을 누르면
  // 날짜 / 시간 / 장소를 한 번에 지웁니다.
  // =========================================================

  void _clearCurrentInput() {
    FocusScope.of(context).unfocus();

    setState(() {
      selectedDate = null;
      selectedTime = null;
      selectedEndTime = null;
      placeController.clear();
      _confirmed = null;
      _inputNotFound = false;
    });
  }

  // =========================================================
  // 고정 일정 추가
  // =========================================================

  bool _checkingPlace = false;

  Future<void> _addFixedSchedule() async {
    if (_checkingPlace) return;
    var place = placeController.text.trim();

    if (selectedDate == null ||
        selectedTime == null ||
        selectedEndTime == null ||
        place.isEmpty) {
      _message('날짜, 시간, 장소를 모두 입력해주세요.', kind: TripMessageKind.error);
      return;
    }

    if (_minutes(selectedEndTime!) <= _minutes(selectedTime!)) {
      _message('종료 시간은 시작 시간보다 늦어야 합니다.', kind: TripMessageKind.error);
      return;
    }

    // 같은 날 이미 넣은 일정과 시간이 겹치면 막는다
    final clash = _overlapping(selectedDate!, selectedTime!, selectedEndTime!);
    if (clash != null) {
      _message(
        '같은 날 ${_formatTime24(clash.time)}~${_formatTime24(clash.endTime)} '
        '${clash.place} 일정과 시간이 겹쳐요. 시간을 바꾸거나 기존 일정을 지워 주세요.',
        kind: TripMessageKind.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();

    // 지도에서 고른(또는 이미 확인한) 장소면 다시 묻지 않는다.
    // 아니면 적은 장소가 구글 지도(일본)에 실제로 있는지 먼저 확인한다.
    Map<String, dynamic>? found = _inputConfirmed ? _confirmed : null;
    if (found == null) {
      setState(() => _checkingPlace = true);
      try {
        found = await PlannerApi.instance.lookupPlace(place);
      } catch (_) {
        found = null; // 서버에 못 물어보면 막지 않고 그대로 둔다 (생성할 때 서버가 다시 확인)
      }
      if (!mounted) return;
      setState(() => _checkingPlace = false);
    }
    if (found != null && found['found'] != true) {
      setState(() => _inputNotFound = true);
      _message(
        "'$place'을(를) 구글 지도에서 찾지 못했어요. \"지도에서 찾기\"로 골라 보세요.",
        kind: TripMessageKind.error,
      );
      return;
    }
    if (found != null) {
      final name = found['name']?.toString().trim() ?? '';
      if (name.isNotEmpty) place = name;
    }
    final confirmedPlace = place;
    final confirmed = found != null && found['found'] == true ? found : null;
    final dateText = _formatDate(selectedDate);
    final timeText =
        '${_formatTime24(selectedTime!)}~${_formatTime24(selectedEndTime!)}';

    setState(() {
      fixedSchedules.add(
        _FixedScheduleItem(
          date: selectedDate!,
          time: selectedTime!,
          endTime: selectedEndTime!,
          place: confirmedPlace,
          placeId: confirmed?['placeId']?.toString(),
          latitude: (confirmed?['latitude'] as num?)?.toDouble(),
          longitude: (confirmed?['longitude'] as num?)?.toDouble(),
          address: confirmed?['address']?.toString(),
        ),
      );

      // 날짜와 시간 순서대로 자동 정렬
      fixedSchedules.sort((a, b) {
        final dateCompare = (a.date ?? DateTime(9999)).compareTo(
          b.date ?? DateTime(9999),
        );

        if (dateCompare != 0) {
          return dateCompare;
        }

        return _minutes(a.time).compareTo(_minutes(b.time));
      });

      // 일정 추가 완료 후 날짜 / 시간 / 장소 초기화
      selectedDate = null;
      selectedTime = null;
      selectedEndTime = null;
      placeController.clear();
      _confirmed = null;
      _inputNotFound = false;
    });
    saveDraft();
    _message(
      '고정 일정을 등록했어요: $confirmedPlace\n$dateText $timeText',
      kind: TripMessageKind.success,
    );
  }

  // =========================================================
  // 이미 추가된 고정 일정 삭제
  // =========================================================

  void _removeFixedSchedule(_FixedScheduleItem item) {
    setState(() {
      fixedSchedules.remove(item);
    });
  }

  // =========================================================
  // 이전 / 다음 페이지 이동
  // =========================================================

  void _goPrevious() {
    context.go(AppRoutes.tripAccommodation);
  }

  void _goNext() {
    if (fixedSchedules.any((e) => e.date == null)) {
      _message(
        '여행 기간이 바뀌었습니다. 날짜가 없는 고정 일정을 삭제하고 다시 추가하세요.',
        kind: TripMessageKind.error,
      );
      return;
    }
    if (placeController.text.isNotEmpty ||
        selectedDate != null ||
        selectedTime != null ||
        selectedEndTime != null) {
      _message(
        '작성 중인 일정이 있어요. "고정 일정 추가"를 누르거나 오른쪽 위 X로 지워 주세요.',
        kind: TripMessageKind.error,
      );
      return;
    }
    saveDraft();
    context.go(AppRoutes.tripCompanion);
  }

  // =========================================================
  // 화면 구성
  // =========================================================

  @override
  Widget build(BuildContext context) {
    // 날짜, 시간, 장소 중 하나라도 입력되어 있으면
    // 고정 일정 추가 카드 우측 상단에 X 버튼 표시
    final hasCurrentInput =
        selectedDate != null ||
        selectedTime != null ||
        selectedEndTime != null ||
        placeController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            const TripStepHeader(currentStep: 5),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TripStepIndicator(currentStep: 5),

                    const SizedBox(height: 34),

                    Text(
                      '꼭 넣어야 할\n일정이 있나요?',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900, height: 1.25),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      '예약한 식당, 공연, 투어처럼 반드시 고정해야 하는 일정을 입력해주세요.\nGoogle 지도에서 검색되지 않는 장소는 일정에서 제외되거나 일정 생성이 실패할 수 있습니다.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),

                    const SizedBox(height: 28),

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // =============================================
                          // 카드 제목 + 현재 입력값 전체 지우기
                          // =============================================

                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '고정 일정 추가',
                                  style: Theme.of(context).textTheme.bodyLarge
                                      ?.copyWith(fontWeight: FontWeight.w900),
                                ),
                              ),

                              if (hasCurrentInput)
                                IconButton(
                                  tooltip: '입력 내용 지우기',
                                  onPressed: _clearCurrentInput,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    color: AppColors.textSecondary,
                                    size: 21,
                                  ),
                                ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // =============================================
                          // 날짜 / 시간 입력
                          // =============================================
                          _InputButton(
                            label: '날짜',
                            value: _formatDate(selectedDate),
                            icon: Icons.calendar_month_rounded,
                            selected: selectedDate != null,
                            onTap: _pickDate,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _InputButton(
                                  label: '시작 시간',
                                  value: _formatTime(selectedTime),
                                  icon: Icons.schedule_rounded,
                                  selected: selectedTime != null,
                                  onTap: _pickTime,
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Expanded(
                                child: _InputButton(
                                  label: '종료 시간',
                                  value: _formatTime(selectedEndTime),
                                  icon: Icons.schedule_rounded,
                                  selected: selectedEndTime != null,
                                  onTap: () => _pickTime(isEnd: true),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // =============================================
                          // 장소명 또는 주소 직접 입력
                          // =============================================

                          RevealOnFocus(
                            child: _PlaceTextField(
                              controller: placeController,

                              // 장소를 직접 입력하는 동안에도
                              // 우측 상단 X 버튼 표시 상태를 갱신
                              onChanged: (_) {
                                setState(() => _inputNotFound = false);
                              },
                            ),
                          ),

                          const SizedBox(height: 10),

                          // 정확한 이름을 몰라도 지도에서 검색하거나 눌러서 고를 수 있다
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton.icon(
                              key: const ValueKey('fixed-schedule-map'),
                              onPressed: _pickOnMap,
                              icon: const Icon(Icons.map_rounded),
                              label: const Text(
                                '지도에서 찾기',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),

                          PlaceCheckStatus(
                            registered: _inputConfirmed,
                            notFound: _inputNotFound,
                            typed: placeController.text.trim().isNotEmpty,
                            label: [
                              _confirmed?['name']?.toString() ?? '',
                              _confirmed?['address']?.toString() ?? '',
                            ].where((s) => s.trim().isNotEmpty).join(' · '),
                            pendingText:
                                '"고정 일정 추가"를 누르면 구글 지도에서 장소를 확인하고 목록에 넣어요.',
                          ),

                          const SizedBox(height: 14),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: _checkingPlace
                                  ? null
                                  : _addFixedSchedule,
                              icon: _checkingPlace
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.add_rounded),
                              label: Text(
                                _checkingPlace ? '장소 확인 중…' : '고정 일정 추가',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // =================================================
                    // 추가된 고정 일정 목록
                    // =================================================
                    Row(
                      children: [
                        Text(
                          '추가된 고정 일정',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),

                        const Spacer(),

                        Text(
                          '${fixedSchedules.length}개',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    if (fixedSchedules.isEmpty)
                      const _EmptyFixedSchedule()
                    else
                      ...fixedSchedules.map(
                        (item) => _FixedScheduleCard(
                          item: item,
                          dateText: _formatDate(item.date),
                          timeText:
                              '${_formatTime24(item.time)} ~ ${_formatTime24(item.endTime)}',
                          onDelete: () {
                            _removeFixedSchedule(item);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),

            TripBottomNavigation(onPrevious: _goPrevious, onNext: _goNext),
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// 장소명 / 주소 직접 입력 필드
// ===========================================================

class _PlaceTextField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _PlaceTextField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.done,
        maxLength: 100,
        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 140),
        decoration: const InputDecoration(
          counterText: '',
          hintText: '장소명 또는 주소 입력',
          hintStyle: TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
          prefixIcon: Icon(Icons.place_rounded, color: AppColors.primary),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        ),
      ),
    );
  }
}

// ===========================================================
// 날짜 / 시간 선택 버튼
// ===========================================================

class _InputButton extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _InputButton({
    required this.label,
    required this.value,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: selected
        ? AppColors.primary.withValues(alpha: 0.05)
        : AppColors.background,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.4)
                : AppColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ===========================================================
// 추가된 고정 일정 카드
//
// 우측 X 버튼은 현재 입력값 초기화 버튼과 별개이며,
// 이미 등록한 해당 일정만 삭제합니다.
// ===========================================================

class _FixedScheduleCard extends StatelessWidget {
  final _FixedScheduleItem item;
  final String dateText;
  final String timeText;
  final VoidCallback onDelete;

  const _FixedScheduleCard({
    required this.item,
    required this.dateText,
    required this.timeText,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.push_pin_rounded,
              color: AppColors.primary,
              size: 28,
            ),
          ),

          const SizedBox(width: 15),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.place,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w900),
                ),

                const SizedBox(height: 6),

                Text(
                  '$dateText · $timeText',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),

          IconButton(
            tooltip: '일정 삭제',
            onPressed: onDelete,
            icon: const Icon(Icons.close_rounded),
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// 등록된 고정 일정이 없을 때 표시
// ===========================================================

class _EmptyFixedSchedule extends StatelessWidget {
  const _EmptyFixedSchedule();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: AppColors.primary,
              size: 34,
            ),
          ),

          const SizedBox(height: 16),

          Text(
            '고정 일정이 없습니다.',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w900),
          ),

          const SizedBox(height: 8),

          Text(
            '필수 일정이 없다면 바로 다음 단계로 넘어가도 됩니다.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// 고정 일정 데이터 모델
// ===========================================================

class _FixedScheduleItem {
  final DateTime? date;
  final TimeOfDay time;
  final TimeOfDay endTime;
  final String place;

  /// 구글 지도에서 확인한 실제 장소. 서버가 이동 시간과 장소 정보를 붙이는 데 쓴다 (모르면 null)
  final String? placeId;
  final double? latitude;
  final double? longitude;
  final String? address;

  _FixedScheduleItem({
    required this.date,
    required this.time,
    required this.endTime,
    required this.place,
    this.placeId,
    this.latitude,
    this.longitude,
    this.address,
  });
}
