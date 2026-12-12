import 'package:flutter/material.dart';
import 'dart:ui' show PointerDeviceKind;
import 'package:go_router/go_router.dart';
import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/itinerary_presentation.dart';
import '../../../core/theme/app_colors.dart';
import 'trip_cover.dart';

/// 고른 여행의 일자별 일정 미리보기 (메인 화면).
/// [planId] 가 없으면 가장 최근 일정을 보여 준다.
class LatestTripPreview extends StatefulWidget {
  const LatestTripPreview({
    super.key,
    this.api,
    this.planId,
    this.listHeight = 330,
    this.showHeader = true,
    this.fullPage = false,
    this.tags = const [],
    this.coverPlaceId,
    this.color = AppColors.primary,
  });
  final PlannerApi? api;
  final int? planId;
  final double listHeight;
  final bool showHeader;

  /// 여행 화면 전체로 쓸 때: 큰 제목, 남은 높이를 모두 쓰는 일정 목록, 아래 고정 버튼
  final bool fullPage;
  final List<String> tags;

  /// 전체 화면일 때 맨 위 큰 사진으로 쓸 장소와, 사진이 없을 때 칠할 여행 색
  final String? coverPlaceId;
  final Color color;
  @override
  State<LatestTripPreview> createState() => _LatestTripPreviewState();
}

class _LatestTripPreviewState extends State<LatestTripPreview> {
  late final PlannerApi api;
  final PageController pages = PageController();
  final ScrollController _dayStrip = ScrollController();
  Map<String, dynamic>? summary, detail;
  bool loading = true;
  String? error;
  int day = 0, loadId = 0;
  int _session = -1, _plans = -1;
  @override
  void initState() {
    super.initState();
    api = widget.api ?? PlannerApi.instance;
    api.addListener(_apiChanged);
    _apiChanged();
  }

