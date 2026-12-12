import '../../../core/widgets/app_dialog_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_drawer.dart';
import '../../../services/permission_service.dart';
import '../widgets/latest_trip_preview.dart';
import '../widgets/trip_actions.dart';
import '../widgets/trip_calendar.dart';
import '../widgets/trip_cover.dart';
import '../widgets/trip_list_tile.dart';
import '../widgets/trip_recency.dart';
import '../widgets/trip_summary.dart';
import '../widgets/trip_tag_editor.dart';

/// 메인 화면.
/// 일정이 있으면 "내 여행"(캘린더 + 여행 목록 + 고른 여행의 일자별 일정)이 위로 오고
/// 일정 만들기 버튼은 그 아래로 내려간다. 일정이 없으면 일정 만들기가 맨 위에 크게 보인다.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.api, this.today});
  final PlannerApi? api;
  final DateTime? today;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool isLocationPermissionLoading = true;
  bool locationPermissionGranted = false;

  late final PlannerApi api;
  List<TripSummary>? _trips;
  String? _error;
  int? _selectedId;
  String? _tagFilter;

  /// 여행 목록은 처음 4개만 보이고, 더 보기를 누르면 전부 펼친다
  static const _collapsedCount = 4;
  bool _listExpanded = false;
  int _session = -1, _plansRevision = -1, _loadId = 0;

  DateTime get _today => DateUtils.dateOnly(widget.today ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLocationPermissionStatus();
    api = widget.api ?? PlannerApi.instance;
    api.addListener(_apiChanged);
    _apiChanged();
    TripRecency.order.addListener(_recencyChanged);
    TripRecency.load();
  }

  void _recencyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    api.removeListener(_apiChanged);
    TripRecency.order.removeListener(_recencyChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadLocationPermissionStatus();
    }
  }

  Future<void> _loadLocationPermissionStatus() async {
    final locationGranted = await PermissionService.isLocationGranted();

    if (!mounted) return;

    setState(() {
      locationPermissionGranted = locationGranted;
      isLocationPermissionLoading = false;
    });
  }

  void _apiChanged() {
    if (_session == api.sessionRevision &&
        _plansRevision == api.plansRevision) {
      return;
    }
    if (_session != api.sessionRevision) {
      _trips = null;
      _selectedId = null;
      _tagFilter = null;
    }
    _session = api.sessionRevision;
    _plansRevision = api.plansRevision;
    _loadTrips();
  }

  Future<void> _loadTrips() async {
    final id = ++_loadId, revision = api.sessionRevision;
    if (!api.isLoggedIn) {
      if (mounted) setState(() => _trips = const []);
      return;
    }
    if (mounted) setState(() => _error = null);
    try {
      final raw = await api.listPlans();
      if (!mounted || id != _loadId || revision != api.sessionRevision) return;
      final trips = sortTrips(raw.map(TripSummary.fromJson).toList(), _today);
      setState(() {
        _trips = trips;
        if (!trips.any((t) => t.id == _selectedId)) {
          _selectedId = defaultTrip(trips, _today)?.id;
        }
        if (_tagFilter != null && !allTags(trips).contains(_tagFilter)) {
          _tagFilter = null;
        }
      });
    } catch (e) {
      if (mounted && id == _loadId)
        setState(() {
          _error = e.toString();
          _trips ??= const [];
        });
    }
  }

  Future<void> _startTrip() async {
    final controller = TextEditingController(text: TripDraft.instance.title);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('여행 일정 이름'),
        content: TextField(
          controller: controller,
          maxLength: 100,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '미입력 시 첫 도시 ~ 마지막 도시 여행',
            labelText: '일정 이름 (선택)',
          ),
        ),
        actions: [
          AppDialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                child: const Text('다음'),
              ),
            ],
          ),
        ],
      ),
    );
    // Dialog exit animation still reads its controller.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (!mounted || title == null) return;
    TripDraft.instance.title = title;
    context.go(AppRoutes.tripPeriod);
  }

  /// 맨 위 사진에 보여 줄 여행: 진행 중·다가오는 여행 가운데 최근 본 여행(목록·캘린더 맨 위와 같은 여행),
  /// 최근 본 여행이 없으면 가장 먼저 시작하는 여행
  /// (여행 중인 여행이 여러 개면 가장 먼저 시작한 것만 보여 줘서, 목록에서 고른 여행과 사진이 달랐다)
  TripSummary? get _nextTrip {
    final upcoming =
        (_trips ?? const <TripSummary>[])
            .where((t) => t.dated && !t.isPast(_today))
            .toList()
          ..sort((a, b) => a.start!.compareTo(b.start!));
    final viewed = upcoming.where((t) => TripRecency.rank(t.id) != null).toList()
      ..sort((a, b) => TripRecency.rank(a.id)!.compareTo(TripRecency.rank(b.id)!));
    return viewed.firstOrNull ?? upcoming.firstOrNull;
  }

  String get _greeting {
    final next = _nextTrip;
    if (next == null) return '오늘은 어떤 여행을\n계획해볼까요?';
    final status = next.status(_today);
    return status == '여행 중'
        ? '즐거운 여행 되세요!\n오늘 일정을 확인해 보세요.'
        : '다음 여행까지\n${status.replaceFirst('D-', '')}일 남았어요.';
  }

  /// 목록 맨 위 "최근 본 여행"에 올리는 개수
  static const _recentCount = 3;

  /// 최근 본 여행(최대 3개, 최근 순)을 맨 위로, 나머지는 원래 순서
  List<TripSummary> get _visibleTrips {
    final all = _trips ?? const <TripSummary>[];
    final trips = _tagFilter == null
        ? all
        : all.where((t) => t.tags.contains(_tagFilter)).toList();
    final recent =
        trips.where((t) => TripRecency.rank(t.id) != null).toList()
          ..sort((a, b) => TripRecency.rank(a.id)!.compareTo(TripRecency.rank(b.id)!));
    final top = recent.take(_recentCount).toList();
    final topIds = top.map((t) => t.id).toSet();
    return [...top, ...trips.where((t) => !topIds.contains(t.id))];
  }

  bool _isRecent(TripSummary trip, List<TripSummary> shown) {
    final i = shown.indexOf(trip);
    return i >= 0 &&
        i < _recentCount &&
        TripRecency.rank(trip.id) != null &&
        shown.take(i + 1).every((t) => TripRecency.rank(t.id) != null);
  }

  String _groupOf(TripSummary trip, List<TripSummary> shown) {
    if (_isRecent(trip, shown)) return '최근 본 여행';
    return trip.isPast(_today)
        ? '지난 여행'
        : trip.dated
        ? '다가오는 여행'
        : '날짜 미정';
  }

  /// 여행을 열면: 최근 본 여행 맨 위로 + 캘린더에서도 그 여행을 대표로 보여 주고 그 주로 이동
  void _select(TripSummary trip, {required bool wide}) {
    TripRecency.touch(trip.id);
    setState(() => _selectedId = trip.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TripPreviewPage(api: api, trip: trip),
      ),
    );
  }

  Future<void> _menu(TripSummary trip, TripMenuAction action) async {
    switch (action) {
      case TripMenuAction.open:
        await openTrip(context, api, trip.id);
      case TripMenuAction.rename:
        await renameTrip(context, api, trip);
      case TripMenuAction.tags:
        await _editTags(trip);
      case TripMenuAction.delete:
        await deleteTrip(context, api, trip);
    }
  }

  Future<void> _editTags(TripSummary trip) async {
    final saved = await showTripTagEditor(context, trip, api: api);
    if (saved != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('태그를 저장했어요.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      endDrawer: const AppDrawer(currentRoute: AppRoutes.home),
      // 여행이 있을 때는 일정 만들기를 목록 맨 아래 대신 오른쪽 아래에 떠 있는 버튼으로 (홈에서만)
      floatingActionButton: (_trips?.isNotEmpty ?? false)
          ? _CreateTripFab(onTap: _startTrip)
          : null,
      body: SafeArea(
        child: Builder(
          builder: (context) {
            return LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 900;
                final side = wide ? 32.0 : 20.0;
                return RefreshIndicator(
                  onRefresh: _loadTrips,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(side, 18, side, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _HomeHeader(
                              text: _greeting,
                              onMenuTap: () =>
                                  Scaffold.of(context).openEndDrawer(),
                            ),
                            const SizedBox(height: 24),
                            ..._body(wide),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  List<Widget> _body(bool wide) {
    final trips = _trips;
    // 정보·긴급 화면은 아래 탭 메뉴로 옮겨서 홈에는 두지 않는다
    const helpers = <Widget>[];

    if (trips == null) {
      return [
        const Padding(
          padding: EdgeInsets.all(24),
          child: LinearProgressIndicator(),
        ),
      ];
    }

    if (trips.isEmpty) {
      return [
        _CreateTripHero(onTap: _startTrip),
        const SizedBox(height: 28),
        const _SectionTitle(title: '내 여행'),
        const SizedBox(height: 12),
        _Panel(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            child: Column(
              children: [
                const Icon(
                  Icons.luggage_rounded,
                  size: 40,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(height: 12),
                Text(
                  _error ?? '아직 만든 여행이 없어요.\n위에서 첫 여행 일정을 만들어 보세요.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
                if (_error != null)
                  TextButton(
                    onPressed: _loadTrips,
                    child: const Text('다시 불러오기'),
                  ),
              ],
            ),
          ),
        ),
        ...helpers,
      ];
    }

    final visible = _visibleTrips;
    final shownTrips = _listExpanded
        ? visible
        : visible.take(_collapsedCount).toList();
    final tags = allTags(trips);

    final calendar = _Panel(
      padding: const EdgeInsets.fromLTRB(18, 10, 10, 14),
      child: TripCalendar(
        key: const ValueKey('home-trip-calendar'),
        trips: trips,
        today: _today,
        selectedId: _selectedId,
        onSelect: (trip) => _select(trip, wide: wide),
      ),
    );

    final list = _Panel(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tags.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                children: [
                  for (final tag in [null, ...tags])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        key: ValueKey('home-tag-filter-${tag ?? 'all'}'),
                        label: Text(tag == null ? '전체' : '#$tag'),
                        selected: _tagFilter == tag,
                        onSelected: (_) => setState(() {
                          _tagFilter = tag;
                          _listExpanded = false;
                        }),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                '이 태그가 붙은 여행이 없어요.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          for (final (i, trip) in shownTrips.indexed) ...[
            if (i == 0 ||
                _groupOf(shownTrips[i - 1], visible) !=
                    _groupOf(trip, visible))
              _ListLabel(_groupOf(trip, visible)),
            TripListTile(
              key: ValueKey('home-trip-${trip.id}'),
              trip: trip,
              today: _today,
              selected: false,
              onTap: () => _select(trip, wide: wide),
              onMenu: (action) => _menu(trip, action),
            ),
          ],
          // 여행이 많으면 4개까지만 보이고 펼치기/접기
          if (visible.length > _collapsedCount)
            TextButton.icon(
              key: const ValueKey('home-trip-list-toggle'),
              onPressed: () => setState(() => _listExpanded = !_listExpanded),
              icon: Icon(
                _listExpanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
              ),
              label: Text(
                _listExpanded
                    ? '접기'
                    : '${visible.length - _collapsedCount}개 더 보기',
              ),
            ),
        ],
      ),
    );

    final header = _SectionTitle(
      title: '내 여행',
      count: trips.length,
      actionText: '전체보기',
      onAction: () => context.go(AppRoutes.schedule),
    );

    final next = _nextTrip;
    return [
      if (next != null) ...[
        _NextTripCard(
          key: ValueKey('home-next-trip-${next.id}'),
          trip: next,
          today: _today,
          api: api,
          onTap: () => _select(next, wide: wide),
        ),
        const SizedBox(height: 28),
      ],
      header,
      const SizedBox(height: 12),
      calendar,
      const SizedBox(height: 12),
      list,
      // 오른쪽 아래 "여행 일정짜기" 버튼에 마지막 여행이 가리지 않게
      const SizedBox(height: 72),
      ...helpers,
    ];
  }
}

/// 내 여행 목록에서 여행을 누르면 열리는 화면: 일자별 일정 리스트
class _TripPreviewPage extends StatelessWidget {
  const _TripPreviewPage({required this.api, required this.trip});
  final PlannerApi api;
  final TripSummary trip;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    // 큰 사진이 화면 맨 위까지 깔리도록 제목줄을 투명하게 겹친다
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    body: LatestTripPreview(
      key: ValueKey('page-preview-${trip.id}'),
      api: api,
      planId: trip.id,
      fullPage: true,
      tags: trip.tags,
      coverPlaceId: trip.coverPlaceId,
      color: trip.color,
    ),
  );
}

/// 메인 맨 위: 가장 가까운 여행을 사진 카드로 크게 보여 준다
class _NextTripCard extends StatelessWidget {
  const _NextTripCard({
    super.key,
    required this.trip,
    required this.today,
    required this.api,
    required this.onTap,
  });
  final TripSummary trip;
  final DateTime today;
  final PlannerApi api;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = trip.status(today);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      elevation: 4,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        child: TripHeroImage(
          placeId: trip.coverPlaceId,
          color: trip.color,
          api: api,
          height: 210,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: status == '여행 중'
                            ? AppColors.success
                            : AppColors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        status,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      trip.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        trip.dateLabel,
                        if (trip.cityLabel.isNotEmpty) trip.cityLabel,
                      ].join(' · '),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .22),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final VoidCallback onMenuTap;

  const _HomeHeader({required this.onMenuTap, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              height: 1.3,
              color: AppColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
        ),

      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.count,
    this.actionText,
    this.onAction,
  });
  final String title;
  final int? count;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        title,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      if (count != null) ...[
        const SizedBox(width: 6),
        Text(
          '$count',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
      ],
      const Spacer(),
      if (actionText != null)
        TextButton(onPressed: onAction, child: Text(actionText!)),
    ],
  );
}

class _ListLabel extends StatelessWidget {
  const _ListLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.textTertiary,
      ),
    ),
  );
}

/// 흰 바탕 둥근 카드
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .04),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

/// 일정이 없을 때 맨 위에 크게 보이는 일정 만들기
class _CreateTripHero extends StatelessWidget {
  final VoidCallback onTap;

  const _CreateTripHero({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: const ValueKey('home-create-trip'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 18),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '여행 일정 만들기',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        '기간과 도시, 테마를 고르면 이동 경로와 교통비까지 담은 일정을 만들어 드려요.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 홈 오른쪽 아래에 떠 있는 "여행 일정짜기" 버튼 (트리플처럼 알약 모양 배너)
class _CreateTripFab extends StatelessWidget {
  const _CreateTripFab({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF3CC9C4), AppColors.primary],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ),
      borderRadius: BorderRadius.circular(999),
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: .28),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('home-create-trip'),
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_calendar_rounded, color: Colors.white, size: 22),
              SizedBox(width: 8),
              Text(
                '여행 일정짜기',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
