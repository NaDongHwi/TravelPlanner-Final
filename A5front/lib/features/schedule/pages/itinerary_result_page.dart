import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/state/trip_recency.dart';
import '../widgets/replacement_preferences_dialog.dart';
import '../widgets/city_route_overview.dart';
import '../widgets/itinerary_pdf_card.dart';
import 'package:flutter/foundation.dart';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/state/theme_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../widgets/itinerary_place_content.dart';
import '../widgets/place_photo_thumbnail.dart';
import '../widgets/pass_day_comparison.dart';
import 'package:public_file_saver/public_file_saver.dart';

import '../widgets/itinerary_route_map.dart';
import '../../../core/network/planner_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/state/itinerary_presentation.dart';
import '../../../core/state/money_display.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_dialog_actions.dart';
import 'package:flutter/services.dart';

class ItineraryResultPage extends StatefulWidget {
  final PlannerApi? api;
  final bool loadMapTiles;
  final bool showInitialCityRoute;
  final ItinerarySummary? summary;
  final Map<String, dynamic>? response;
  final Map<String, dynamic>? request;

  const ItineraryResultPage({
    super.key,
    this.api,
    this.loadMapTiles = true,
    this.showInitialCityRoute = true,
    this.summary,
    this.response,
    this.request,
  });

  @override
  State<ItineraryResultPage> createState() => _ItineraryResultPageState();
}

class _ItineraryResultPageState extends State<ItineraryResultPage> {
  late bool isSaved;
  Map<String, dynamic>? _response;
  Map<String, dynamic>? _request;
  bool _isSaving = false;
  int? get _planId => (_response?['planId'] as num?)?.toInt();
  PlannerApi get _api => widget.api ?? PlannerApi.instance;
  bool _isProcessingPdf = false;
  bool _moneyLoading = true;
  bool get _moneyReady =>
      _api.money.currency == 'JPY' || _api.money.krwPerJpy != null;

  final PublicFileSaver _fileSaver = PublicFileSaver();

  // 일정 목록은 지도 위에 올라온 판 안에 있다. 판 높이는 손잡이로만 바꾸고,
  // 목록을 스크롤해도 판은 그대로라 지도와 일정을 같이 볼 수 있다.
  final ScrollController _fallbackScroll = ScrollController();
  ScrollController get _contentController => _fallbackScroll;
  static const double _sheetInitial = .5, _sheetMin = .16;
  double _sheetSize = _sheetInitial;
  bool _sheetDragging = false;

  /// 일정 판을 끝까지 올렸을 때 높이 비율: 위 제목줄 아래까지만
  double _sheetTop(double height, double topInset) =>
      ((height - topInset - 84) / height).clamp(_sheetInitial + .05, .96);

  void _toggleSheet(double max) => setState(
    () => _sheetSize = _sheetSize < (_sheetInitial + max) / 2
        ? max
        : _sheetInitial,
  );

  /// 손을 뗀 위치(와 속도)에 따라 접힘 · 반 · 크게 중 가까운 곳에 멈춘다
  void _snapSheet(double max, double velocity) {
    final stops = [_sheetMin, _sheetInitial, max];
    var target = stops.reduce(
      (a, b) => (a - _sheetSize).abs() <= (b - _sheetSize).abs() ? a : b,
    );
    if (velocity.abs() > 700) {
      final up = velocity < 0;
      final next = up
          ? stops.where((v) => v > _sheetSize + .01)
          : stops.reversed.where((v) => v < _sheetSize - .01);
      if (next.isNotEmpty) target = next.first;
    }
    setState(() {
      _sheetDragging = false;
      _sheetSize = target;
    });
  }

  GoogleMapController? _mapController;

  int selectedDayIndex = 0;
  int? _selectedItemIndex;
  int _selectionRevision = 0;
  bool _showActions = true;
  bool _showPinNavigation = false;
  bool _isMapPinned = false;
  final Map<int, GlobalKey> _dayMapKeys = {};
  final Map<String, GlobalKey> _itemKeys = {};
  final GlobalKey _scrollViewportKey = GlobalKey();
  GlobalKey _itemKey(int index) =>
      _itemKeys.putIfAbsent('$selectedDayIndex-$index', () => GlobalKey());
  void _selectItem(int index, {bool scroll = false}) {
    if (index < 0 || index >= currentDay.items.length) return;
    setState(() {
      _selectedItemIndex = index;
      _selectionRevision++;
    });
    if (scroll && _sheetSize < .4) setState(() => _sheetSize = _sheetInitial);
    if (scroll)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _itemKey(index).currentContext;
        final box = target?.findRenderObject();
        final viewport = _scrollViewportKey.currentContext?.findRenderObject();
        if (box is RenderBox &&
            viewport is RenderBox &&
            _contentController.hasClients) {
          final delta =
              box.localToGlobal(Offset.zero).dy -
              viewport.localToGlobal(Offset.zero).dy;
          final offset =
              (_contentController.offset +
                      delta -
                      (_isMapPinned ? _mapSectionHeight : 0) -
                      12)
                  .clamp(0.0, _contentController.position.maxScrollExtent);
          _contentController.animateTo(
            offset,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      });
  }

  bool _handleUserScroll(UserScrollNotification notice) {
    if (notice.depth != 0 ||
        notice.metrics.axis != Axis.vertical ||
        notice.direction == ScrollDirection.idle)
      return false;
    final show = notice.direction == ScrollDirection.forward;
    if (_showActions != show) setState(() => _showActions = show);
    return false;
  }

  // 서버의 확인된 구간 요금과 패스 비교 결과를 표시합니다.
  Map<String, dynamic>? get _costs => _response?['transportCosts'] is Map
      ? Map<String, dynamic>.from(_response!['transportCosts'] as Map)
      : null;
  String _passPeriod(Map row) => itineraryPassPeriod(
    row,
    DateTime.tryParse(_request?['startDate']?.toString() ?? ''),
  );

  String shown(String text) => itineraryVisibleText(
    _api.money.text(text),
    admin: _api.showAdminInformation,
  );
  Map<String, List<String>> get _guidance => itineraryGuidance(
    (_response?['warnings'] as List? ?? [])
        .map((w) => shown('$w'))
        .where((w) => w.isNotEmpty)
        .toList(),
  );
  String get recommendedPass {
    final text = shown(itineraryPassSummary(_costs));
    return text.isEmpty ? '일반 승차권을 이용할 수 있습니다.' : text;
  }

  Map<String, String> dayGuidance(_ItineraryDay day) {
    final visits = day.items
        .where((i) => !RegExp(r'숙소|숙박|교통|공항|자유|식사|식음|간식').hasMatch(i.category))
        .toList();
    final meals = day.items
        .where((i) => RegExp(r'식사|식음|간식').hasMatch(i.category))
        .toList();
    final daily = (_costs?['dailyCosts'] as List? ?? [])
        .whereType<Map>()
        .where((d) => d['day'] == day.dayNumber)
        .firstOrNull;
    final fare = daily?['optimalFareYen'] ?? daily?['regularFareYen'];
    final taxi = (daily?['taxiFareYen'] as num? ?? 0).toInt();
    final durations = visits
        .map(
          (i) => RegExp(r'체류시간: (\d+)분').firstMatch(i.displayDescription ?? ''),
        )
        .whereType<RegExpMatch>()
        .map((m) => int.parse(m[1]!))
        .fold<int>(0, (a, b) => a + b);
    final values = <String, String>{
      '설명': shown(
        day.overview.isEmpty
            ? '${widget.summary?.region ?? (_request?['cities'] as List? ?? []).join(' · ')} 방문 일정'
            : itineraryOverviewDescription(day.overview),
      ),
      '관광지': visits.map((i) => i.title).join(' · '),
      '식사 장소': meals.map((i) => i.title).join(' · '),
      '관광 시간': durations > 0 ? '총 $durations분' : '',
      '교통비': fare is num
          ? shown(
              '성인 1인 · 약 ¥${fare.toInt()}${taxi > 0 ? ' + 택시 ¥$taxi' : ''}',
            )
          : '',
      '패스 비교': daily == null ? '' : shown(itineraryCompactPassDay(daily)),
    };
    values.removeWhere((key, value) => value.isEmpty);
    return values;
  }

