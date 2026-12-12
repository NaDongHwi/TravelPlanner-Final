import '../../../core/network/planner_api.dart';
import '../../../core/widgets/app_dialog_actions.dart';
import '../../../core/widgets/reveal_on_focus.dart';
import 'dart:convert';
import '../../../core/state/island_travel_labels.dart';
import '../widgets/city_selection_map.dart';
import '../../../core/state/city_coordinates.dart';
import '../../../core/state/city_ordering.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/state/draft_autosave.dart';
import '../../../core/theme/app_colors.dart';
import '../widgets/trip_bottom_navigation.dart';
import '../widgets/trip_step_header.dart';
import '../widgets/trip_step_indicator.dart';

class TripRegionPage extends StatefulWidget {
  const TripRegionPage({super.key});

  @override
  State<TripRegionPage> createState() => _TripRegionPageState();
}

class _TripRegionPageState extends State<TripRegionPage>
    with DraftAutosave<TripRegionPage> {
  @override
  void saveDraft() {
    if (!canSaveDraft) return;
    final d = TripDraft.instance;
    d.cities = [...selectedCities, ...customCities];
    d.customCities = customCities.toList();
    d.excludeSuburbs = isCityFixed;
    d.pendingCity = customCityController.text;
  }

  // =========================================================
  // 도시 선택 설정
  //
  // 대표 도시와 직접 입력 도시를 합쳐
  // 최대 50개까지 선택할 수 있습니다.
  // =========================================================

  static const int maxSelectedCities = 50;

  // 목록에서 선택한 대표 도시
  final Set<String> selectedCities = {};

  // 사용자가 직접 입력한 도시
  final Set<String> customCities = {};

  final _scrollController = ScrollController();
  // 태블릿에서 자판이 올라오면 화면 높이가 줄어 휴대폰용 배치로 바뀐다.
  // 배치가 바뀌어도 도시 입력 칸을 새로 만들지 않고 옮기기만 해서, 입력 중인 상태(자판)가 유지되게 한다.
  final _customCityKey = GlobalKey();
  // 세로가 짧은 화면(휴대폰)에서는 제목·지도까지 함께 스크롤된다
  bool _compact = false;
  final _regionControllers = <String, ExpansibleController>{};
  String? get _anchorCity => itineraryAnchorCity(
    TripDraft.instance.title,
    presetCities,
    [...selectedCities, ...customCities],
  );

  void _revealSelectedRegion(String city, String? previousAnchor) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final group = regionGroups
          .where((g) => g.cities.contains(city))
          .firstOrNull;
      if (group != null) _regionControllers[group.name]?.expand();
      // 휴대폰 화면에서는 도시를 고를 때마다 맨 위(지도)로 튀지 않게 한다
      if (!_compact &&
          previousAnchor != _anchorCity &&
          _scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  // 도시 고정 여부
  bool isCityFixed = false;

  final TextEditingController customCityController = TextEditingController();

  // =========================================================
  // 일본 9개 권역 + 주요 대도시 / 유명도시
  //
  // 목록에 없는 소도시는 아래 직접 입력 기능을 통해
  // 추가할 수 있습니다.
  // =========================================================

  final List<_RegionGroup> regionGroups = const [
    _RegionGroup(
      name: '홋카이도',
      description: '삿포로, 오타루, 하코다테 등 홋카이도 주요 여행 도시',
      cities: ['삿포로', '오타루', '하코다테', '아사히카와', '후라노'],
    ),

    _RegionGroup(
      name: '도호쿠',
      description: '센다이, 아오모리 등 일본 북동부의 주요 여행 도시',
      cities: ['센다이', '아오모리', '히로사키', '모리오카', '야마가타', '아이즈와카마쓰'],
    ),

    _RegionGroup(
      name: '간토',
      description: '도쿄, 요코하마 등 수도권 중심의 주요 여행 도시',
      cities: ['도쿄', '요코하마', '가마쿠라', '닛코', '가와고에', '지바'],
    ),

    _RegionGroup(
      name: '주부',
      description: '나고야, 가나자와 등 일본 중부의 주요 여행 도시',
      cities: ['나고야', '가나자와', '다카야마', '마쓰모토', '시즈오카', '니가타'],
    ),

    _RegionGroup(
      name: '간사이',
      description: '오사카, 교토, 고베 등 인기 여행 도시',
      cities: ['오사카', '교토', '고베', '나라', '히메지', '와카야마'],
    ),

    _RegionGroup(
      name: '주고쿠',
      description: '히로시마, 오카야마 등 서일본의 주요 여행 도시',
      cities: ['히로시마', '오카야마', '구라시키', '돗토리', '마쓰에', '시모노세키'],
    ),

    _RegionGroup(
      name: '시코쿠',
      description: '마쓰야마, 다카마쓰 등 시코쿠의 주요 여행 도시',
      cities: ['마쓰야마', '다카마쓰', '고치', '도쿠시마', '나루토'],
    ),

    _RegionGroup(
      name: '규슈',
      description: '후쿠오카, 나가사키 등 규슈의 주요 여행 도시',
      cities: ['후쿠오카', '나가사키', '구마모토', '벳푸', '가고시마'],
    ),

    _RegionGroup(
      name: '오키나와',
      description: '나하, 이시가키 등 오키나와의 주요 여행 도시',
      cities: ['나하', '이시가키', '미야코지마', '나고', '오키나와'],
    ),
  ];

  // =========================================================
  // 현재 선택된 전체 도시 개수
  // =========================================================

  int get totalSelectedCityCount => selectedCities.length + customCities.length;

  // =========================================================
  // 앱에 등록되어 있는 모든 대표 도시
  //
  // 직접 입력한 도시가 이미 대표 도시 목록에 있는지
  // 확인할 때 사용합니다.
  // =========================================================

  List<_RegionGroup> get orderedGroups {
    final anchor = itineraryAnchorCity(
      TripDraft.instance.title,
      presetCities,
      TripDraft.instance.cities,
    );
    if (anchor == null) return regionGroups;
    final groups = regionGroups
        .map(
          (g) => _RegionGroup(
            name: g.name,
            description: g.description,
            cities: [...g.cities]..sort((a, b) => compareCities(anchor, a, b)),
          ),
        )
        .toList();
    double distance(_RegionGroup g) => g.cities
        .map((c) => cityDistance(anchor, c))
        .reduce((a, b) => a < b ? a : b);
    groups.sort((a, b) {
      if (a.cities.contains(anchor)) return b.cities.contains(anchor) ? 0 : -1;
      if (b.cities.contains(anchor)) return 1;
      final da = distance(a), db = distance(b);
      final value = da.isFinite && db.isFinite
          ? (da / 10).round().compareTo((db / 10).round())
          : da.compareTo(db);
      return value == 0 ? a.name.compareTo(b.name) : value;
    });
    return groups;
  }

  Set<String> get presetCities {
    return regionGroups.expand((group) => group.cities).toSet();
  }

  @override
  void dispose() {
    saveDraft();
    customCityController.dispose();
    _scrollController.dispose();
    for (final controller in _regionControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  // =========================================================
  // 대표 도시 선택 / 선택 해제
  // =========================================================

  void _toggleCity(String city) {
    final previousAnchor = _anchorCity;
    // 이미 선택한 도시를 다시 누르면 선택 해제
    if (selectedCities.contains(city)) {
      setState(() {
        selectedCities.remove(city);
      });
      if (_anchorCity != null)
        _revealSelectedRegion(_anchorCity!, previousAnchor);

      return;
    }

    // 대표 도시 + 직접 입력 도시 합산 최대 50개
    if (totalSelectedCityCount >= maxSelectedCities) {
      _showMaximumCityMessage();
      return;
    }

    setState(() {
      selectedCities.add(city);
    });
    _revealSelectedRegion(city, previousAnchor);
  }

  // =========================================================
  // 소도시 직접 입력
  //
  // 실제로 존재하는 일본 도시인지 여부는
  // 추후 백엔드에서 검증합니다.
  // =========================================================

  void _addCustomCity() {
    final previousAnchor = _anchorCity;
    final city = customCityController.text.trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    // 빈 문자열 방지
    if (city.isEmpty) {
      showTripMessage(
        context,
        '추가할 도시명을 입력해주세요.',
        kind: TripMessageKind.error,
      );

      return;
    }

    // 한 번에 여러 도시를 넣는 것을 방지
    if (city.contains(',') || city.contains('、') || city.contains('\n')) {
      showTripMessage(
        context,
        '도시는 한 번에 하나씩 입력해주세요.',
        kind: TripMessageKind.error,
      );

      return;
    }

    // 이미 대표 도시로 선택되어 있는 경우
    if (selectedCities.contains(city)) {
      showTripMessage(
        context,
        '$city은(는) 이미 선택되어 있습니다.',
        kind: TripMessageKind.error,
      );

      customCityController.clear();

      return;
    }

    // 이미 직접 입력한 도시인 경우
    if (customCities.contains(city)) {
      showTripMessage(
        context,
        '$city은(는) 이미 추가되어 있습니다.',
        kind: TripMessageKind.error,
      );

      customCityController.clear();

      return;
    }

    if (totalSelectedCityCount >= maxSelectedCities) {
      _showMaximumCityMessage();
      return;
    }

    // =======================================================
    // 직접 입력한 값이 이미 대표 도시 목록에 있다면
    // customCities가 아닌 selectedCities로 처리
    // =======================================================

    if (presetCities.contains(city)) {
      setState(() {
        selectedCities.add(city);
        customCityController.clear();
      });
      _revealSelectedRegion(city, previousAnchor);

      showTripMessage(
        context,
        '$city은(는) 대표 도시 목록에 있어 선택 목록에 추가했습니다.',
        kind: TripMessageKind.success,
      );

      return;
    }

    // 목록에 없는 도시는 직접 입력 도시로 저장
    setState(() {
      customCities.add(city);
      customCityController.clear();
    });
    _revealSelectedRegion(city, previousAnchor);
    _locateCustomCity(city);
    showTripMessage(
        context,
        '$city을(를) 여행 도시에 추가했어요. 지도 아래 목록에서 확인할 수 있어요.',
        kind: TripMessageKind.success,
      );
  }

  /// 직접 입력한 도시의 좌표를 서버 장소 검색으로 찾아 지도 핀으로 보여 준다.
  /// 이미 좌표가 있으면 그대로 쓰고, 못 찾으면 핀 없이 목록에만 남는다.
  Future<void> _locateCustomCity(String city) async {
    if (cityCoordinates.containsKey(city)) return;
    try {
      final r = await PlannerApi.instance.lookupPlace(city);
      final lat = (r['latitude'] as num?)?.toDouble();
      final lng = (r['longitude'] as num?)?.toDouble();
      if (r['found'] != true || lat == null || lng == null) return;
      cityCoordinates[city] = [lat, lng];
      if (mounted) setState(() {});
    } catch (_) {
      // 검색 실패는 조용히 넘긴다: 도시는 목록에서 그대로 확인할 수 있다.
    }
  }

  // =========================================================
  // 하단 선택 목록에서 도시 삭제
  // =========================================================

  void _removeCity(String city) {
    setState(() {
      selectedCities.remove(city);
      customCities.remove(city);
    });
  }

  // =========================================================
  // 최대 선택 개수 안내
  // =========================================================

  void _showMaximumCityMessage() {
    showTripMessage(
        context,
        '도시는 직접 입력한 도시를 포함해 최대 50개까지 선택할 수 있습니다.',
        kind: TripMessageKind.error,
      );
  }

  // =========================================================
  // 지도 핀으로 도시 선택 / 해제
  // =========================================================

  void _toggleFromMap(String city) {
    if (customCities.contains(city)) {
      _removeCity(city);
    } else {
      _toggleCity(city);
    }
  }

  // =========================================================
  // 지도 크게 보기: 화면 전체에 지도를 띄우고 그대로 도시를 고른다
  // =========================================================

  Future<void> _openFullMap() async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (pageContext) => StatefulBuilder(
          builder: (pageContext, setPage) {
            final chosen = [...selectedCities, ...customCities];
            return Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(
                title: const Text('지도에서 도시 고르기'),
                actions: [
                  TextButton(
                    key: const ValueKey('city-map-done'),
                    onPressed: () => Navigator.of(pageContext).pop(),
                    child: const Text(
                      '완료',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              body: SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                        child: LayoutBuilder(
                          builder: (context, box) => CitySelectionMap(
                            cities: [...presetCities, ...customCities],
                            selected: chosen.toSet(),
                            showIslandLabels:
                                PlannerApi.instance.showAdminInformation,
                            anchorCity: _anchorCity,
                            // 아래 범례 줄을 뺀 나머지를 모두 지도로
                            mapHeight: (box.maxHeight - 72).clamp(
                              200.0,
                              double.infinity,
                            ),
                            showHeader: false,
                            onToggle: (city) {
                              _toggleFromMap(city);
                              setPage(() {});
                            },
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: chosen.isEmpty
                          ? const Text(
                              '핀을 눌러 여행할 도시를 골라 주세요.',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '선택한 도시 ${chosen.length}개',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  height: 36,
                                  child: ListView(
                                    scrollDirection: Axis.horizontal,
                                    children: [
                                      for (final city in chosen)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 6,
                                          ),
                                          child: InputChip(
                                            label: Text(city),
                                            labelStyle: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                            ),
                                            backgroundColor: AppColors.navy,
                                            side: BorderSide.none,
                                            visualDensity:
                                                VisualDensity.compact,
                                            deleteIconColor: Colors.white70,
                                            onDeleted: () {
                                              _removeCity(city);
                                              setPage(() {});
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  // =========================================================
  // 도시 고정: 누르면 버튼 바로 아래에 설명이 나온다
  // =========================================================

  /// 도시 고정 버튼을 한 번이라도 눌렀으면 아래 설명을 보여 준다
  bool _showFixedHint = false;

  void _toggleCityFixed() {
    setState(() {
      isCityFixed = !isCityFixed;
      _showFixedHint = true;
    });
  }

  // =========================================================
  // 페이지 이동
  //
  // 1단계 여행 기간
  //      ↓
  // 2단계 여행 지역
  //      ↓
  // 3단계 입출국 정보
  // =========================================================

  void _goPrevious() {
    context.go(AppRoutes.tripPeriod);
  }

  bool _confirmingCities = false;

  Future<void> _goNext() async {
    if (_confirmingCities) return;
    // 대표 도시 또는 직접 입력 도시 중
    // 최소 하나 이상 선택해야 함
    if (totalSelectedCityCount == 0) {
      showTripMessage(
        context,
        '여행할 도시를 하나 이상 선택해주세요.',
        kind: TripMessageKind.error,
      );

      return;
    }

    saveDraft();
    final cities = [...selectedCities, ...customCities]..sort();
    final signature = jsonEncode({'cities': cities, 'fixed': isCityFixed});
    if (TripDraft.instance.confirmedCitySelection != signature) {
      _confirmingCities = true;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('선택한 도시'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: cities
                      .map(
                        (city) => InputChip(
                          label: Text(
                            islandCityLabel(
                              city,
                              admin: PlannerApi.instance.showAdminInformation,
                            ),
                          ),
                          onDeleted: () {
                            _removeCity(city);
                            Navigator.pop(dialogContext, false);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  isCityFixed
                      ? '선택한 도시 안에서만 일정을 만듭니다.'
                      : '일정에 맞춰 근교를 추천할 수 있습니다.',
                ),
              ],
            ),
          ),
          actions: [
            AppDialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('선택 수정'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('다음'),
                ),
              ],
            ),
          ],
        ),
      );
      _confirmingCities = false;
      if (!mounted || confirmed != true) return;
      TripDraft.instance.confirmedCitySelection = signature;
    }

    context.go(AppRoutes.tripEntryExit);
  }

  // =========================================================
  // 화면 구성
  // =========================================================

  @override
  void initState() {
    super.initState();
    final d = TripDraft.instance;
    customCities.addAll(d.customCities);
    selectedCities.addAll(d.cities.where((c) => !customCities.contains(c)));
    for (final city in customCities) {
      _locateCustomCity(city);
    }
    isCityFixed = d.excludeSuburbs;
    customCityController.text = d.pendingCity;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // =================================================
            // 2단계 상단 헤더
            // =================================================

            const TripStepHeader(currentStep: 2),

            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final mapHeight = (constraints.maxHeight * .30).clamp(
                    140.0,
                    200.0,
                  );
                  // 휴대폰처럼 세로가 짧으면 제목·지도도 목록과 같이 스크롤 (지도가 화면을 다 차지하지 않게)
                  _compact = constraints.maxHeight < 640;
                  final header = Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const TripStepIndicator(currentStep: 2),
                            const SizedBox(height: 12),
                            Text(
                              '어느 도시로\n떠나시나요?',
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    height: 1.25,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              '여행할 권역을 열어 도시를 선택하세요. 목록에 없는 도시는 직접 입력할 수 있어요.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (PlannerApi.instance.showAdminInformation)
                              const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text(
                                  islandTravelNotice,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 10),
                            CitySelectionMap(
                              cities: [...presetCities, ...customCities],
                              selected: {...selectedCities, ...customCities},
                              showIslandLabels:
                                  PlannerApi.instance.showAdminInformation,
                              anchorCity: _anchorCity,
                              mapHeight: mapHeight,
                              showHeader: false,
                              onExpand: _openFullMap,
                              onToggle: _toggleFromMap,
                            ),
                            // 고른 도시를 지도 바로 아래에 칩으로 보여 준다 (직접 입력한 도시도 여기서 확인·삭제)
                            if (totalSelectedCityCount > 0)
                              SizedBox(
                                key: const ValueKey('selected-city-chips'),
                                height: 44,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.only(top: 8),
                                  children: [
                                    for (final city in [
                                      ...selectedCities,
                                      ...customCities,
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: InputChip(
                                          key: ValueKey('selected-city-$city'),
                                          avatar: customCities.contains(city)
                                              ? const Icon(
                                                  Icons.edit_location_alt_outlined,
                                                  size: 16,
                                                  color: Colors.white,
                                                )
                                              : null,
                                          label: Text(city),
                                          // 남색 바탕 위라 글자를 흰색으로 직접 지정
                                          labelStyle: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                          backgroundColor: AppColors.navy,
                                          selectedColor: AppColors.navy,
                                          side: BorderSide.none,
                                          selected: true,
                                          showCheckmark: false,
                                          visualDensity: VisualDensity.compact,
                                          deleteIconColor: Colors.white70,
                                          onDeleted: () => _removeCity(city),
                                          onPressed: () => _removeCity(city),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                  final list = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                              ...orderedGroups.map(
                                (group) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _RegionExpansionCard(
                                    key: ValueKey(group.name),
                                    controller: _regionControllers.putIfAbsent(
                                      group.name,
                                      ExpansibleController.new,
                                    ),
                                    group: group,
                                    selectedCities: selectedCities,
                                    onToggleCity: _toggleCity,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              RevealOnFocus(
                                child: _CustomCityInputCard(
                                  key: _customCityKey,
                                  controller: customCityController,
                                  onAdd: _addCustomCity,
                                ),
                              ),
                    ],
                  );
                  if (_compact)
                    return SingleChildScrollView(
                      key: const ValueKey('region-compact-scroll'),
                      controller: _scrollController,
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: list,
                          ),
                        ],
                      ),
                    );
                  return Column(
                    children: [
                      header,
                      Expanded(
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: list,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            // =================================================
            // 현재 선택된 도시 목록 + 도시 고정
            // =================================================

            // =================================================
            // 이전 → 여행 기간
            // 다음 → 입출국 정보
            // =================================================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _CityFixedCard(
                    value: isCityFixed,
                    onChanged: (_) => _toggleCityFixed(),
                  ),
                  // 누르는 즉시 버튼 바로 아래에 무슨 뜻인지 보여 준다
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    child: _showFixedHint
                        ? _CityFixedHint(fixed: isCityFixed)
                        : const SizedBox(width: double.infinity),
                  ),
                ],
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
// 선택된 도시 하단 표시 영역
//
// 대표 도시와 직접 입력 도시를 모두 Chip으로 표시합니다.
// 직접 입력한 도시에는 연필 아이콘이 표시됩니다.
//
// 도시 고정 설정도 이 영역에 함께 표시합니다.
// ===========================================================

class _CityFixedHint extends StatelessWidget {
  const _CityFixedHint({required this.fixed});
  final bool fixed;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('city-fixed-hint'),
    width: double.infinity,
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: fixed ? AppColors.primarySoft : AppColors.divider,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: fixed ? AppColors.primary : AppColors.border,
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          fixed ? Icons.push_pin : Icons.info_outline_rounded,
          size: 18,
          color: fixed ? AppColors.primary : AppColors.textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            fixed
                ? '도시 고정을 켰어요. 선택한 도시 안에서만 일정을 만들고, 근교 도시는 넣지 않아요.'
                : '도시 고정을 껐어요. 일정에 맞춰 선택한 도시 근처의 근교 도시도 추천할 수 있어요.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CityFixedCard extends StatelessWidget {
  const _CityFixedCard({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 42,
    child: OutlinedButton.icon(
      onPressed: () => onChanged(!value),
      icon: Icon(value ? Icons.push_pin : Icons.push_pin_outlined, size: 18),
      label: const Text('도시 고정'),
      style: OutlinedButton.styleFrom(
        foregroundColor: value ? AppColors.primary : AppColors.textSecondary,
        backgroundColor: value
            ? AppColors.primary.withValues(alpha: .08)
            : Colors.white,
        side: BorderSide(color: value ? AppColors.primary : AppColors.border),
      ),
    ),
  );
}

class _CustomCityInputCard extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onAdd;

  const _CustomCityInputCard({
    super.key,
    required this.controller,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.edit_location_alt_rounded,
                  color: AppColors.primary,
                  size: 23,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '목록에 없는 소도시',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 3),

                    const Text(
                      '한 번에 한 도시씩 직접 입력할 수 있습니다.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    onAdd();
                  },
                  decoration: InputDecoration(
                    hintText: '예: 가루이자와',
                    prefixIcon: const Icon(Icons.location_on_outlined),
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

              const SizedBox(width: 10),

              SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: onAdd,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    '추가',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          const Text(
            '직접 입력한 도시의 실제 존재 여부는 일정 생성 시 서버에서 확인합니다.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================
// 권역별 대표 도시 펼침 카드
//
// 예:
//
// 간토
// ├ 도쿄
// ├ 요코하마
// ├ 가마쿠라
// └ ...
//
// 각 권역을 펼친 뒤 대표 도시를 개별 선택 / 해제합니다.
// ===========================================================

class _RegionExpansionCard extends StatelessWidget {
  final _RegionGroup group;
  final ExpansibleController controller;
  final Set<String> selectedCities;
  final ValueChanged<String> onToggleCity;

  const _RegionExpansionCard({
    super.key,
    required this.controller,
    required this.group,
    required this.selectedCities,
    required this.onToggleCity,
  });

  @override
  Widget build(BuildContext context) {
    // 해당 권역에서 현재 선택된 도시 개수 계산
    final selectedCount = group.cities
        .where((city) => selectedCities.contains(city))
        .length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            controller: controller,
            key: ValueKey(group.name),
            initiallyExpanded: group.cities.any(
              (c) =>
                  TripDraft.instance.title.contains(c) ||
                  selectedCities.contains(c),
            ),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 6,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),

            // =================================================
            // 권역 이름 + 선택된 도시 개수
            // =================================================
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    group.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),

                if (selectedCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$selectedCount개 선택',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),

            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                group.description,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ),

            // =================================================
            // 해당 권역의 대표 도시 목록
            // =================================================
            children: group.cities.map((city) {
              final selected = selectedCities.contains(city);

              return CheckboxListTile(
                value: selected,
                onChanged: (_) {
                  onToggleCity(city);
                },
                dense: true,
                activeColor: AppColors.primary,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  islandCityLabel(
                    city,
                    admin: PlannerApi.instance.showAdminInformation,
                  ),
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: selected ? AppColors.primary : AppColors.textPrimary,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 권역 데이터 모델
//
// 각 권역은
// - 권역명
// - 설명
// - 대표 대도시 / 유명도시
// 정보를 가집니다.
// ===========================================================

class _RegionGroup {
  final String name;
  final String description;
  final List<String> cities;

  const _RegionGroup({
    required this.name,
    required this.description,
    required this.cities,
  });
}
