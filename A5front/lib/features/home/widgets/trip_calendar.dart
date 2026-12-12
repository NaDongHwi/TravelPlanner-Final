import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'trip_recency.dart';
import 'trip_summary.dart';

/// 내 여행 캘린더. 날짜마다 "대표 여행" 하나를 그 여행 색 막대로 칠한다.
/// 같은 날 여행이 여러 개면 막대 아래에 +N 을 보여 주고, 그 날짜를 누르면 대표 여행을 고를 수 있다.
/// 대표 여행을 따로 고르지 않았으면 지금 여행 중인 여행 → 먼저 시작하는 여행 순으로 정한다.
class TripCalendar extends StatefulWidget {
  const TripCalendar({
    super.key,
    required this.trips,
    required this.onSelect,
    this.selectedId,
    this.today,
  });

  final List<TripSummary> trips;
  final int? selectedId;
  final ValueChanged<TripSummary> onSelect;
  final DateTime? today;

  @override
  State<TripCalendar> createState() => _TripCalendarState();
}

class _TripCalendarState extends State<TripCalendar> {
  late DateTime _month;

  int? _shownFor;

  /// 접힌 상태(기본)에서는 한 주만 보여 준다. 펼치면 한 달 전체.
  bool _expanded = false;
  late DateTime _week = _weekStart(_today);

  static DateTime _weekStart(DateTime day) =>
      DateUtils.dateOnly(day).subtract(Duration(days: day.weekday % 7));

  DateTime get _today => DateUtils.dateOnly(widget.today ?? DateTime.now());

  List<int> get _priority => TripRecency.order.value;

  @override
  void initState() {
    super.initState();
    _month = _monthFor(widget.selectedId);
    _shownFor = widget.selectedId;
    TripRecency.order.addListener(_recencyChanged);
    TripRecency.load();
  }

  @override
  void dispose() {
    TripRecency.order.removeListener(_recencyChanged);
    super.dispose();
  }

  void _recencyChanged() {
    if (mounted) setState(() {});
  }

  /// 이 여행을 대표로: 최근 순서 맨 앞으로 (목록 맨 위에도 같이 올라간다)
  void _makeMain(TripSummary trip) => TripRecency.touch(trip.id);

  /// 그날의 대표 여행: 직접 고른 순서 → 지금 여행 중 → 먼저 시작한 여행
  TripSummary _mainOf(List<TripSummary> covering) {
    final ranked = [...covering]
      ..sort((a, b) {
        int pick(TripSummary t) {
          final i = _priority.indexOf(t.id);
          return i < 0 ? 1 << 20 : i;
        }

        final p = pick(a).compareTo(pick(b));
        if (p != 0) return p;
        final ongoing = (b.covers(_today) ? 1 : 0) - (a.covers(_today) ? 1 : 0);
        if (ongoing != 0) return ongoing;
        return a.start!.compareTo(b.start!);
      });
    return ranked.first;
  }