  Widget buildDayGuidance(_ItineraryDay day) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '일정 안내',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        for (final field in dayGuidance(day).entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  child: Text(
                    field.key,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(field.value, style: const TextStyle(height: 1.5)),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  String get _costText => shown(_rawCostText);
  String get _rawCostText {
    final cost = _costs;
    if (cost == null) return '교통비 정보가 없습니다. 다시 생성하면 수집 자료를 반영합니다.';
    final unknown = (cost['unknownLegCount'] as num?)?.toInt() ?? 0;
    const routingNotice = '';
    if (unknown > 0) {
      return '${routingNotice}대중교통비 계산 미완료\n성인 1인 · 확인된 대중교통 소계 ¥${cost['knownFareYen'] ?? 0}\n요금 미확인 이동 $unknown개 · 이 금액은 전체 여행 교통비가 아닙니다.';
    }
    final estimated = (cost['estimatedLegCount'] as num? ?? 0).toInt();
    final estimateNotice = estimated > 0 ? '예상 요금 포함: $estimated개 구간\n' : '';
    return '$routingNotice${estimateNotice}성인 1인 · ${estimated > 0 ? '예상 ' : ''}대중교통비 ¥${cost['totalFareYen'] ?? cost['knownFareYen']}\n패스 적용 대중교통비 ¥${cost['knownOptimalFareYen']}';
  }

  // =========================================================
  // 날짜별 여행 일정
  //
  // 저장된 서버 응답만 표시합니다.
  // =========================================================

  late List<_ItineraryDay> days;

  _ItineraryDay get currentDay => days[selectedDayIndex];

  Set<Marker> get _currentMarkers {
    final day = currentDay;

    return {
      for (int index = 0; index < day.items.length; index++)
        if (day.items[index].hasLocation)
          Marker(
            markerId: MarkerId('day_${day.dayNumber}_$index'),
            position: day.items[index].position!,
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueAzure,
            ),
            infoWindow: InfoWindow(
              title: day.items[index].title,
              snippet: [
                day.items[index].time,
                day.items[index].category,
                day.items[index].transportDescription,
                day.items[index].displayDescription ?? '',
                day.items[index].explanation ?? day.items[index].description,
              ].where((v) => v.isNotEmpty).join('\n'),
            ),
          ),
    };
  }

  LatLng get _initialMapTarget {
    for (final item in currentDay.items) {
      if (item.hasLocation) {
        return item.position!;
      }
    }

    return const LatLng(35.681236, 139.767125);
  }

  String _placeDescription(Map<String, dynamic> place) =>
      shown(itineraryDescription(place, admin: _api.showAdminInformation));

  @override
  void initState() {
    super.initState();

    _response = widget.response;
    _request = widget.request;
    isSaved = _response != null;
    _readDays();
    // 이 일정을 방금 봤다: 홈·내 여행 목록 맨 위로
    // (화면을 만드는 중에 다른 화면이 다시 그려지지 않게 한 프레임 뒤에 기록한다)
    final viewedPlan = _planId;
    if (viewedPlan != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => TripRecency.touch(viewedPlan),
      );
    }
    _api.money.addListener(_moneyChanged);
    _api.addListener(_moneyChanged);
    _loadMoney();
    if (widget.showInitialCityRoute) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCityRouteOnce();
      });
    }
  }

  /// 전체 도시 경로는 일정마다 처음 열 때 한 번만 자동으로 띄운다.
  /// 그다음은 위쪽 지도 아이콘으로 본다. 본 일정 번호는 이 기기에 기록한다.
  static const _cityRouteSeenKey = 'city_route_seen_v1';
  Future<void> _showCityRouteOnce() async {
    final id = _planId;
    if (id != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final seen = prefs.getStringList(_cityRouteSeenKey) ?? <String>[];
        if (seen.contains('$id')) return;
        seen.add('$id');
        // 너무 길어지지 않게 최근 300개만 남긴다
        await prefs.setStringList(
          _cityRouteSeenKey,
          seen.length > 300 ? seen.sublist(seen.length - 300) : seen,
        );
      } catch (_) {
        /* 기록하지 못하면 이번에는 그냥 보여 준다 */
      }
    }
    if (mounted) await _showCityRoute(firstTime: true);
  }

  Future<void> _showCityRoute({bool firstTime = false}) async {
    final stops = itineraryCityStops(_request ?? {}, _response ?? {});
    if (stops.isEmpty) return;
    final day = await showDialog<int>(
      context: context,
      builder: (_) => CityRouteOverview(
        stops: stops,
        loadTiles: widget.loadMapTiles,
        firstTime: firstTime,
      ),
    );
    if (mounted && day != null) {
      final index = days.indexWhere((d) => d.dayNumber == day);
      if (index >= 0) _handleDayChanged(index);
    }
    if (mounted)
      setState(() {
        _selectedItemIndex = null;
        _selectionRevision++;
      });
  }

  double get _mapHeight =>
      (MediaQuery.sizeOf(context).height * .42).clamp(225.0, 375.0) * .75;

  double get _mapSectionHeight =>
      _mapHeight +
      44 +
      (_showPinNavigation &&
              currentDay.items.any((item) => item.mapNumber != null)
          ? 54
          : 0);

  Widget _pinNavigation() {
    final located = currentDay.items.indexed
        .where((e) => e.$2.mapNumber != null)
        .toList();
    if (located.isEmpty) return const SizedBox.shrink();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: SizedBox(
          height: 54,
          child: ListView.separated(
            key: const ValueKey('map-pin-navigation'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            scrollDirection: Axis.horizontal,
            itemCount: located.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (index, item) = located[i];
              return Tooltip(
                message: item.title,
                child: ChoiceChip(
                  key: ValueKey('map-pin-button-${item.mapNumber}'),
                  label: Text(
                    '${item.mapNumber}. ${item.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  showCheckmark: false,
                  selected: _selectedItemIndex == index,
                  onSelected: (_) => _selectItem(index, scroll: true),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _moneyChanged() {
    if (mounted) setState(_readDays);
  }

  Future<void> _loadMoney() async {
    if (mounted) setState(() => _moneyLoading = true);
    try {
      final currency = await _api.getHotelCurrencyPreference();
      if (!mounted) return;
      _api.money.configure(currency: currency);
    } catch (_) {}
    try {
      final rate = await _api.getExchangeRate();
      if (!mounted) return;
      _api.money.configure(rate: rate['krwPerJpy'] as num?);
    } catch (_) {}
    if (mounted) setState(() => _moneyLoading = false);
  }

  void _readDays() {
    if (_response == null) {
      days = [_ItineraryDay(dayNumber: 1, dateLabel: '', items: [])];
    } else {
      final timeline =
          (_response!['timeline'] as List? ?? [])
              .whereType<Map>()
              .map(itineraryNormalizePlace)
              .toList()
            ..sort((a, b) {
              final day = ((a['day'] as num?)?.toInt() ?? 0).compareTo(
                (b['day'] as num?)?.toInt() ?? 0,
              );
              if (day != 0) return day;
              return itineraryOrder(a).compareTo(itineraryOrder(b));
            });
      itineraryMarkLodgingDepartures(timeline);
      itineraryAttachAirportAccess(timeline);
      itineraryAttachLodgingPrices(
        timeline,
        (_response!['lodgings'] as List? ?? []).whereType<Map>().toList(),
      );
      itineraryIncludeStayBuffer(timeline);
      if (timeline.isNotEmpty &&
          (_request!['inCity']?.toString().trim().isEmpty ?? true)) {
        final first = timeline.first;
        first['_hideEmptyStartFields'] = true;
        final leg = first['transportFromPrevious'];
        if (leg is Map &&
            (leg['durationMinutes'] as num? ?? 0) <= 0 &&
            (leg['steps'] as List? ?? []).isEmpty) {
          first.remove('transportFromPrevious');
          first.remove('transit');
        }
      }
      final actualStart = DateTime.tryParse(
        _request!['startDate']?.toString() ?? '',
      );
      if (actualStart != null) {
        for (final place in timeline) {
          place['_visitWeekday'] =
              actualStart
                  .add(Duration(days: (place['day'] as num).toInt() - 1))
                  .weekday -
              1;
        }
      }
      final start = actualStart ?? DateTime(1970);
      final end =
          DateTime.tryParse(_request!['endDate']?.toString() ?? '') ??
          start.add(Duration(days: (_request!['tripDays'] as num).toInt() - 1));
      days = List.generate(
        end.difference(start).inDays + 1,
        (i) => _ItineraryDay(
          dayNumber: i + 1,
          overview:
              ((_response!['days'] as List? ?? [])
                          .whereType<Map>()
                          .where((d) => (d['day'] as num?)?.toInt() == i + 1)
                          .map((d) => d['summary']?.toString() ?? '')
                          .firstOrNull ??
                      '')
                  .trim(),
          dateLabel: actualStart == null
              ? (i == 0 ? '날짜 미지정' : '')
              : '${start.add(Duration(days: i)).year}.${start.add(Duration(days: i)).month}.${start.add(Duration(days: i)).day}',
          items: timeline
              .where((e) => (e['day'] as num?)?.toInt() == i + 1)
              .map(
                (e) => _ItineraryItem(
                  geometry:
                      (((e['transportFromPrevious'] as Map?)?['geometry']
                                  as List?) ??
                              [])
                          .whereType<Map>()
                          .where(
                            (p) =>
                                p['latitude'] is num && p['longitude'] is num,
                          )
                          .map(
                            (p) => [
                              (p['latitude'] as num).toDouble(),
                              (p['longitude'] as num).toDouble(),
                            ],
                          )
                          .toList(),
                  geometrySource:
                      (e['transportFromPrevious'] as Map?)?['geometrySource']
                          ?.toString() ??
                      '',
                  hasTransport: e['transportFromPrevious'] is Map,
                  driving: itineraryDriving(
                    (e['transportFromPrevious'] as Map?)?['mode'],
                  ),
                  airborne: [
                    'domestic-flight-fare',
                    'distance-flight',
                  ].contains((e['transportFromPrevious'] as Map?)?['source']),
                  walking:
                      (e['transportFromPrevious'] as Map?)?['mode'] == '도보',
                  airportAccessUrl: e['_airportAccessUrl'] as Uri?,
                  itineraryId: ((e['itineraryId'] ?? e['id']) as num?)?.toInt(),
                  placeId: e['placeId']?.toString(),
                  time: e['time']?.toString() ?? '',
                  title: e['placeName']?.toString() ?? '',
                  description: _placeDescription(Map<String, dynamic>.from(e)),
                  displayDescription: shown(
                    itineraryPlaceInformation(
                      e,
                      admin: _api.showAdminInformation,
                    ),
                  ),
                  explanation: shown(itineraryPlaceExplanation(e)),
                  transportDescription: e['transportFromPrevious'] is Map
                      ? shown(
                          itineraryDescription({
                            'transportFromPrevious': e['transportFromPrevious'],
                          }, admin: _api.showAdminInformation),
                        )
                      : '',
                  category: itineraryCategory(e),
                  latitude: (e['latitude'] as num?)?.toDouble(),
                  longitude: (e['longitude'] as num?)?.toDouble(),
                ),
              )
              .toList(),
        ),
      );
    }

    for (final day in days) {
      int number = 0;
      _ItineraryItem? previous;
      for (final item in day.items) {
        item.directionsUrl = null;
        if (item.hasLocation && previous != null && !item.airborne) {
          item.directionsUrl = itineraryDirectionsUrl(
            {'latitude': previous.latitude, 'longitude': previous.longitude},
            {'latitude': item.latitude, 'longitude': item.longitude},
            walking: item.walking,
            driving: item.driving,
          );
        }
        if (item.hasLocation) previous = item;
        item.mapNumber = item.hasLocation ? ++number : null;
      }
    }
  }

  @override
  void dispose() {
    _api.money.removeListener(_moneyChanged);
    _api.removeListener(_moneyChanged);
    _fallbackScroll.dispose();
    _dayStripController.dispose();
    super.dispose();
  }

  // =========================================================
  // 지도 카메라
  // =========================================================

  Future<void> _updateMapCamera() async {
    final controller = _mapController;

    if (controller == null) return;

    final positions = currentDay.items
        .where((item) => item.hasLocation)
        .map((item) => item.position!)
        .toList();

    if (positions.isEmpty) return;

    // PageView 변경 직후 Google Map 레이아웃이 갱신될 시간을 확보
    await Future<void>.delayed(const Duration(milliseconds: 180));

    if (!mounted || _mapController != controller) {
      return;
    }

    try {
      if (positions.length == 1) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(positions.first, 14.5),
        );

        return;
      }

      double minLatitude = positions.first.latitude;
      double maxLatitude = positions.first.latitude;
      double minLongitude = positions.first.longitude;
      double maxLongitude = positions.first.longitude;

      for (final position in positions.skip(1)) {
        minLatitude = math.min(minLatitude, position.latitude);
        maxLatitude = math.max(maxLatitude, position.latitude);
        minLongitude = math.min(minLongitude, position.longitude);
        maxLongitude = math.max(maxLongitude, position.longitude);
      }

      // 모든 좌표가 사실상 같은 위치인 경우
      if (minLatitude == maxLatitude && minLongitude == maxLongitude) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(positions.first, 14.5),
        );

        return;
      }

      final bounds = LatLngBounds(
        southwest: LatLng(minLatitude, minLongitude),
        northeast: LatLng(maxLatitude, maxLongitude),
      );

      await controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 54));
    } catch (_) {
      // 지도 생성 직후 카메라 이동 실패 시 화면 동작에는 영향 없음
    }
  }

  Widget _dayNavigation(String position) => Row(
    key: ValueKey('day-navigation-$position'),
    children: [
      Expanded(
        child: TextButton(
          key: ValueKey('day-$position-previous'),
          onPressed: selectedDayIndex > 0
              ? () => _handleDayChanged(selectedDayIndex - 1)
              : null,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.arrow_back, size: 19),
              SizedBox(width: 5),
              Flexible(child: Text('이전 일차', textAlign: TextAlign.center)),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TextButton(
          onPressed: days.length > 1 ? _askDayJump : null,
          child: Text(
            '${selectedDayIndex + 1}/${days.length}일차',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      Expanded(
        child: TextButton(
          key: ValueKey('day-$position-next'),
          onPressed: selectedDayIndex < days.length - 1
              ? () => _handleDayChanged(selectedDayIndex + 1)
              : null,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: Text('다음 일차', textAlign: TextAlign.center)),
              SizedBox(width: 5),
              Icon(Icons.arrow_forward, size: 19),
            ],
          ),
        ),
      ),
    ],
  );

  void _handleDayChanged(int index) {
    if (selectedDayIndex == index) return;

    setState(() {
      selectedDayIndex = index;
      _selectedItemIndex = null;
      _showActions = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _contentController.hasClients)
        _contentController.jumpTo(0);
      if (mounted) _scrollDayStrip(index);
    });
    _updateMapCamera();
  }

  // =========================================================
  // 뒤로가기 / 저장
  // =========================================================

  Future<bool> _handleBack() async {
    if (_isSaving) {
      _notice('변경 내용을 저장하고 있습니다. 잠시 기다려 주세요.');
      return false;
    }
    context.go(AppRoutes.schedule);
    return false;
  }

  void _notice(String message) {
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _saveSchedule() =>
      _notice(isSaved ? '일정과 변경 내용은 자동으로 저장됩니다.' : '일정을 먼저 생성하세요.');

  Future<void> _applyChange(
    Future<Map<String, dynamic>> Function() action, {
    bool regenerated = false,
  }) async {
    if (_isSaving || _planId == null) return;
    setState(() => _isSaving = true);
    try {
      final result = await action();
      if (!mounted) return;
      setState(() {
        _response = regenerated
            ? result
            : Map<String, dynamic>.from(result['response'] as Map);
        if (!regenerated)
          _request = Map<String, dynamic>.from(result['request'] as Map);
        isSaved = true;
        _readDays();
        if (selectedDayIndex >= days.length) selectedDayIndex = 0;
      });
      _updateMapCamera();
      _notice('변경된 일정이 자동 저장되었습니다.');
    } catch (e) {
      _notice('변경을 저장하지 못했습니다: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // =========================================================
  // 일정 삭제
  //
  // 삭제된 시간대는 그대로 유지하며 지도 마커에서는 제외합니다.
  // =========================================================

  Future<int?> _resolveItemId(_ItineraryDay day, _ItineraryItem item) async {
    if (item.itineraryId != null) return item.itineraryId;
    try {
      final saved = await _api.getPlan(_planId!);
      final response = saved['response'] as Map;
      final rows = (response['timeline'] as List)
          .whereType<Map>()
          .where((row) => row['day'] == day.dayNumber)
          .toList();
      final index = day.items.indexOf(item);
      if (index >= 0 && index < rows.length)
        item.itineraryId =
            ((rows[index]['itineraryId'] ?? rows[index]['id']) as num?)
                ?.toInt();
      if (item.itineraryId == null)
        _notice('일정 항목을 확인하지 못했습니다. 일정을 다시 열어 주세요.');
    } catch (error) {
      _notice('저장된 일정 정보를 확인하지 못했습니다: $error');
    }
    return item.itineraryId;
  }

  Future<void> _deleteItem(_ItineraryDay day, _ItineraryItem item) async {
    if (_isSaving || _planId == null) return;
    if (await _resolveItemId(day, item) == null || !mounted) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '일정을 삭제하시겠습니까?',
      message: '${item.time} ${item.title} 일정이 삭제되고 자동 저장됩니다.',
      confirmText: '삭제',
      type: AppConfirmDialogType.danger,
    );
    if (!confirmed || !mounted) return;
    await _applyChange(() => _api.deletePlanItem(_planId!, item.itineraryId!));
  }

  // =========================================================
  // AI 대체 장소 추천
  // =========================================================

  Future<void> _showEditRecommendations(
    _ItineraryDay day,
    _ItineraryItem item,
  ) async {
    if (_isSaving || _planId == null) return;
    if (await _resolveItemId(day, item) == null || !mounted) return;
    final preferences = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => ReplacementPreferencesDialog(
        companion: _request?['companion']?.toString() ?? '혼자',
      ),
    );
    if (preferences == null || !mounted) return;
    setState(() => _isSaving = true);
    List<Map<String, dynamic>> choices;
    try {
      choices = await _api.planItemAlternatives(
        _planId!,
        item.itineraryId!,
        preferences: preferences,
      );
    } catch (e) {
      _notice('대체 장소를 조회하지 못했습니다: $e');
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    if (choices.isEmpty) {
      _notice('체류시간을 줄여도 선택한 조건과 남은 일정에 맞는 다른 장소를 찾지 못했습니다. 다른 테마를 선택해 주세요.');
      return;
    }
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '${item.time} 대체 장소',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ...choices.map(
              (choice) => ListTile(
                title: Text(choice['placeName']?.toString() ?? ''),
                subtitle: Text(
                  [
                    choice['address']?.toString() ?? '',
                    if (choice['stayMinutes'] is num)
                      '예상 체류시간: ${choice['stayMinutes']}분',
                  ].where((s) => s.isNotEmpty).join('\n'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(sheetContext, choice),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '선택한 장소로 재설정할까요?',
      message:
          '해당 일차를 변경하면 체류시간과 남은 일정의 시간이 조정될 수 있습니다. 이후 관광지·식사 장소·숙소는 유지됩니다.${RegExp(r"숙소|숙박|호텔|료칸").hasMatch(item.category) ? " 숙소 변경 시 다음 날 출발 숙소와 이동 시간도 다시 계산합니다." : ""}',
      confirmText: '재설정',
    );
    if (!confirmed || !mounted) return;
    await _applyChange(
      () => _api.replacePlanItem(
        _planId!,
        item.itineraryId!,
        selected['placeId'].toString(),
        preferences: preferences,
      ),
    );
  }

  void _showItemMenu(_ItineraryDay day, _ItineraryItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _BottomSheetAction(
                  icon: Icons.auto_awesome_rounded,
                  label: '대체 장소 추천',
                  onTap: () {
                    Navigator.pop(context);

                    _showEditRecommendations(day, item);
                  },
                ),

                _BottomSheetAction(
                  icon: Icons.delete_rounded,
                  label: '삭제',
                  color: AppColors.error,
                  onTap: () {
                    Navigator.pop(context);

                    _deleteItem(day, item);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // =========================================================
  // 일정 다시 추천
  //
  // 같은 조건으로 다시 짜면 엔진이 같은 일정을 내므로,
  // 지금 일정에 있는 장소를 되도록 피해서 새로 짭니다.
  // - 이 날만: 다른 날은 그대로 두고 보고 있는 날만 바로 바꿉니다.
  // - 전체: 백그라운드로 새로 짜고, 끝나면 지금 일정을 대신합니다.
  // =========================================================

  Future<void> _regenerateSchedule() async {
    if (_isSaving || _planId == null || _request == null || days.isEmpty) return;
    final day = currentDay;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  '일정 다시 추천',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  '지금 일정에 있는 장소는 되도록 빼고 다른 곳으로 짭니다. 꼭 가 볼 만한 곳은 남을 수 있어요.',
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
              ),
              ListTile(
                key: const ValueKey('regenerate-day'),
                leading: const Icon(Icons.today_rounded),
                title: Text('${day.dayNumber}일차만 다시 짜기'),
                subtitle: const Text('다른 날 일정과 숙소는 그대로 둡니다'),
                onTap: () => Navigator.pop(sheetContext, 'day'),
              ),
              ListTile(
                key: const ValueKey('regenerate-all'),
                leading: const Icon(Icons.autorenew_rounded),
                title: const Text('전체 일정 다른 장소로 다시 짜기'),
                subtitle: const Text('숙소·고정 일정은 그대로, 끝나면 알려 드려요'),
                onTap: () => Navigator.pop(sheetContext, 'all'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'day') {
      await _applyChange(() => _api.regenerateDay(_planId!, day.dayNumber));
      return;
    }
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '전체 일정을 다시 짤까요?',
      message:
          '현재 일정이 다른 장소 위주의 새 일정으로 바뀌고 자동 저장됩니다. 이미 받은 PDF 파일은 그대로 유지됩니다.${_api.money.currency == 'KRW' ? '\n\n${MoneyDisplay.roundingNotice}' : ''}',
      confirmText: '재생성',
    );
    if (!confirmed || !mounted) return;
    try {
      _api.regeneratePlan(
        _planId!,
        _request!,
        title: _response?['title']?.toString(),
        different: true,
      );
      _notice('다른 장소 위주로 일정을 다시 짜고 있어요. 끝나면 알려드리고, 새 일정이 지금 일정을 대신합니다.');
    } catch (e) {
      _notice(e.toString());
    }
  }

  // =========================================================
  // 추천 교통패스
  // =========================================================

  /// 교통비·패스 비교: 아래에서 올라오는 판. 여행 전체 합계를 크게, 일자별 비교는 그 아래에
  void _showRecommendedPass() {
    final costs = _costs;
    final unknown = (costs?['unknownLegCount'] as num? ?? 0).toInt();
    final estimated = (costs?['estimatedLegCount'] as num? ?? 0).toInt();
    final total = costs?['totalFareYen'] ?? costs?['knownFareYen'];
    final withPass = costs?['knownOptimalFareYen'];
    final saving = total is num && withPass is num ? total - withPass : 0;
    final taxiFare = costs?['taxiFareYen'];
    final taxiLegs = (costs?['taxiLegCount'] as num? ?? 0).toInt();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * .85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '교통비 · 패스 비교',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (costs == null || unknown > 0 || total is! num)
                        Text(
                          _costText,
                          style: const TextStyle(
                            height: 1.5,
                            color: AppColors.textSecondary,
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '여행 전체 대중교통비 · ${days.length}일 합계 · 성인 1인',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _api.money.yen(total),
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (withPass is num && saving > 0) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '추천 패스를 쓰면 ${_api.money.yen(withPass)} · ${_api.money.yen(saving)} 절약',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                              if (taxiLegs > 0 && taxiFare is num && taxiFare > 0) ...[
                                const SizedBox(height: 10),
                                Text(
                                  '+ 택시 ${_api.money.yen(taxiFare)} · $taxiLegs개 구간',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const Text(
                                  '잇는 대중교통 자료가 없어 택시로 안내한 구간이에요. 차 한 대 요금(추정)이라 위 1인 금액과 따로 보여 드려요.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ],
                              if (estimated > 0) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '요금 자료가 없는 $estimated개 구간은 거리로 추정한 금액이 들어 있어요.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.confirmation_number_outlined,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              recommendedPass,
                              style: const TextStyle(
                                height: 1.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      PassDayComparison(costs: costs, formatText: shown),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('확인'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================
  // PDF
  // =========================================================

  String _buildPdfFileName(String title, {_PdfPart? part}) {
    final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();

    final fileTitle = safeTitle.isEmpty ? 'AI_여행_일정' : safeTitle;

    return part == null
        ? '${fileTitle}_일정.pdf'
        : '${fileTitle}_${part.fileLabel}_일정.pdf';
  }

  /// 31일이 넘는 긴 일정은 PDF 를 월별(날짜 미정이면 30일씩)로 나눠 받을 수 있다.
  /// 91일 일정 PDF 가 585쪽이라 한 파일로는 만들기·열기 모두 오래 걸렸다.
  List<_PdfPart> get _pdfParts {
    if (days.length <= 31) return const [];
    final start = DateTime.tryParse(_request?['startDate']?.toString() ?? '');
    final parts = <_PdfPart>[];
    if (start == null) {
      for (var from = 1; from <= days.length; from += 30) {
        final to = (from + 29).clamp(1, days.length);
        parts.add(_PdfPart('$from~$to일차', '${from}-$to일차', {
          for (var d = from; d <= to; d++) d,
        }));
      }
      return parts;
    }
    final byMonth = <String, Set<int>>{};
    final labels = <String, String>{};
    for (final day in days) {
      final date = DateUtils.dateOnly(start).add(Duration(days: day.dayNumber - 1));
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      byMonth.putIfAbsent(key, () => <int>{}).add(day.dayNumber);
      labels[key] = '${date.year}년 ${date.month}월';
    }
    for (final key in byMonth.keys.toList()..sort()) {
      final numbers = byMonth[key]!;
      final first = numbers.reduce((a, b) => a < b ? a : b);
      final last = numbers.reduce((a, b) => a > b ? a : b);
      parts.add(_PdfPart(
        '${labels[key]} ($first~$last일차)',
        labels[key]!.replaceAll(' ', ''),
        numbers,
      ));
    }
    return parts;
  }

  List<pw.Widget> _buildPdfItem(
    _ItineraryItem item, {
    String? detailKey,
    bool expanded = false,
  }) => itineraryPdfCard(
    title: item.title,
    time: item.time,
    category: item.category,
    number: item.mapNumber,
    information: item.displayDescription ?? '',
    movement: item.transportDescription,
    explanation: item.explanation ?? '',
    directionsUrl: item.directionsUrl,
    airportAccessUrl: item.airportAccessUrl,
    detailKey: detailKey,
    expanded: expanded,
  );

  Future<Uint8List> _generateSchedulePdf({_PdfPart? part}) async {
    final summary = widget.summary ?? ItinerarySummary.defaultGenerated();
    final regular = await PdfGoogleFonts.notoSansKRRegular();
    final bold = await PdfGoogleFonts.notoSansKRBold();
    final japanese = await PdfGoogleFonts.notoSansJPRegular();
    final passes = itineraryPdfPassRecommendations(_costs);
    final costs = <String, String>{};
    final transit =
        _costs?['knownOptimalFareYen'] ??
        _costs?['totalFareYen'] ??
        _response?['transitFareWithPassesYen'] ??
        _response?['transitFareYen'];
    if (transit is num) costs['대중교통비 (1인)'] = _api.money.yen(transit);
    final lodging = _response?['lodgingCostYen'];
    final adultCount = ((_response?['adults'] ?? _request?['adults']) as num?)
        ?.toInt();
    if (lodging is num && adultCount != null && adultCount > 0)
      costs['숙박비 (성인 1인당)'] = _api.money.yen(lodging / adultCount);
    final flight = _costs?['flightFareYen'];
    if ((_costs?['flightLegCount'] as num? ?? 0) > 0 && flight is num)
      costs['일본 국내선 (1인)'] = _api.money.yen(flight);
    final stays = <Map<String, String>>[
      for (final stay
          in (_response?['lodgings'] as List? ?? []).whereType<Map>())
        {
          'name': '${stay['name'] ?? ''}',
          'period':
              '${stay['checkInDay']}일차 ~ ${stay['checkOutDay']}일차 (${stay['nights']}박)',
          'price': stay['lowestNightPerRoomYen'] is num
              ? _api.money.yen(stay['lowestNightPerRoomYen'] as num)
              : '',
        },
    ];
    String airport(String city, String time) {
      final name = _request?[city]?.toString().trim() ?? '';
      return name.isEmpty
          ? ''
          : [
              name,
              _request?[time]?.toString() ?? '',
            ].where((s) => s.isNotEmpty).join(' · ');
    }

    return buildDonghwiSchedulePdf(
      regular: regular,
      bold: bold,
      japanese: japanese,
      title: part == null ? summary.title : '${summary.title} · ${part.label}',
      period:
          '${summary.duration} · ${DateTime.tryParse(_request?['startDate']?.toString() ?? '') == null ? '날짜 미지정' : summary.period}',
      information: {
        '도시': summary.region,
        '동행': _request?['companion']?.toString() ?? '',
        '테마': summary.theme,
        '이동 수단': _request?['transportation']?.toString() ?? '',
        '입국': airport('inCity', 'inTime'),
        '출국': airport('outCity', 'outTime'),
      },
      costs: costs,
      lodgings: stays,
      passes: [
        for (final pass in passes)
          shown(
            '${_passPeriod(pass)} · ¥${pass['savingYen'] ?? ((pass['regularFareYen'] as num) - (pass['passFareYen'] as num))} 절약',
          ),
        for (final day in itineraryPdfPassDays(_costs))
          shown(itineraryDailyCostText(day)),
      ],
      comment: shown(_response?['reason']?.toString() ?? ''),
      notes: [..._guidance.values.expand((v) => v)],
      days: [
        for (final day in days)
          if (part == null || part.days.contains(day.dayNumber))
          ItineraryPdfDay(
            number: day.dayNumber,
            date: day.dateLabel,
            guidance: dayGuidance(day),
            items: [
              for (var i = 0; i < day.items.length; i++)
                ..._buildPdfItem(
                  day.items[i],
                  detailKey: 'day-${day.dayNumber}-stop-$i',
                ),
            ],
            details: [
              for (var i = 0; i < day.items.length; i++)
                ..._buildPdfItem(
                  day.items[i],
                  detailKey: 'day-${day.dayNumber}-stop-$i',
                  expanded: true,
                ),
            ],
          ),
      ],
    );
  }

  void _showPdfActions() {
    if (!isSaved ||
        _isSaving ||
        _isProcessingPdf ||
        !_moneyReady ||
        _moneyLoading) {
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      isScrollControlled: true,
      builder: (sheetContext) {
        final parts = _pdfParts;
        _PdfPart? part;   // null = 전체
        return StatefulBuilder(
          builder: (sheetContext, setSheet) => SafeArea(
          child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '일정 PDF',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),

                const SizedBox(height: 6),

                Text(
                  '완성된 일정을 기기에 저장하거나 다른 앱으로 공유할 수 있습니다.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),

                // 긴 일정: 한 달씩 나눠 받기 (전체는 쪽수가 많아 오래 걸린다)
                if (parts.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    '받을 범위',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${days.length}일 일정이라 전체 PDF는 만드는 데 오래 걸려요. 한 달씩 나눠 받을 수 있어요.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        key: const ValueKey('pdf-part-all'),
                        label: Text('전체 (${days.length}일)'),
                        selected: part == null,
                        onSelected: (_) => setSheet(() => part = null),
                      ),
                      for (final (i, p) in parts.indexed)
                        ChoiceChip(
                          key: ValueKey('pdf-part-$i'),
                          label: Text(p.label),
                          selected: part == p,
                          onSelected: (_) => setSheet(() => part = p),
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 16),

                _PdfActionTile(
                  icon: Icons.download_rounded,
                  title: '기기에 저장',
                  description: 'PDF 파일을 Download/AI Travel Planner 폴더에 저장합니다.',
                  onTap: () {
                    Navigator.pop(sheetContext);

                    _saveSchedulePdf(part: part);
                  },
                ),

                const SizedBox(height: 8),

                _PdfActionTile(
                  icon: Icons.share_rounded,
                  title: '공유',
                  description: '메신저, 메일 등 다른 앱으로 PDF 파일을 공유합니다.',
                  onTap: () {
                    Navigator.pop(sheetContext);

                    _shareSchedulePdf(part: part);
                  },
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  Future<void> _saveSchedulePdf({_PdfPart? part}) async {
    if (!isSaved ||
        _isSaving ||
        _isProcessingPdf ||
        !_moneyReady ||
        _moneyLoading) {
      return;
    }

    setState(() {
      _isProcessingPdf = true;
    });

    try {
      final displaySummary =
          widget.summary ?? ItinerarySummary.defaultGenerated();

      final pdfBytes = await _generateSchedulePdf(part: part);

      final fileName = _buildPdfFileName(displaySummary.title, part: part);

      final result = await _fileSaver.saveBytes(
        bytes: pdfBytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        subDir: 'AI Travel Planner',
      );

      if (!mounted) return;

      if (result != null && result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF가 Download/AI Travel Planner 폴더에 저장되었습니다.'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF를 저장하지 못했습니다. 다시 시도해 주세요.')),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF를 저장하지 못했습니다. 다시 시도해 주세요.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingPdf = false;
        });
      }
    }
  }

  Future<void> _shareSchedulePdf({_PdfPart? part}) async {
    if (!isSaved ||
        _isSaving ||
        _isProcessingPdf ||
        !_moneyReady ||
        _moneyLoading) {
      return;
    }

    setState(() {
      _isProcessingPdf = true;
    });

    try {
      final displaySummary =
          widget.summary ?? ItinerarySummary.defaultGenerated();

      final pdfBytes = await _generateSchedulePdf(part: part);

      final fileName = _buildPdfFileName(displaySummary.title, part: part);

      await Printing.sharePdf(
        bytes: pdfBytes,
        filename: fileName,
        subject: '${displaySummary.title} 여행 일정',
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF를 생성하거나 공유하지 못했습니다. 다시 시도해 주세요.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingPdf = false;
        });
      }
    }
  }

  // =========================================================
  // 새 화면 조각 (일차 고르기 · 일차 요약 · 장소 상세 시트)
  // =========================================================

  final ScrollController _dayStripController = ScrollController();
  static const double _dayChipExtent = 104;

  String get _periodLabel {
    final start = DateTime.tryParse(_request?['startDate']?.toString() ?? '');
    final end = DateTime.tryParse(_request?['endDate']?.toString() ?? '');
    if (start == null || end == null) {
      return _request == null ? '' : '${days.length}일 · 날짜 미정';
    }
    final tail = start.year == end.year
        ? '${end.month}.${end.day}'
        : '${end.year}.${end.month}.${end.day}';
    return '${start.year}.${start.month}.${start.day} - $tail';
  }

  String _shortDate(_ItineraryDay day) {
    final parts = day.dateLabel.split('.');
    if (parts.length != 3) return '';
    final date = DateTime.tryParse(
      '${parts[0]}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}',
    );
    if (date == null) return '';
    const week = ['월', '화', '수', '목', '금', '토', '일'];
    return '${date.month}.${date.day}/${week[date.weekday - 1]}';
  }

  Widget _dayStrip() => SizedBox(
    key: const ValueKey('day-strip'),
    height: 44,
    child: ListView.builder(
      controller: _dayStripController,
      scrollDirection: Axis.horizontal,
      itemExtent: _dayChipExtent,
      itemCount: days.length,
      itemBuilder: (context, index) {
        final selected = index == selectedDayIndex;
        final date = _shortDate(days[index]);
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Material(
            color: selected ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: ValueKey('day-chip-$index'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _handleDayChanged(index),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? AppColors.navy : AppColors.border,
                  ),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${days[index].dayNumber}일차',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (date.isNotEmpty) TextSpan(text: '  $date'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  void _scrollDayStrip(int index) {
    if (!_dayStripController.hasClients) return;
    final position = _dayStripController.position;
    final target = (index * _dayChipExtent -
            (position.viewportDimension - _dayChipExtent) / 2)
        .clamp(0.0, position.maxScrollExtent);
    _dayStripController.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Widget _dayHeader(_ItineraryDay day) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        '${day.dayNumber}일차',
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
      const SizedBox(width: 8),
      if (_shortDate(day).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(
            _shortDate(day),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary,
            ),
          ),
        ),
      const Spacer(),
      if (days.length > 1) ...[
        // 일차 바로 가기: 눌러서 번호를 입력하면 그 일차로 이동 (긴 일정에서 넘기기 번거로움 해결)
        _DayJumpButton(
          key: const ValueKey('day-jump'),
          current: days.indexOf(day) + 1,
          total: days.length,
          onTap: _askDayJump,
        ),
        IconButton(
          key: const ValueKey('day-jump-info'),
          tooltip: '일차 바로 가기 안내',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: AppColors.textTertiary,
          icon: const Icon(Icons.info_outline_rounded),
          onPressed: _showDayJumpInfo,
        ),
      ],
    ],
  );

  /// 일차 번호를 입력받아 그 일차로 이동
  Future<void> _askDayJump() async {
    final controller = TextEditingController();
    String? error;
    final picked = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) {
          void submit() {
            final n = int.tryParse(controller.text.trim());
            if (n == null || n < 1 || n > days.length) {
              setDialog(() => error = '1~${days.length} 사이 숫자를 입력하세요.');
              return;
            }
            Navigator.pop(c, n);
          }

          return AlertDialog(
            title: const Text('몇 일차로 갈까요?'),
            content: TextField(
              key: const ValueKey('day-jump-input'),
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                hintText: '1 ~ ${days.length}',
                suffixText: '일차',
                errorText: error,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            actions: [
              AppDialogActions(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('취소'),
                  ),
                  FilledButton(onPressed: submit, child: const Text('이동')),
                ],
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (picked != null && mounted) _handleDayChanged(picked - 1);
  }

  void _showDayJumpInfo() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('일차 바로 가기'),
      content: Text(
        '오른쪽의 "${selectedDayIndex + 1}/${days.length}"를 누르고 일차 번호를 입력하면 그 날 일정으로 바로 넘어가요.\n예: 9를 입력하면 9일차로 이동합니다.',
        style: const TextStyle(height: 1.5),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('확인'),
        ),
      ],
    ),
  );

  /// 일차 요약 문장을 펼쳤는지 (기본은 한 줄)
  bool _summaryOpen = false;

  /// 일차 요약: 한 줄 설명(누르면 펼침) + 관광 시간·교통비·패스를 작은 칩으로
  Widget _daySummary(_ItineraryDay day) {
    final g = dayGuidance(day);
    Widget chip(IconData icon, String text, {VoidCallback? onTap, Key? key}) {
      final strong = onTap != null;
      return Material(
        key: key,
        color: strong ? AppColors.primarySoft : AppColors.divider,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: strong ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 230),
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: strong ? AppColors.primary : AppColors.textSecondary,
                    ),
                  ),
                ),
                if (strong)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final description = g['설명'];
    return Container(
      key: const ValueKey('day-summary'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (description != null)
            InkWell(
              onTap: () => setState(() => _summaryOpen = !_summaryOpen),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      description,
                      maxLines: _summaryOpen ? null : 1,
                      overflow: _summaryOpen ? null : TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    _summaryOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (g['관광 시간'] != null)
                chip(
                  Icons.schedule_rounded,
                  '관광 ${g['관광 시간']!.replaceFirst('총 ', '')}',
                ),
              if (g['교통비'] != null)
                chip(Icons.payments_outlined, '교통비 ${g['교통비']!}'),
              chip(
                Icons.confirmation_number_outlined,
                recommendedPass,
                key: const ValueKey('day-pass-row'),
                onTap: _showRecommendedPass,
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _canEdit(_ItineraryItem item) =>
      _planId != null && item.category != '공항' && !item.title.contains('공항');

  /// 카드를 누르면 아래에서 올라오는 장소 상세 (경로 → 체류·요금 → 영업시간 → 설명 → 주소 순)
  void _showPlaceSheet(_ItineraryDay day, int index) {
    if (index < 0 || index >= day.items.length) return;
    _selectItem(index);
    final item = day.items[index];
    final color = AppColors.forCategory(item.category);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .66,
        minChildSize: .35,
        maxChildSize: .94,
        builder: (context, controller) => ListView(
          key: const ValueKey('place-detail-sheet'),
          controller: controller,
          padding: EdgeInsets.fromLTRB(24, 0, 24, 28 + MediaQuery.viewPaddingOf(context).bottom),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: item.category,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (item.time.isNotEmpty)
                              TextSpan(text: '  ·  ${item.time}'),
                            if (item.mapNumber != null)
                              TextSpan(text: '  ·  지도 ${item.mapNumber}번'),
                          ],
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                PlacePhotoBuilder(
                  placeId: PlacePhotoBuilder.canShow(item.placeId)
                      ? item.placeId
                      : null,
                  title: item.title,
                  builder: (context, photo) => photo == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: photo,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ItineraryPlaceContent(
              key: ValueKey('sheet-content-${item.time}-${item.title}'),
              information: item.displayDescription ?? '',
              movement: item.transportDescription,
              explanation: item.explanation ?? '',
              directionsUrl: item.directionsUrl,
              airportAccessUrl: item.airportAccessUrl,
              expandVisitInfo: true,
            ),
            if (_canEdit(item)) ...[
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        key: const ValueKey('sheet-replace'),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _showEditRecommendations(day, item);
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('다른 장소 추천'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        key: const ValueKey('sheet-delete'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _deleteItem(day, item);
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('일정에서 빼기'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // =========================================================
  // 화면
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final displaySummary =
        widget.summary ??
        (_request != null && _response != null
            ? ItinerarySummary.fromBackend(_request!, _response!)
            : ItinerarySummary.defaultGenerated());
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) await _handleBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: LayoutBuilder(
          builder: (context, box) {
            final top = MediaQuery.paddingOf(context).top;
            // 지도 위를 덮는 것: 위 제목줄(떠 있는 흰 판)과 아래 일정 판(처음 높이 기준)
            final maxSheet = _sheetTop(box.maxHeight, top);
            // 아래 판은 지금 올라와 있는 높이만큼 (전체 경로 맞춤·장소 선택 때 그 위 빈 곳에 맞춘다).
            // 판을 거의 끝까지 올렸을 때도 지도 칸이 남도록 화면의 60%까지만 본다
            final chrome = EdgeInsets.only(
              top: top + 76 + (_showPinNavigation ? 54 : 0),
              bottom:
                  box.maxHeight *
                  _sheetSize.clamp(_sheetMin, maxSheet).clamp(_sheetMin, .6),
            );
            return Stack(
              children: [
                // ---------- 화면 전체 지도 ----------
                Positioned.fill(
                  child: _ItineraryMapCard(
                    fullBleed: true,
                    chrome: chrome,
                                        key: _dayMapKeys.putIfAbsent(
                                          currentDay.dayNumber,
                                          () => GlobalKey(),
                                        ),
                                        loadTiles: widget.loadMapTiles,
                                        pinsVisible: _showPinNavigation,
                                        onTogglePins: () => setState(
                                          () => _showPinNavigation =
                                              !_showPinNavigation,
                                        ),
                                        height: box.maxHeight,
                                        selectionRevision: _selectionRevision,
                                        selectedItemIndex: _selectedItemIndex,
                                        onItemSelected: (index) =>
                                            _selectItem(index, scroll: true),
                                        colors: {
                                          for (
                                            var i = 0;
                                            i < currentDay.items.length;
                                            i++
                                          )
                                            i: AppColors.forCategory(
                                              currentDay.items[i].category,
                                            ),
                                        },
                                        airportDirections: {
                                          for (
                                            var i = 0;
                                            i < currentDay.items.length;
                                            i++
                                          )
                                            i: currentDay
                                                .items[i]
                                                .airportAccessUrl,
                                        },
                                        directions: {
                                          for (final item in currentDay.items)
                                            if (item.mapNumber != null)
                                              currentDay.items.indexOf(item):
                                                  item.directionsUrl,
                                        },
                                        paths: currentDay.items
                                            .where(
                                              (i) => i.geometry.length >= 2,
                                            )
                                            .map(
                                              (i) => RouteMapPath(
                                                coordinates: i.geometry,
                                                source: i.geometrySource,
                                              ),
                                            )
                                            .toList(),
                                        initialTarget: _initialMapTarget,
                                        markers: _currentMarkers,
                                        onMapCreated: (controller) {
                                          _mapController = controller;

                                          _updateMapCamera();
                                        },
                                      ),
                ),

                // ---------- 위: 떠 있는 제목줄 ----------
                Positioned(
                  left: 10,
                  right: 10,
                  top: top + 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Material(
                        color: Colors.white,
                        elevation: 3,
                        shadowColor: Colors.black26,
                        borderRadius: BorderRadius.circular(18),
                        child:                 Padding(
                  key: const ValueKey('itinerary-title-toolbar'),
                  padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: '뒤로',
                        onPressed: _handleBack,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              displaySummary.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (_periodLabel.isNotEmpty)
                              Text(
                                _periodLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: isSaved
                            ? (_isSaving ? '저장 중…' : '자동 저장됨')
                            : '저장 전',
                        child: InkWell(
                          key: const ValueKey('itinerary-save-state'),
                          onTap: _saveSchedule,
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    isSaved
                                        ? Icons.cloud_done_outlined
                                        : Icons.cloud_off_outlined,
                                    size: 22,
                                    color: isSaved
                                        ? AppColors.success
                                        : AppColors.textTertiary,
                                  ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isSaved
                            ? 'PDF 저장 및 공유'
                            : '일정을 저장하면 사용할 수 있습니다.',
                        onPressed:
                            isSaved &&
                                !_isSaving &&
                                !_isProcessingPdf &&
                                _moneyReady &&
                                !_moneyLoading
                            ? _showPdfActions
                            : null,
                        icon: _isProcessingPdf
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.primary,
                                ),
                              )
                            : const Icon(Icons.ios_share_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('show-city-route'),
                        tooltip: '도시 경로 다시보기',
                        onPressed: _showCityRoute,
                        icon: const Icon(Icons.map_outlined),
                      ),
                      PopupMenuButton<String>(
                        key: const ValueKey('itinerary-more-menu'),
                        tooltip: '더보기',
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (value) {
                          if (value == 'pass') _showRecommendedPass();
                          if (value == 'regenerate') _regenerateSchedule();
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'pass',
                            child: Text('교통비·패스 비교'),
                          ),
                          PopupMenuItem(
                            value: 'regenerate',
                            enabled: !_isSaving,
                            child: const Text('일정 다시 추천'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                      ),
                      if (_showPinNavigation)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: _pinNavigation(),
                        ),
                    ],
                  ),
                ),

                // ---------- 아래: 끌어올리는 일정 판 ----------
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: _sheetDragging
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    height:
                        box.maxHeight * _sheetSize.clamp(_sheetMin, maxSheet),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .12),
                            blurRadius: 18,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        child: Column(
                          children: [
                            // 손잡이: 끌어서 판 높이를 바꾸고, 누르면 반 ↔ 크게
                            GestureDetector(
                              key: const ValueKey('itinerary-sheet-handle'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _toggleSheet(maxSheet),
                              onVerticalDragStart: (_) =>
                                  setState(() => _sheetDragging = true),
                              onVerticalDragUpdate: (d) => setState(
                                () => _sheetSize =
                                    (_sheetSize - d.delta.dy / box.maxHeight)
                                        .clamp(_sheetMin, maxSheet),
                              ),
                              onVerticalDragEnd: (d) => _snapSheet(
                                maxSheet,
                                d.primaryVelocity ?? 0,
                              ),
                              child: SizedBox(
                                height: 26,
                                width: double.infinity,
                                child: Center(
                                  child: Container(
                                    width: 40,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: AppColors.border,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                        child: NotificationListener<UserScrollNotification>(
                          key: _scrollViewportKey,
                          onNotification: _handleUserScroll,
                          child: CustomScrollView(
                            controller: _fallbackScroll,
                            key: const ValueKey('itinerary-day-scroll'),
                            slivers: [
                              if (!_moneyReady)
                                SliverToBoxAdapter(
                                  child:                 Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _moneyLoading
                              ? '금액을 원화로 환산하고 있습니다.'
                              : '원화 금액을 불러오지 못했습니다.',
                        ),
                      ),
                      if (!_moneyLoading)
                        TextButton(
                          onPressed: _loadMoney,
                          child: const Text('다시 불러오기'),
                        ),
                    ],
                  ),
                ),
                                ),
                      // 휴대폰 아래 시스템 버튼(홈·뒤로) 줄에 마지막 내용이 가리지 않게 그만큼 더 띄운다
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          24 + MediaQuery.viewPaddingOf(context).bottom,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 840),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  _dayStrip(),
                                  const SizedBox(height: 14),
                                  _dayHeader(currentDay),
                                  const SizedBox(height: 10),
                                  _daySummary(currentDay),
                                  if (_api.showAdminInformation &&
                                      _guidance.isNotEmpty)
                                    ExpansionTile(
                                      tilePadding: EdgeInsets.zero,
                                      expandedCrossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      title: const Text(
                                        '추가 안내',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      children: [
                                        for (final group in _guidance.entries)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF4F6F9),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  group.key,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                for (final message
                                                    in group.value)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          bottom: 5,
                                                        ),
                                                    child: Text(
                                                      message,
                                                      style: const TextStyle(
                                                        height: 1.5,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  const SizedBox(height: 18),

                                  // =================================================
                                  // 일정 목록: 번호 줄 + 간단한 카드. 카드를 누르면 상세 시트
                                  // 좌우로 밀면 다른 일차
                                  // =================================================
                                  GestureDetector(
                                    onHorizontalDragEnd: (details) {
                                      final velocity =
                                          details.primaryVelocity ?? 0;
                                      if (velocity.abs() < 150) return;
                                      final next =
                                          selectedDayIndex +
                                          (velocity < 0 ? 1 : -1);
                                      if (next >= 0 && next < days.length)
                                        _handleDayChanged(next);
                                    },
                                    child: Column(
                                      key: ValueKey(
                                        'timeline-$selectedDayIndex',
                                      ),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (currentDay.items.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.all(32),
                                            child: Text(
                                              '이 날의 일정이 없습니다.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        for (
                                          int index = 0;
                                          index < currentDay.items.length;
                                          index++
                                        )
                                          KeyedSubtree(
                                            key: _itemKey(index),
                                            child: _TimelineRow(
                                              key: ValueKey(
                                                'timeline-card-$selectedDayIndex-$index',
                                              ),
                                              item: currentDay.items[index],
                                              first: index == 0,
                                              last:
                                                  index ==
                                                  currentDay.items.length - 1,
                                              selected:
                                                  _selectedItemIndex == index,
                                              onTap: () => _showPlaceSheet(
                                                currentDay,
                                                index,
                                              ),
                                              onMoreTap: _canEdit(
                                                    currentDay.items[index],
                                                  )
                                                  ? () => _showItemMenu(
                                                      currentDay,
                                                      currentDay.items[index],
                                                    )
                                                  : null,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  _dayNavigation('bottom'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                            ],
                          ),
                        ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ===========================================================
// 지도 카드
// ===========================================================

class _ItineraryMapCard extends StatelessWidget {
  final Map<int, Uri?> directions;
  final Map<int, Color> colors;
  final Map<int, Uri?> airportDirections;
  final List<RouteMapPath> paths;
  final LatLng initialTarget;
  final Set<Marker> markers;
  final double height;
  final bool loadTiles;
  final bool pinsVisible;
  final VoidCallback? onTogglePins;
  final int? selectedItemIndex;
  final int selectionRevision;
  final ValueChanged<int>? onItemSelected;
  final ValueChanged<GoogleMapController> onMapCreated;

  /// 화면 전체에 깔 때: 둥근 테두리 없이, 위·아래를 덮는 요소 두께([chrome])만큼 안쪽에 맞춘다
  final bool fullBleed;
  final EdgeInsets chrome;

  const _ItineraryMapCard({
    super.key,
    this.fullBleed = false,
    this.chrome = EdgeInsets.zero,
    required this.directions,
    this.height = 240,
    this.loadTiles = true,
    this.pinsVisible = false,
    this.onTogglePins,
    this.selectedItemIndex,
    this.selectionRevision = 0,
    this.onItemSelected,
    this.airportDirections = const {},
    this.colors = const {},
    required this.initialTarget,
    required this.paths,
    required this.markers,
    required this.onMapCreated,
  });

  @override
  Widget build(BuildContext context) {
    final radius = fullBleed ? 0.0 : 24.0;
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: fullBleed ? null : Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            Positioned.fill(
              child: ItineraryRouteMap(
                chrome: chrome,
                loadTiles: loadTiles,
                paths: paths,
                selectionRevision: selectionRevision,
                selectedStopIndex: selectedItemIndex == null
                    ? null
                    : (markers.toList()..sort(
                            (a, b) =>
                                int.parse(
                                  a.markerId.value.split('_').last,
                                ).compareTo(
                                  int.parse(b.markerId.value.split('_').last),
                                ),
                          ))
                          .indexWhere(
                            (marker) =>
                                int.parse(
                                  marker.markerId.value.split('_').last,
                                ) ==
                                selectedItemIndex,
                          ),
                onStopSelected: onItemSelected == null
                    ? null
                    : (index) {
                        final sorted = markers.toList()
                          ..sort(
                            (a, b) =>
                                int.parse(
                                  a.markerId.value.split('_').last,
                                ).compareTo(
                                  int.parse(b.markerId.value.split('_').last),
                                ),
                          );
                        onItemSelected!(
                          int.parse(
                            sorted[index].markerId.value.split('_').last,
                          ),
                        );
                      },
                stops:
                    (markers.toList()..sort(
                          (a, b) => int.parse(a.markerId.value.split('_').last)
                              .compareTo(
                                int.parse(b.markerId.value.split('_').last),
                              ),
                        ))
                        .map(
                          (marker) => RouteMapStop(
                            airportAccessUrl:
                                airportDirections[int.parse(
                                  marker.markerId.value.split('_').last,
                                )],
                            directionsToHere:
                                directions[int.parse(
                                  marker.markerId.value.split('_').last,
                                )],
                            color:
                                colors[int.parse(
                                  marker.markerId.value.split('_').last,
                                )],
                            useProvidedDirections: true,
                            incomingDirections: true,
                            name: marker.infoWindow.title ?? '방문 장소',
                            detail: marker.infoWindow.snippet ?? '',
                            latitude: marker.position.latitude,
                            longitude: marker.position.longitude,
                          ),
                        )
                        .toList(),
              ),
            ),
            if (onTogglePins != null)
              Positioned(
                right: 10,
                bottom: 10 + chrome.bottom,
                child: IconButton.filled(
                  key: const ValueKey('toggle-map-places'),
                  tooltip: pinsVisible ? '장소 목록 접기' : '번호와 장소명 보기',
                  onPressed: onTogglePins,
                  icon: Icon(
                    pinsVisible
                        ? Icons.expand_less
                        : Icons.format_list_numbered,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================
// 일정 타임라인
// ===========================================================

class _TimelineRow extends StatelessWidget {
  final _ItineraryItem item;
  final VoidCallback onTap;
  final VoidCallback? onMoreTap;
  final bool selected, first, last;
  const _TimelineRow({
    super.key,
    required this.item,
    required this.onTap,
    this.onMoreTap,
    this.selected = false,
    this.first = false,
    this.last = false,
  });

  /// "이동: 도보 24분 → JR 철도 14분" 줄에서 앞부분만
  String get _move => item.transportDescription
      .split('\n')
      .map((s) => s.trim())
      .where((s) => s.startsWith('이동:'))
      .map((s) => s.replaceFirst(RegExp(r'^이동:\s*'), ''))
      .join(' · ');

  IconData get _moveIcon {
    final text = item.transportDescription;
    if (item.airborne) return Icons.flight_rounded;
    if (text.contains('택시') || text.contains('자동차'))
      return Icons.local_taxi_outlined;
    if (text.contains('철도') || text.contains('지하철') || text.contains('열차'))
      return Icons.train_outlined;
    if (text.contains('버스')) return Icons.directions_bus_outlined;
    if (text.contains('배') || text.contains('페리')) return Icons.directions_boat_outlined;
    return Icons.directions_walk_rounded;
  }

  String get _stay =>
      ItineraryPlaceContent.parseInformation(
        item.displayDescription ?? '',
      )['체류시간'] ??
      '';

  static const double _rail = 44;

  Widget _railLine({required bool visible}) => Expanded(
    child: Center(
      child: VerticalDivider(
        width: 2,
        thickness: 2,
        color: visible ? AppColors.border : Colors.transparent,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final color = AppColors.forCategory(item.category);
    final move = _move;
    final stay = _stay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first && move.isNotEmpty)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _rail,
                  child: Column(children: [_railLine(visible: true)]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 7, 0, 7),
                    child: Row(
                      children: [
                        Flexible(
                          child: Container(
                            key: const ValueKey('timeline-move'),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _moveIcon,
                                  size: 14,
                                  color: AppColors.textTertiary,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    move,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (!first)
          const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: _rail,
                child: Column(
                  children: [
                    _railLine(visible: !first),
                    if (item.mapNumber != null)
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: selected
                              ? Border.all(color: Colors.white, width: 2)
                              : null,
                          boxShadow: selected
                              ? [BoxShadow(color: color.withValues(alpha: .45), blurRadius: 8)]
                              : null,
                        ),
                        child: Text(
                          '${item.mapNumber}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    else
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: AppColors.move,
                          shape: BoxShape.circle,
                        ),
                      ),
                    _railLine(visible: !last),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Material(
                  color: selected ? AppColors.primarySoft : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: onTap,
                    onLongPress: onMoreTap,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 68),
                      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    height: 1.3,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      if (item.time.isNotEmpty)
                                        TextSpan(
                                          text: '${item.time}  ',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      TextSpan(
                                        text: item.category,
                                        style: TextStyle(
                                          color: color,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (stay.isNotEmpty)
                                        TextSpan(text: ' · $stay 머무름'),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // 리뷰 별 자리에 장소 사진 (누르면 크게)
                          PlacePhotoBuilder(
                            placeId: PlacePhotoBuilder.canShow(item.placeId)
                                ? item.placeId
                                : null,
                            title: item.title,
                            builder: (context, photo) => photo == null
                                ? const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.textTertiary,
                                  )
                                : Padding(
                                    padding: const EdgeInsets.only(left: 12),
                                    child: photo,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ===========================================================
// 대체 장소 추천 카드
// ===========================================================

class _PdfActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _PdfActionTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: AppColors.primary, size: 24),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 하단 메뉴 액션
// ===========================================================

class _BottomSheetAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _BottomSheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final itemColor = color ?? AppColors.textPrimary;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          child: Row(
            children: [
              Icon(icon, color: itemColor),

              const SizedBox(width: 14),

              Text(
                label,
                style: TextStyle(
                  color: itemColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================
// 일정 요약 데이터
// ===========================================================

class ItinerarySummary {
  factory ItinerarySummary.fromBackend(
    Map<String, dynamic> request,
    Map<String, dynamic> response,
  ) {
    final cities = (request['cities'] as List? ?? []).join(', ');
    final start =
        DateTime.tryParse(request['startDate']?.toString() ?? '') ??
        DateTime(1970);
    final end =
        DateTime.tryParse(request['endDate']?.toString() ?? '') ??
        start.add(Duration(days: (request['tripDays'] as num).toInt() - 1));
    return ItinerarySummary(
      title:
          request['title']?.toString() ??
          ((request['cities'] as List? ?? []).length > 1
              ? '${(request['cities'] as List).first} ~ ${(request['cities'] as List).last} 여행'
              : '$cities 여행'),
      region: cities,
      period: request['startDate'] == null
          ? '날짜 미정'
          : '${request['startDate']} ~ ${request['endDate']}',
      duration:
          '${end.difference(start).inDays}박 ${end.difference(start).inDays + 1}일',
      theme: (request['themes'] as List? ?? [])
          .map((t) => themeLabel('$t'))
          .join(' / '),
      status: '저장됨',
      isCompleted: false,
    );
  }

  final String title;
  final String region;
  final String period;
  final String duration;
  final String theme;
  final String status;
  final bool isCompleted;

  const ItinerarySummary({
    required this.title,
    required this.region,
    required this.period,
    required this.duration,
    required this.theme,
    required this.status,
    required this.isCompleted,
  });

  factory ItinerarySummary.defaultGenerated() {
    return const ItinerarySummary(
      title: '저장된 일정을 선택하세요',
      region: '',
      period: '',
      duration: '',
      theme: '',
      status: '저장 전',
      isCompleted: false,
    );
  }

  factory ItinerarySummary.fromExtra(Object? extra) {
    if (extra is! Map) {
      return ItinerarySummary.defaultGenerated();
    }

    return ItinerarySummary(
      title: extra['title']?.toString() ?? '도쿄 여행',
      region: extra['region']?.toString() ?? '도쿄',
      period: extra['period']?.toString() ?? '2026-07-02(목)',
      duration: extra['duration']?.toString() ?? '3박 4일',
      theme: extra['theme']?.toString() ?? '식도락 / 쇼핑 / 힐링',
      status: extra['status']?.toString() ?? '저장 전',
      isCompleted: extra['isCompleted'] == true,
    );
  }
}

// ===========================================================
// 날짜별 일정
// ===========================================================

class _ItineraryDay {
  final int dayNumber;
  final String dateLabel;
  final String overview;
  final List<_ItineraryItem> items;

  _ItineraryDay({
    required this.dayNumber,
    required this.dateLabel,
    this.overview = '',
    required this.items,
  });
}

// ===========================================================
// 개별 일정
//
// 지도 표시가 필요한 장소는 latitude / longitude를 가집니다.
// 삭제된 공백 일정은 좌표가 없으므로 지도에 표시되지 않습니다.
// ===========================================================

class _ItineraryItem {
  int? itineraryId;
  final bool walking;
  final bool driving;
  final bool airborne;
  final bool hasTransport;
  final List<List<double>> geometry;
  final String geometrySource;
  Uri? directionsUrl;
  final Uri? airportAccessUrl;
  final String time;
  final String title;
  String description;
  final String? displayDescription;
  final String? explanation;
  final String transportDescription;
  final String category;
  final String? placeId;
  final bool isEmpty = false;
  int? mapNumber;

  final double? latitude;
  final double? longitude;

  _ItineraryItem({
    this.itineraryId,
    this.airportAccessUrl,
    this.walking = false,
    this.driving = false,
    this.airborne = false,
    this.hasTransport = false,
    this.geometry = const [],
    this.geometrySource = "",
    required this.time,
    required this.title,
    required this.description,
    this.displayDescription,
    this.explanation,
    this.transportDescription = "",
    required this.category,
    this.placeId,
    this.latitude,
    this.longitude,
  });

  bool get hasLocation {
    return !isEmpty && validItineraryLocation(latitude, longitude);
  }

  LatLng? get position {
    if (!hasLocation) {
      return null;
    }

    return LatLng(latitude!, longitude!);
  }
}

// ===========================================================
// 대체 추천 장소
// ===========================================================

class _ItineraryMapHeader extends SliverPersistentHeaderDelegate {
  const _ItineraryMapHeader({required this.extent, required this.child});
  final double extent;
  final Widget child;
  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox.expand(child: child);
  @override
  bool shouldRebuild(covariant _ItineraryMapHeader oldDelegate) =>
      oldDelegate.extent != extent || oldDelegate.child != child;
}

/// "3/31 ▾" 처럼 눌러서 일차 번호를 입력할 수 있다는 것이 보이는 작은 버튼
class _DayJumpButton extends StatelessWidget {
  const _DayJumpButton({
    super.key,
    required this.current,
    required this.total,
    required this.onTap,
  });
  final int current, total;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
      side: const BorderSide(color: AppColors.border),
    ),
    child: InkWell(
      onTap: onTap,
      customBorder: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$current/$total',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.unfold_more_rounded,
              size: 16,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    ),
  );
}

/// 긴 일정 PDF 를 나눠 받을 때 한 부분 (예: 2026년 11월 1~28일차)
class _PdfPart {
  const _PdfPart(this.label, this.fileLabel, this.days);
  final String label;
  final String fileLabel;
  final Set<int> days;
}
