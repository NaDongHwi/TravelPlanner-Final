import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../widgets/lodging_budget_fields.dart';
import '../widgets/place_check_status.dart';
import '../widgets/place_picker_page.dart';
import '../widgets/stay_range_picker.dart';
import '../../../core/widgets/reveal_on_focus.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/state/draft_autosave.dart';
import '../../../core/theme/app_colors.dart';
import '../widgets/trip_bottom_navigation.dart';
import '../widgets/trip_step_header.dart';
import '../widgets/trip_step_indicator.dart';

class TripAccommodationPage extends StatefulWidget {
  /// 추후 Riverpod으로 여행 기간과 연결하기 전까지
  /// 외부에서 날짜 범위를 넘길 수 있도록 유지합니다.
  final DateTimeRange? travelPeriod;

  const TripAccommodationPage({super.key, this.travelPeriod});

  @override
  State<TripAccommodationPage> createState() => _TripAccommodationPageState();
}

class _TripAccommodationPageState extends State<TripAccommodationPage>
    with DraftAutosave<TripAccommodationPage> {
  @override
  void saveDraft() {
    if (!canSaveDraft) return;
    final d = TripDraft.instance;
    d.suggestHotel = true;
    d.accommodations = _accommodations
        .map(
          (e) => <String, dynamic>{
            'name': e.place,
            // 구글 지도에서 확인한 주소가 있으면 그 주소를 보내 서버가 같은 곳을 찾게 한다
            'address': e.registered ? (e.address ?? e.place) : e.place,
            'checkIn': e.startDate == null
                ? null
                : TripDraft.date(e.startDate!),
            'checkOut': e.endDate == null ? null : TripDraft.date(e.endDate!),
          },
        )
        .toList();
  }

  // =========================================================
  // 등록된 숙소 목록
  //
  // 숙소는 선택 사항이며 여러 개 등록할 수 있습니다.
  // =========================================================

  final List<_AccommodationEntry> _accommodations = [];

  @override
  void initState() {
    super.initState();
    final d = TripDraft.instance;
    d.suggestHotel = true;
    for (final a in d.accommodations) {
      final name = a['name']?.toString() ?? '';
      final address = a['address']?.toString() ?? '';
      final e = _AccommodationEntry(name);
      e.startDate = DateTime.tryParse(a['checkIn']?.toString() ?? '');
      e.endDate = DateTime.tryParse(a['checkOut']?.toString() ?? '');
      // 전에 등록(확인)해 둔 숙소는 이름과 다른 주소가 저장돼 있다
      if (name.trim().isNotEmpty &&
          address.trim().isNotEmpty &&
          address != name) {
        e.markRegistered(name, address);
      }
      _accommodations.add(e);
    }
  }

  @override
  void dispose() {
    for (final e in _accommodations) {
      e.dispose();
    }
    super.dispose();
  }

  void _snack(String text, {TripMessageKind kind = TripMessageKind.info}) =>
      showTripMessage(context, text, kind: kind);

  // =========================================================
  // 숙박 기간: 달력 한 번으로 체크인 ~ 체크아웃
  //
  // 처음 누른 날 체크인(1박), 다른 날을 누르면 그 날까지 늘어난다.
  // 다른 숙소와 밤이 겹치면 바로 알려 준다.
  // =========================================================

  Future<void> _pickStay(_AccommodationEntry entry) async {
    final period = widget.travelPeriod ?? TripDraft.instance.period;
    if (period == null) {
      _snack('먼저 여행 기간을 선택하세요.');
      return;
    }
    final picked = await showStayRangePicker(
      context,
      first: period.start,
      last: period.end,
      checkIn: entry.startDate,
      checkOut: entry.endDate,
      undated: TripDraft.instance.isUndated,
      taken: [
        for (final other in _accommodations)
          if (other != entry &&
              other.startDate != null &&
              other.endDate != null)
            (other.startDate!, other.endDate!),
      ],
    );
    if (!mounted || picked == null || !_accommodations.contains(entry)) return;
    setState(() {
      entry.startDate = picked.$1;
      entry.endDate = picked.$2;
    });
    saveDraft();
    final overlap = _overlapMessage();
    if (overlap != null) _snack(overlap, kind: TripMessageKind.error);
  }

  /// 숙소끼리 묵는 밤이 겹치면 안내 문장, 안 겹치면 null.
  /// 체크아웃 날과 다음 숙소 체크인 날이 같은 것은 괜찮다.
  String? _overlapMessage() {
    final dated = [
      for (final (i, e) in _accommodations.indexed)
        if (e.startDate != null && e.endDate != null) (i + 1, e),
    ];
    for (var a = 0; a < dated.length; a++) {
      for (var b = a + 1; b < dated.length; b++) {
        final x = dated[a].$2, y = dated[b].$2;
        // 당일치기 여행은 체크인 = 체크아웃이라 하루짜리 칸으로 본다
        DateTime endOf(_AccommodationEntry e) =>
            e.endDate == e.startDate
            ? e.startDate!.add(const Duration(days: 1))
            : e.endDate!;
        if (x.startDate!.isBefore(endOf(y)) && y.startDate!.isBefore(endOf(x))) {
          return '숙소 ${dated[a].$1}과(와) 숙소 ${dated[b].$1}의 숙박 날짜가 겹쳐요. '
              '한 밤에는 숙소 한 곳만 넣을 수 있어요. (체크아웃 날에 다음 숙소 체크인은 괜찮아요)';
        }
      }
    }
    return null;
  }

  // =========================================================
  // 숙소 추가
  //
  // 새 숙소 카드를 목록 마지막에 추가하고, 그 카드가 보이게 내려 준다.
  // 앞 숙소 입력칸에 남아 있던 커서(자판)는 닫는다.
  // =========================================================

  void _addAccommodation() {
    FocusScope.of(context).unfocus();
    final entry = _AccommodationEntry('');
    setState(() {
      _accommodations.add(entry);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = entry.cardKey.currentContext;
      if (card != null && card.mounted) {
        Scrollable.ensureVisible(
          card,
          alignment: .1,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  // =========================================================
  // 숙소 삭제
  //
  // 삭제 후 화면 번호는 현재 List 순서에 따라
  // 자동으로 다시 1, 2, 3... 형태로 표시됩니다.
  // =========================================================

  void _removeAccommodation(_AccommodationEntry entry) {
    FocusScope.of(context).unfocus();
    setState(() {
      _accommodations.remove(entry);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => entry.dispose());
    saveDraft();
  }

  // =========================================================
  // 숙소명 / 주소 입력
  // =========================================================

  void _updatePlace(_AccommodationEntry entry, String value) {
    final wasChecked = entry.registered || entry.notFound;
    entry.place = value;
    // 글자를 바꾸면 이전 확인 결과는 버린다
    entry.clearCheck();
    if (wasChecked) setState(() {});
    saveDraft();
  }

  /// 찾은 장소를 이 숙소로 등록 (입력칸 글자도 정식 이름으로 바꾼다)
  void _applyFound(_AccommodationEntry entry, Map<String, dynamic> found) {
    final name = found['name']?.toString().trim() ?? '';
    final address = found['address']?.toString().trim() ?? '';
    final shown = name.isEmpty ? entry.place.trim() : name;
    setState(() {
      entry.place = shown;
      entry.controller.text = shown;
      entry.markRegistered(shown, address.isEmpty ? null : address);
    });
    saveDraft();
  }

  int _numberOf(_AccommodationEntry entry) => _accommodations.indexOf(entry) + 1;

  /// "등록" 버튼: 적은 숙소가 구글 지도(일본)에 있는지 확인하고 결과를 바로 알려 준다
  Future<void> _register(_AccommodationEntry entry) async {
    final query = entry.place.trim();
    FocusScope.of(context).unfocus();
    if (query.isEmpty) {
      _snack('숙소 이름이나 주소를 입력해 주세요. 정확한 이름을 모르면 "지도에서 찾기"를 눌러 보세요.');
      return;
    }
    if (entry.checking) return;
    setState(() => entry.checking = true);
    Map<String, dynamic>? found;
    try {
      found = await PlannerApi.instance.lookupPlace(query);
    } catch (_) {
      found = null;
    }
    if (!mounted || !_accommodations.contains(entry)) return;
    setState(() => entry.checking = false);
    if (found == null) {
      _snack('지금은 장소를 확인하지 못했어요. 잠시 후 다시 눌러 주세요.');
      return;
    }
    if (found['found'] == true) {
      _applyFound(entry, found);
      _snack(
        '숙소 ${_numberOf(entry)}을(를) 등록했어요: ${entry.place}',
        kind: TripMessageKind.success,
      );
    } else {
      setState(() => entry.notFound = true);
      _snack(
        "'$query'을(를) 구글 지도에서 찾지 못했어요. \"지도에서 찾기\"로 골라 보세요.",
        kind: TripMessageKind.error,
      );
    }
  }

  /// "지도에서 찾기": 지도에서 검색하거나 눌러서 숙소를 고른다
  Future<void> _pickOnMap(_AccommodationEntry entry) async {
    final picked = await pickPlaceOnMap(
      context,
      initialQuery: entry.place,
      title: '숙소 찾기',
    );
    if (!mounted || picked == null || !_accommodations.contains(entry)) return;
    _applyFound(entry, picked);
    PlannerApi.instance.rememberPlace(entry.place, picked);
    _snack(
        '숙소 ${_numberOf(entry)}을(를) 등록했어요: ${entry.place}',
        kind: TripMessageKind.success,
      );
  }

  bool _checkingPlaces = false;

  /// 아직 등록 버튼을 누르지 않은 숙소도 다음으로 넘어갈 때 한 번에 확인한다. 모두 있으면 true
  Future<bool> _checkPlaces() async {
    setState(() => _checkingPlaces = true);
    var allFound = true;
    var newlyFound = 0;
    String? missing;
    for (final entry in _accommodations) {
      final query = entry.place.trim();
      if (query.isEmpty || entry.registered) continue;
      Map<String, dynamic>? found;
      try {
        found = await PlannerApi.instance.lookupPlace(query);
      } catch (_) {
        found = null; // 서버에 못 물어보면 막지 않는다 (생성할 때 서버가 다시 확인)
      }
      if (!mounted) return false;
      if (found == null) continue;
      if (found['found'] == true) {
        _applyFound(entry, found);
        newlyFound++;
      } else {
        entry.notFound = true;
        allFound = false;
        missing ??= query;
      }
    }
    if (!mounted) return false;
    setState(() => _checkingPlaces = false);
    if (!allFound) {
      _snack(
        "'$missing'을(를) 구글 지도에서 찾지 못했어요. \"지도에서 찾기\"로 골라 보세요.",
        kind: TripMessageKind.error,
      );
    } else if (newlyFound > 0) {
      _snack(
        '숙소 $newlyFound곳을 구글 지도에서 확인해 등록했어요.',
        kind: TripMessageKind.success,
      );
    }
    return allFound;
  }

  // =========================================================
  // 페이지 이동
  //
  // 변경된 흐름:
  //
  // 3단계 입출국 정보
  //      ↓
  // 4단계 숙소
  //      ↓
  // 5단계 고정 일정
  // =========================================================

  void _goPrevious() {
    context.go(AppRoutes.tripEntryExit);
  }

  Future<void> _goNext() async {
    if (_checkingPlaces) return;
    FocusScope.of(context).unfocus();
    if (_accommodations.any(
      (e) => e.place.trim().isEmpty || e.startDate == null || e.endDate == null,
    )) {
      _snack(
        '숙소 이름과 숙박 기간을 입력하세요. 쓰지 않을 숙소 칸은 삭제해 주세요.',
        kind: TripMessageKind.error,
      );
      return;
    }
    final overlap = _overlapMessage();
    if (overlap != null) {
      _snack(overlap, kind: TripMessageKind.error);
      return;
    }
    if (!await _checkPlaces() || !mounted) return;
    saveDraft();
    context.go(AppRoutes.tripFixedSchedule);
  }

  // =========================================================
  // 화면 구성
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // =================================================
            // 4단계 상단 헤더
            // =================================================

            const TripStepHeader(currentStep: 4),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TripStepIndicator(currentStep: 4),

                    const SizedBox(height: 34),

                    Text(
                      '어디에서\n머무르시나요?',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900, height: 1.25),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      '시작 시간은 숙소 출발, 종료 시간은 숙소 도착 시각입니다. 숙소를 지정하지 않은 날은 자동으로 추천합니다.',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),

                    const SizedBox(height: 16),
                    // 등록된 숙소가 없는 경우
                    // =================================================

                    if (_accommodations.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 20),
                        child: Text(
                          '아직 등록한 숙소가 없습니다.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),

                    // =================================================
                    // 등록된 숙소 카드
                    // =================================================
                    const LodgingBudgetFields(),
                    const SizedBox(height: 16),
                    for (var index = 0; index < _accommodations.length; index++)
                      _AccommodationCard(
                        key: _accommodations[index].cardKey,
                        number: index + 1,
                        entry: _accommodations[index],
                        onStayTap: () => _pickStay(_accommodations[index]),
                        onPlaceChanged: (value) {
                          _updatePlace(_accommodations[index], value);
                        },
                        onRegister: () => _register(_accommodations[index]),
                        onMap: () => _pickOnMap(_accommodations[index]),
                        onDelete: () {
                          _removeAccommodation(_accommodations[index]);
                        },
                      ),

                    // =================================================
                    // 숙소 추가 버튼
                    // =================================================
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _addAccommodation,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text(
                          '숙소 추가',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.all(18),
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // =================================================
            // 이전 → 입출국 정보
            // 다음 → 고정 일정
            // =================================================
            TripBottomNavigation(onPrevious: _goPrevious, onNext: _goNext),
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// 숙소 데이터
// ===========================================================

class _AccommodationEntry {
  _AccommodationEntry(this.place)
    : controller = TextEditingController(text: place);

  DateTime? startDate;
  DateTime? endDate;

  String place;
  final TextEditingController controller;
  final focus = FocusNode();
  late final cardKey = GlobalObjectKey(this);

  /// 구글 지도에서 확인(등록)한 이름과 그 결과 (정식 이름 · 주소). 글자를 바꾸면 지운다
  String? checkedFor;
  String? checkedLabel;
  String? address;
  bool notFound = false;
  bool checking = false;

  bool get registered => checkedFor != null && checkedFor == place.trim();

  void markRegistered(String name, String? foundAddress) {
    checkedFor = name.trim();
    address = foundAddress;
    notFound = false;
    checkedLabel = [
      name,
      foundAddress ?? '',
    ].where((s) => s.trim().isNotEmpty).join(' · ');
  }

  void clearCheck() {
    checkedFor = null;
    checkedLabel = null;
    address = null;
    notFound = false;
  }

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

// ===========================================================
// 숙소 카드
//
// - 숙박 기간 (달력 한 번에 체크인 ~ 체크아웃)
// - 숙소명 또는 주소 + [등록] [지도에서 찾기]
// - 등록 결과 (확인됨 / 찾지 못함 / 아직 등록 전)
// ===========================================================

class _AccommodationCard extends StatelessWidget {
  final int number;
  final _AccommodationEntry entry;

  final VoidCallback onStayTap;
  final ValueChanged<String> onPlaceChanged;
  final VoidCallback onRegister;
  final VoidCallback onMap;
  final VoidCallback onDelete;

  const _AccommodationCard({
    super.key,
    required this.number,
    required this.entry,
    required this.onStayTap,
    required this.onPlaceChanged,
    required this.onRegister,
    required this.onMap,
    required this.onDelete,
  });

  String _dateText(DateTime date) {
    if (TripDraft.instance.isUndated)
      return '${date.difference(TripDraft.instance.inputBase).inDays + 1}일차';
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return '${DateFormat('M월 d일').format(date)}(${weekdays[date.weekday - 1]})';
  }

  String get _stayText {
    final s = entry.startDate, e = entry.endDate;
    if (s == null || e == null) return '날짜를 눌러 체크인 ~ 체크아웃을 고르세요';
    final nights = e.difference(s).inDays;
    if (nights <= 0) return '${_dateText(s)} (당일)';
    return '${_dateText(s)} → ${_dateText(e)} · $nights박';
  }

  @override
  Widget build(BuildContext context) {
    final hasStay = entry.startDate != null && entry.endDate != null;
    final typed = entry.place.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: entry.registered ? AppColors.success : AppColors.border,
          width: entry.registered ? 1.5 : 1,
        ),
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
          // =================================================
          // 숙소 번호 + 삭제
          // =================================================
          Row(
            children: [
              Expanded(
                child: Text(
                  '숙소 $number',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('삭제'),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // 숙박 기간 (한 번에)
          // =================================================
          const Text('숙박 기간', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Material(
            color: hasStay
                ? AppColors.primary.withValues(alpha: .05)
                : AppColors.background,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: ValueKey('accommodation_stay_$number'),
              onTap: onStayTap,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: hasStay ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      color: hasStay
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _stayText,
                        style: TextStyle(
                          fontSize: 15,
                          color: hasStay
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontWeight: hasStay
                              ? FontWeight.w900
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // =================================================
          // 숙소명 / 주소 + 등록 · 지도에서 찾기
          // =================================================
          const Text('숙소 장소', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          RevealOnFocus(
            child: TextField(
              key: ValueKey('accommodation_place_$number'),
              controller: entry.controller,
              focusNode: entry.focus,
              onChanged: onPlaceChanged,
              onSubmitted: (_) => onRegister(),
              textInputAction: TextInputAction.done,
              maxLength: 100,
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 140),
              decoration: InputDecoration(
                counterText: '',
                hintText: '숙소명 또는 주소 입력',
                hintStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                prefixIcon: const Icon(
                  Icons.hotel_rounded,
                  color: AppColors.primary,
                ),
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    key: ValueKey('accommodation_register_$number'),
                    onPressed: entry.checking ? null : onRegister,
                    icon: entry.checking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            entry.registered
                                ? Icons.check_circle_rounded
                                : Icons.how_to_reg_rounded,
                          ),
                    label: Text(
                      entry.checking
                          ? '확인 중…'
                          : entry.registered
                          ? '등록됨'
                          : '등록',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: entry.registered
                          ? AppColors.success
                          : AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: ValueKey('accommodation_map_$number'),
                    onPressed: onMap,
                    icon: const Icon(Icons.map_rounded),
                    label: const Text(
                      '지도에서 찾기',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // 등록 결과: 찾으면 정식 이름·주소, 못 찾으면 빨간 안내, 아직이면 회색 안내
          const SizedBox(height: 10),
          PlaceCheckStatus(
            registered: entry.registered,
            notFound: entry.notFound,
            typed: typed,
            label: entry.checkedLabel,
          ),
        ],
      ),
    );
  }
}