  /// 같은 날 여행이 여러 개일 때: 대표 여행 고르기 / 열어 보기
  Future<void> _chooseMain(DateTime date, List<TripSummary> covering) async {
    final main = _mainOf(covering);
    await showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${date.month}월 ${date.day}일 여행 ${covering.length}개',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                '달력에 보여 줄 대표 여행을 골라 주세요.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              for (final trip in covering)
                ListTile(
                  key: ValueKey('calendar-main-${trip.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    trip.id == main.id
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: trip.color,
                  ),
                  title: Text(
                    trip.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    trip.covers(_today) ? '여행 중 · ${trip.dateLabel}' : trip.dateLabel,
                  ),
                  trailing: TextButton(
                    onPressed: () {
                      Navigator.pop(c);
                      widget.onSelect(trip);
                    },
                    child: const Text('보기'),
                  ),
                  onTap: () {
                    _makeMain(trip);
                    Navigator.pop(c);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant TripCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 목록에서 다른 여행을 누르면 그 여행이 있는 주(펼쳤으면 달)로 넘어간다
    if (widget.selectedId != _shownFor) {
      _shownFor = widget.selectedId;
      final trip = _trip(widget.selectedId);
      if (trip != null && trip.dated && !_showing(trip)) {
        final start = trip.start!;
        _month = DateTime(start.year, start.month);
        _week = _weekStart(start);
      }
    }
  }

  /// 지금 보이는 칸(한 주 또는 한 달)에 이 여행이 걸쳐 있는지
  bool _showing(TripSummary trip) {
    if (_expanded) return _visible(trip);
    final last = _week.add(const Duration(days: 6));
    return _coversRange(trip, _week, last);
  }

  TripSummary? _trip(int? id) =>
      widget.trips.where((t) => t.id == id).firstOrNull;

  DateTime _monthFor(int? id) {
    final trip = _trip(id);
    final day = trip != null && trip.dated ? trip.start! : _today;
    return DateTime(day.year, day.month);
  }

  bool _visible(TripSummary trip) {
    final first = DateTime(_month.year, _month.month);
    final last = DateTime(_month.year, _month.month + 1, 0);
    return !trip.end!.isBefore(first) && !trip.start!.isAfter(last);
  }

  void _move(int step) => setState(() {
    if (_expanded) {
      _month = DateTime(_month.year, _month.month + step);
    } else {
      _week = _week.add(Duration(days: 7 * step));
      _month = DateTime(_week.year, _week.month);
    }
  });

  void _toggle() => setState(() {
    _expanded = !_expanded;
    if (_expanded) {
      _month = DateTime(_week.year, _week.month);
    } else {
      final today = _today;
      _week = today.year == _month.year && today.month == _month.month
          ? _weekStart(today)
          : _weekStart(_month);
    }
  });

  bool _coversRange(TripSummary trip, DateTime first, DateTime last) =>
      trip.dated && !trip.end!.isBefore(first) && !trip.start!.isAfter(last);

  @override
  Widget build(BuildContext context) {
    // 보여 줄 날짜들: 펼치면 그 달 전체(앞뒤 빈칸 포함), 접으면 한 주
    final List<DateTime?> dates;
    if (_expanded) {
      final first = DateTime(_month.year, _month.month);
      final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
      final leading = first.weekday % 7; // 일요일 시작
      final count = ((leading + daysInMonth + 6) ~/ 7) * 7;
      dates = [
        for (var i = 0; i < count; i++)
          i < leading || i - leading >= daysInMonth
              ? null
              : DateTime(_month.year, _month.month, i - leading + 1),
      ];
    } else {
      dates = [for (var i = 0; i < 7; i++) _week.add(Duration(days: i))];
    }
    final shown = dates.whereType<DateTime>();
    final rangeTrips = widget.trips
        .where((t) => _coversRange(t, shown.first, shown.last))
        .toList();
    final weekOfMonth = ((_week.add(const Duration(days: 3)).day - 1) ~/ 7) + 1;
    final title = _expanded
        ? '${_month.year}년 ${_month.month}월'
        : '${_week.add(const Duration(days: 3)).month}월 $weekOfMonth주';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _month = DateTime(_today.year, _today.month);
                _week = _weekStart(_today);
              }),
              child: const Text('오늘'),
            ),
            IconButton(
              key: const ValueKey('calendar-previous'),
              tooltip: _expanded ? '이전 달' : '이전 주',
              onPressed: () => _move(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              key: const ValueKey('calendar-next'),
              tooltip: _expanded ? '다음 달' : '다음 주',
              onPressed: () => _move(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (i, name) in const ['일', '월', '화', '수', '목', '금', '토'].indexed)
              Expanded(
                child: Center(
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: i == 0
                          ? AppColors.error
                          : i == 6
                          ? AppColors.primary
                          : AppColors.textTertiary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              for (var week = 0; week < dates.length ~/ 7; week++)
                _weekRow(dates.sublist(week * 7, week * 7 + 7), rangeTrips),
            ],
          ),
        ),
        // 달력 아래: 지금 보이는 기간의 여행 이름 (누르면 그 여행 열기)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: rangeTrips.isEmpty
              ? Text(
                  _expanded ? '이 달에는 여행이 없어요.' : '이번 주에는 여행이 없어요.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final trip in _byRecency(rangeTrips))
                      _TripChip(
                        key: ValueKey('calendar-legend-${trip.id}'),
                        trip: trip,
                        onTap: () => widget.onSelect(trip),
                      ),
                  ],
                ),
        ),
        InkWell(
          key: const ValueKey('calendar-expand'),
          onTap: _toggle,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _expanded ? '접기' : '한 달 보기',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 최근에 본 여행이 앞으로
  List<TripSummary> _byRecency(List<TripSummary> trips) {
    int rank(TripSummary t) {
      final i = _priority.indexOf(t.id);
      return i < 0 ? 1 << 20 : i;
    }

    return [...trips]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.start!.compareTo(b.start!);
    });
  }

  static const _rowHeight = 62.0, _barTop = 29.0, _barHeight = 18.0;

  /// 한 주(7칸): 날짜 숫자 + 그 아래 여행 막대.
  /// 막대는 같은 대표 여행이 이어지는 칸을 한 줄로 그리고, 안에 여행 이름을 쓴다.
  Widget _weekRow(List<DateTime?> days, List<TripSummary> rangeTrips) {
    final mains = <TripSummary?>[
      for (final d in days)
        d == null
            ? null
            : (() {
                final covering = rangeTrips.where((t) => t.covers(d)).toList();
                return covering.isEmpty ? null : _mainOf(covering);
              })(),
    ];
    // 같은 여행이 이어지는 구간 [시작 칸, 끝 칸]
    final segments = <(int, int, TripSummary)>[];
    for (var i = 0; i < 7; i++) {
      final t = mains[i];
      if (t == null) continue;
      if (segments.isNotEmpty &&
          segments.last.$2 == i - 1 &&
          segments.last.$3.id == t.id) {
        segments[segments.length - 1] = (segments.last.$1, i, t);
      } else {
        segments.add((i, i, t));
      }
    }
    return LayoutBuilder(
      builder: (context, box) {
        final col = box.maxWidth / 7;
        return SizedBox(
          height: _rowHeight,
          child: Stack(
            children: [
              Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(child: _cell(days[c], c, rangeTrips)),
                ],
              ),
              for (final (a, b, trip) in segments)
                Positioned(
                  left: col * a + (_startsHere(trip, days[a]) ? 3 : 0),
                  width: col * (b - a + 1) -
                      (_startsHere(trip, days[a]) ? 3 : 0) -
                      (_endsHere(trip, days[b]) ? 3 : 0),
                  top: _barTop,
                  height: _barHeight,
                  child: IgnorePointer(child: _bar(trip, days[a], days[b])),
                ),
            ],
          ),
        );
      },
    );
  }

  bool _startsHere(TripSummary t, DateTime? d) => d != null && t.start == d;
  bool _endsHere(TripSummary t, DateTime? d) => d != null && t.end == d;

  Widget _bar(TripSummary trip, DateTime? first, DateTime? last) {
    final left = _startsHere(trip, first) ? 6.0 : 0.0;
    final right = _endsHere(trip, last) ? 6.0 : 0.0;
    final dark = trip.color.computeLuminance() > .55;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: trip.color,
        borderRadius: BorderRadius.horizontal(
          left: Radius.circular(left),
          right: Radius.circular(right),
        ),
      ),
      child: Text(
        trip.title,
        maxLines: 1,
        overflow: TextOverflow.clip,
        softWrap: false,
        style: TextStyle(
          fontSize: 11,
          height: 1.1,
          fontWeight: FontWeight.w800,
          color: dark ? AppColors.textPrimary : Colors.white,
        ),
      ),
    );
  }

  Widget _cell(DateTime? date, int column, List<TripSummary> monthTrips) {
    if (date == null) return const SizedBox(height: _rowHeight);
    final dayNumber = date.day;
    final covering = monthTrips.where((t) => t.covers(date)).toList();
    final isToday = date == _today;
    final selected = _trip(widget.selectedId);
    final inSelected = selected != null && selected.covers(date);
    return InkWell(
      key: ValueKey('calendar-day-$dayNumber'),
      onTap: covering.isEmpty
          ? null
          : covering.length == 1
          ? () => widget.onSelect(covering.first)
          : () => _chooseMain(date, covering),
      child: SizedBox(
        height: _rowHeight,
        child: Column(
          children: [
            const SizedBox(height: 2),
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isToday ? AppColors.textPrimary : null,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$dayNumber',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: inSelected || isToday
                      ? FontWeight.w800
                      : FontWeight.w500,
                  color: isToday
                      ? Colors.white
                      : column == 0
                      ? AppColors.error
                      : column == 6
                      ? AppColors.primary
                      : AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: _barHeight + 5),
            // 같은 날 다른 여행이 더 있으면 +N (누르면 대표 여행을 고른다)
            if (covering.length > 1)
              Text(
                '+${covering.length - 1}',
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 달력 아래 여행 이름표: 색 점 + 제목
class _TripChip extends StatelessWidget {
  const _TripChip({super.key, required this.trip, required this.onTap});
  final TripSummary trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: trip.color.withValues(alpha: .14),
    shape: StadiumBorder(side: BorderSide(color: trip.color, width: 1.2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: trip.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                trip.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
