import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// 숙박 기간을 달력 한 번에 고르는 창.
/// 날짜를 처음 누르면 그날 체크인 · 다음 날 체크아웃(1박)으로 정해지고,
/// 다른 날짜를 누르면 그 날짜까지 기간이 늘어나거나 줄어든다 (여행 기간 화면과 같은 방식).
/// 다른 숙소가 이미 잡은 밤은 회색 줄로 보여 준다.
/// 날짜 미정 여행(undated)이면 날짜 대신 "N일차"로 보여 준다.
Future<(DateTime, DateTime)?> showStayRangePicker(
  BuildContext context, {
  required DateTime first,
  required DateTime last,
  DateTime? checkIn,
  DateTime? checkOut,
  bool undated = false,
  List<(DateTime, DateTime)> taken = const [],
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<(DateTime, DateTime)>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _StayRangeSheet(
      first: _day(first),
      last: _day(last),
      checkIn: checkIn == null ? null : _day(checkIn),
      checkOut: checkOut == null ? null : _day(checkOut),
      undated: undated,
      taken: taken,
    ),
  );
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// 숙소 달력에서 날짜를 눌렀을 때 새 (체크인, 체크아웃).
/// 여행이 하루뿐이면 체크인 = 체크아웃, 아니면 체크아웃은 항상 체크인 다음 날 이후.
(DateTime, DateTime) nextStayRange(
  DateTime? checkIn,
  DateTime? checkOut,
  DateTime tapped, {
  required DateTime first,
  required DateTime last,
}) {
  final d = _day(tapped);
  final f = _day(first), l = _day(last);
  DateTime plus(DateTime x, int n) => DateTime(x.year, x.month, x.day + n);
  if (!f.isBefore(l)) return (f, f); // 당일치기 여행
  // 처음 누르면 1박 (마지막 날을 누르면 그 전날 체크인)
  (DateTime, DateTime) oneNight(DateTime x) =>
      x.isBefore(l) ? (x, plus(x, 1)) : (plus(x, -1), x);
  if (checkIn == null || checkOut == null) return oneNight(d);
  final s = _day(checkIn), e = _day(checkOut);
  if (d.isBefore(s)) return (d, e); // 체크인을 앞으로
  if (d.isAfter(e)) return (s, d); // 체크아웃을 뒤로
  if (d == s) return oneNight(s); // 체크인 날을 다시 누르면 1박으로
  return (s, d); // 기간 안: 체크아웃을 그 날짜로
}

class _StayRangeSheet extends StatefulWidget {
  const _StayRangeSheet({
    required this.first,
    required this.last,
    required this.checkIn,
    required this.checkOut,
    required this.undated,
    required this.taken,
  });

  final DateTime first, last;
  final DateTime? checkIn, checkOut;
  final bool undated;
  final List<(DateTime, DateTime)> taken;

  @override
  State<_StayRangeSheet> createState() => _StayRangeSheetState();
}

class _StayRangeSheetState extends State<_StayRangeSheet> {
  late DateTime? _in = widget.checkIn;
  late DateTime? _out = widget.checkOut;
  late DateTime _month = DateTime(
    (_in ?? widget.first).year,
    (_in ?? widget.first).month,
  );

  bool _inTrip(DateTime d) =>
      !d.isBefore(widget.first) && !d.isAfter(widget.last);

  /// 다른 숙소가 이미 그 밤(d → d+1)을 잡았는지
  bool _takenNight(DateTime d) => widget.taken.any(
    (t) => !d.isBefore(_day(t.$1)) && d.isBefore(_day(t.$2)),
  );

  int get _nights => _in == null || _out == null
      ? 0
      : _out!.difference(_in!).inDays;

  String _label(DateTime d) => widget.undated
      ? '${d.difference(widget.first).inDays + 1}일차'
      : '${d.month}월 ${d.day}일';

  void _tap(DateTime d) => setState(() {
    final next = nextStayRange(
      _in,
      _out,
      d,
      first: widget.first,
      last: widget.last,
    );
    _in = next.$1;
    _out = next.$2;
  });

  @override
  Widget build(BuildContext context) {
    final ready = _in != null && _out != null;
    return Padding(
      // 안드로이드 하단 내비게이션 바(뒤로·홈) 높이만큼 띄워 '확인' 버튼이 가려지지 않게
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '숙박 기간 선택',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              if (_in != null)
                TextButton(
                  key: const ValueKey('stay-range-cancel'),
                  onPressed: () => setState(() {
                    _in = null;
                    _out = null;
                  }),
                  child: const Text(
                    '취소',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '체크인 날짜를 누르면 1박으로 정해지고, 다른 날짜를 누르면 그 날짜까지 늘어나요.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          if (widget.undated) _dayGrid() else _calendar(),
          if (widget.taken.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Row(
              children: [
                _TakenMark(),
                SizedBox(width: 6),
                Text(
                  '다른 숙소에 이미 묵는 밤',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: ready ? AppColors.primarySoft : AppColors.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              ready
                  ? (_nights == 0
                        ? '${_label(_in!)} (당일)'
                        : '체크인 ${_label(_in!)} → 체크아웃 ${_label(_out!)} · $_nights박')
                  : '날짜를 눌러 체크인 날을 골라 주세요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ready ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const ValueKey('stay-range-done'),
              onPressed: ready
                  ? () => Navigator.of(context).pop((_in!, _out!))
                  : null,
              child: const Text(
                '확인',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 날짜 미정 여행: 1일차, 2일차 … 버튼
  Widget _dayGrid() {
    final days = widget.last.difference(widget.first).inDays + 1;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < days; i++)
          _DayButton(
            label: '${i + 1}일차',
            wide: true,
            state: _stateOf(
              DateTime(widget.first.year, widget.first.month, widget.first.day + i),
            ),
            taken: _takenNight(
              DateTime(widget.first.year, widget.first.month, widget.first.day + i),
            ),
            onTap: () => _tap(
              DateTime(widget.first.year, widget.first.month, widget.first.day + i),
            ),
          ),
      ],
    );
  }

  _DayState _stateOf(DateTime d) {
    if (_in == null || _out == null) return _DayState.none;
    if (d == _in || d == _out) return _DayState.edge;
    if (d.isAfter(_in!) && d.isBefore(_out!)) return _DayState.inside;
    return _DayState.none;
  }

  Widget _calendar() {
    final firstMonth = DateTime(widget.first.year, widget.first.month);
    final lastMonth = DateTime(widget.last.year, widget.last.month);
    final canPrev = _month.isAfter(firstMonth);
    final canNext = _month.isBefore(lastMonth);
    final leading = DateTime(_month.year, _month.month).weekday % 7;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= count; d++) DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: canPrev
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '${_month.year}년 ${_month.month}월',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
            IconButton(
              onPressed: canNext
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final (i, w) in const ['일', '월', '화', '수', '목', '금', '토'].indexed)
              Expanded(
                child: Text(
                  w,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: i == 0
                        ? AppColors.error
                        : i == 6
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < cells.length ~/ 7; row++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: (() {
                    final d = cells[row * 7 + col];
                    if (d == null) return const SizedBox(height: 46);
                    final enabled = _inTrip(d);
                    return _DayButton(
                      key: ValueKey('stay-day-${d.month}-${d.day}'),
                      label: '${d.day}',
                      state: _stateOf(d),
                      enabled: enabled,
                      taken: enabled && _takenNight(d),
                      onTap: () => _tap(d),
                    );
                  })(),
                ),
            ],
          ),
      ],
    );
  }
}

enum _DayState { none, inside, edge }

class _DayButton extends StatelessWidget {
  const _DayButton({
    super.key,
    required this.label,
    required this.state,
    required this.onTap,
    this.enabled = true,
    this.taken = false,
    this.wide = false,
  });

  final String label;
  final _DayState state;
  final VoidCallback onTap;
  final bool enabled, taken, wide;

  @override
  Widget build(BuildContext context) {
    final edge = state == _DayState.edge;
    final inside = state == _DayState.inside;
    final bg = edge
        ? AppColors.primary
        : inside
        ? AppColors.primary.withValues(alpha: .14)
        : wide
        ? AppColors.background
        : Colors.transparent;
    return SizedBox(
      height: 46,
      width: wide ? 76 : null,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: edge ? FontWeight.w900 : FontWeight.w700,
                    color: !enabled
                        ? AppColors.textTertiary.withValues(alpha: .45)
                        : edge
                        ? Colors.white
                        : AppColors.textPrimary,
                  ),
                ),
                if (taken)
                  const Positioned(bottom: 5, child: _TakenMark()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TakenMark extends StatelessWidget {
  const _TakenMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 3,
    decoration: BoxDecoration(
      color: AppColors.textSecondary,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}