  @override
  void didUpdateWidget(covariant LatestTripPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.planId != widget.planId) {
      detail = null;
      _load();
    }
  }

  @override
  void dispose() {
    api.removeListener(_apiChanged);
    pages.dispose();
    _dayStrip.dispose();
    super.dispose();
  }

  void _apiChanged() {
    if (_session == api.sessionRevision && _plans == api.plansRevision) return;
    final accountChanged = _session != api.sessionRevision;
    _session = api.sessionRevision;
    _plans = api.plansRevision;
    if (accountChanged) {
      summary = null;
      detail = null;
    }
    _load();
  }

  Future<void> _load() async {
    final id = ++loadId, revision = api.sessionRevision;
    setState(() {
      loading = api.isLoggedIn && detail == null;
      if (!api.isLoggedIn) {
        summary = null;
        detail = null;
      }
      error = null;
      day = 0;
    });
    if (!api.isLoggedIn) return;
    try {
      Map<String, dynamic>? latest;
      if (widget.planId != null) {
        latest = {'id': widget.planId};
      } else {
        final plans = await api.listPlans();
        plans.sort((a, b) => (b['id'] as num).compareTo(a['id'] as num));
        latest = plans.isEmpty ? null : plans.first;
      }
      final data = latest == null
          ? null
          : await api.getPlan((latest['id'] as num).toInt());
      if (!mounted || id != loadId || revision != api.sessionRevision) return;
      setState(() {
        summary = latest;
        detail = data;
        loading = false;
      });
      if (pages.hasClients) pages.jumpToPage(0);
      if (_dayStrip.hasClients) _dayStrip.jumpTo(0);
    } catch (e) {
      if (mounted && id == loadId && revision == api.sessionRevision)
        setState(() {
          loading = false;
          error = e.toString();
        });
    }
  }

  void _goDay(int index) {
    pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 전체 화면은 불러오는 동안에도 위쪽 사진 자리를 먼저 채워 둔다 (흰 뒤로가기 버튼이 보이도록)
    if (widget.fullPage && (loading || error != null || detail == null))
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TripHeroImage(
            placeId: widget.coverPlaceId,
            color: widget.color,
            api: api,
            height: 240 + MediaQuery.paddingOf(context).top,
            child: const SizedBox.shrink(),
          ),
          Expanded(
            child: Center(
              child: loading
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error ?? '일정이 없습니다.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (error != null)
                          TextButton(
                            onPressed: _load,
                            child: const Text('다시 불러오기'),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      );
    if (loading)
      return const Padding(
        padding: EdgeInsets.all(24),
        child: LinearProgressIndicator(),
      );
    if (error != null)
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error!),
            TextButton(onPressed: _load, child: const Text('다시 불러오기')),
          ],
        ),
      );
    if (detail == null)
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          '일정이 없습니다.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    final request = Map<String, dynamic>.from(detail!['request'] as Map),
        response = detail!['response'] as Map;
    final timeline = (response['timeline'] as List? ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final dated = request['startDate'] != null;
    final start =
            DateTime.tryParse(request['startDate']?.toString() ?? '') ??
            DateTime(1970),
        end =
            DateTime.tryParse(request['endDate']?.toString() ?? '') ??
            DateTime(
              1970,
            ).add(Duration(days: (request['tripDays'] as num).toInt() - 1));
    final count = end.difference(start).inDays + 1;
    String dayLabel(int index) {
      if (!dated) return '${index + 1}일차';
      final d = start.add(Duration(days: index));
      const week = ['월', '화', '수', '목', '금', '토', '일'];
      return '${index + 1}일차 ${d.month}.${d.day}(${week[d.weekday - 1]})';
    }

    void openPlan() => context.go(AppRoutes.generated, extra: detail);
    final cityCount = (request['cities'] as List?)?.length ?? 0;

    final dayStrip = SizedBox(
      height: 48,
      child: ListView.separated(
        controller: _dayStrip,
        padding: EdgeInsets.symmetric(
          horizontal: widget.fullPage ? 20 : 16,
          vertical: 6,
        ),
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) => ChoiceChip(
          key: ValueKey('preview-day-$index'),
          label: Text(dayLabel(index)),
          selected: index == day,
          onSelected: (_) => _goDay(index),
          labelStyle: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: index == day ? Colors.white : AppColors.textSecondary,
          ),
          selectedColor: AppColors.navy,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );

    final dayPages = PageView.builder(
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      controller: pages,
      itemCount: count,
      onPageChanged: (value) => setState(() => day = value),
      itemBuilder: (context, index) {
        final items =
            timeline.where((i) => i['day'] == index + 1).toList()..sort(
              (a, b) => itineraryOrder(a).compareTo(itineraryOrder(b)),
            );
        if (items.isEmpty)
          return const Center(
            child: Text(
              '이 날의 일정이 없습니다.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        return ListView.builder(
          padding: widget.fullPage
              ? const EdgeInsets.fromLTRB(20, 8, 20, 24)
              : const EdgeInsets.fromLTRB(20, 8, 20, 12),
          itemCount: items.length,
          itemBuilder: (context, i) => _PreviewRow(
            item: items[i],
            first: i == 0,
            last: i == items.length - 1,
            large: widget.fullPage,
            onTap: widget.fullPage ? openPlan : null,
          ),
        );
      },
    );

    if (widget.fullPage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TripHeroImage(
            placeId: widget.coverPlaceId,
            color: widget.color,
            api: api,
            height: 240 + MediaQuery.paddingOf(context).top,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.tags.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in widget.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .22),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '#$tag',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  '${request['title'] ?? summary?['title'] ?? '여행'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black38, blurRadius: 8)],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    dated
                        ? '${request['startDate']} ~ ${request['endDate']}'
                        : '$count일 · 날짜 미정',
                    if (cityCount > 0) '$cityCount개 도시',
                  ].join(' · '),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          dayStrip,
          const Divider(height: 1),
          Expanded(child: dayPages),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton.icon(
                key: const ValueKey('preview-open-plan'),
                onPressed: openPlan,
                icon: const Icon(Icons.map_outlined),
                label: const Text('지도와 상세 일정 보기'),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${request['title'] ?? summary?['title'] ?? '여행'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dated
                            ? '${request['startDate']} ~ ${request['endDate']}'
                            : '$count일 · 날짜 미정',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  key: const ValueKey('preview-open-plan'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    backgroundColor: AppColors.primarySoft,
                    foregroundColor: AppColors.primary,
                  ),
                  onPressed: () =>
                      context.go(AppRoutes.generated, extra: detail),
                  child: const Text('일정 열기'),
                ),
              ],
            ),
          ),
        dayStrip,
        SizedBox(height: widget.listHeight, child: dayPages),
      ],
    );
  }
}

/// 시간 · 점과 세로줄 · 장소 이름 / 종류
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.item,
    required this.first,
    required this.last,
    this.large = false,
    this.onTap,
  });
  final Map<String, dynamic> item;
  final bool first, last, large;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final category = itineraryCategory(item);
    final color = AppColors.forCategory(category);
    final leg = item['transportFromPrevious'];
    final move =
        leg is Map &&
            leg['durationMinutes'] is num &&
            (leg['durationMinutes'] as num) > 0
        ? itineraryTransportSummary(leg)
        : '';
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 48,
            child: Padding(
              padding: EdgeInsets.only(top: large ? 16 : 12),
              child: Text(
                '${item['time'] ?? ''}',
                style: TextStyle(
                  fontSize: large ? 14 : 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: large ? 18 : 14,
                  color: first ? Colors.transparent : AppColors.border,
                ),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : AppColors.border,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: large ? 12 : 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item['placeName'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: large ? 16 : 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [category, if (move.isNotEmpty) move].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          Expanded(child: row),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textTertiary,
          ),
        ],
      ),
    );
  }
}

class TripDate {
  static String format(DateTime date) => '${date.month}월 ${date.day}일';
}
