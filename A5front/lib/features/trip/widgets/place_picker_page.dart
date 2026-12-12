import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/services/google_maps_loader.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/state/city_coordinates.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/theme/app_colors.dart';

/// 숙소·고정 일정 장소를 지도에서 고르는 화면.
/// 이름을 정확히 몰라도 된다:
///  - 검색어(예: "도톤보리 라멘")로 찾으면 구글 지도 후보가 지도와 목록에 나온다
///  - 지도를 누르면 그 자리 주변 장소가 목록에 나온다
/// 목록에서 "선택"을 누르면 그 장소(이름·주소·좌표·placeId)를 돌려준다.
Future<Map<String, dynamic>?> pickPlaceOnMap(
  BuildContext context, {
  String initialQuery = '',
  String title = '지도에서 장소 찾기',
}) {
  FocusScope.of(context).unfocus();
  return Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PlacePickerPage(initialQuery: initialQuery, title: title),
    ),
  );
}

class PlacePickerPage extends StatefulWidget {
  const PlacePickerPage({
    super.key,
    this.initialQuery = '',
    this.title = '지도에서 장소 찾기',
    this.api,
  });

  final String initialQuery;
  final String title;
  final PlannerApi? api;

  @override
  State<PlacePickerPage> createState() => _PlacePickerPageState();
}

class _PlacePickerPageState extends State<PlacePickerPage> {
  late final PlannerApi _api = widget.api ?? PlannerApi.instance;
  late final _query = TextEditingController(text: widget.initialQuery.trim());
  final _map = MapController();
  bool _mapReady = false;

  /// 구글 지도를 쓰는지 (null = 아직 확인 중). 못 쓰면 무료 지도(OpenStreetMap)
  bool? _google;

  /// 웹: 구글 지도 그림 주소 (없으면 무료 지도 그림)
  String? _tileUrl;
  gm.GoogleMapController? _gmap;
  /// 구글 지도의 카메라 중심(지도 칸 전체의 가운데)과 확대 정도
  late LatLng _center = _start;
  late double _zoom = _knowsCity ? 12 : 5;

  /// 지도 위에 겹친 아래 목록 판의 높이. 지도는 화면 끝까지 깔고,
  /// "가운데"는 목록 판을 뺀 보이는 칸의 가운데로 본다
  double _panel = 0;
  double _mapHeight = 0;

  /// 지도에서 찾는 범위 (서버도 같은 반경으로 찾는다)
  static const nearbyRadiusMeters = 400.0;

  List<Map<String, dynamic>> _results = [];
  int? _focused;
  LatLng? _tapped;
  bool _loading = false;
  String? _message;
  int _requestId = 0;

  /// 처음 지도 위치: 고른 여행 도시 중 좌표를 아는 첫 도시, 없으면 일본 가운데
  LatLng get _start {
    for (final city in TripDraft.instance.cities) {
      final p = cityCoordinates[city];
      if (p != null) return LatLng(p[0], p[1]);
    }
    return const LatLng(36.4, 136.8);
  }

  bool get _knowsCity =>
      TripDraft.instance.cities.any(cityCoordinates.containsKey);

  @override
  void initState() {
    super.initState();
    ensureGoogleMaps().then((ok) {
      if (mounted) setState(() => _google = ok);
    });
    googleTileUrl().then((url) {
      if (mounted && url != null) setState(() => _tileUrl = url);
    });
    if (_query.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _map.dispose();
    _gmap?.dispose();
    super.dispose();
  }

  LatLng _point(Map<String, dynamic> place) => LatLng(
    (place['latitude'] as num).toDouble(),
    (place['longitude'] as num).toDouble(),
  );

  bool _hasPoint(Map<String, dynamic> place) =>
      place['latitude'] is num && place['longitude'] is num;

  Future<void> _search() async {
    final text = _query.text.trim();
    if (text.isEmpty) {
      setState(() => _message = '찾을 장소를 입력하거나 지도를 눌러 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    final center = await _visibleCenter();
    if (!mounted) return;
    await _load(
      () => _api.searchPlaces(text, lat: center.latitude, lng: center.longitude),
      empty: "'$text'에 맞는 장소를 찾지 못했어요. 다른 이름으로 찾거나 지도를 눌러 보세요.",
      tapped: null,
    );
  }

  Future<void> _nearby(LatLng point) async {
    FocusScope.of(context).unfocus();
    await _load(
      () => _api.placesNear(point.latitude, point.longitude),
      empty: '누른 곳 근처에서 장소를 찾지 못했어요. 가게나 건물 위를 눌러 보세요.',
      tapped: point,
    );
  }

  Future<void> _load(
    Future<List<Map<String, dynamic>>> Function() fetch, {
    required String empty,
    required LatLng? tapped,
  }) async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _message = null;
      _tapped = tapped;
    });
    List<Map<String, dynamic>> found;
    String? error;
    try {
      found = (await fetch()).where(_hasPoint).toList();
    } catch (e) {
      found = const [];
      error = '장소를 불러오지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';
    }
    if (!mounted || id != _requestId) return;
    setState(() {
      _loading = false;
      _results = found;
      _focused = found.isEmpty ? null : 0;
      _message = error ?? (found.isEmpty ? empty : null);
    });
    _fitResults(tapped);
  }

  /// 이 확대 정도에서 화면 1칸(논리 픽셀)이 위도 몇 도인지
  double _latPerPx(double zoom, double lat) =>
      360 / (256 * math.pow(2, zoom)) * math.cos(lat * math.pi / 180);

  /// 지도 칸 전체의 가운데 → 목록 판 위로 보이는 칸의 가운데 (목록 판 높이의 절반만큼 위)
  LatLng _visibleFrom(LatLng center, double zoom) => LatLng(
    center.latitude + _panel / 2 * _latPerPx(zoom, center.latitude),
    center.longitude,
  );

  /// [point]를 보이는 칸 가운데에 두려면 카메라 중심을 어디에 둬야 하는지
  LatLng _cameraFor(LatLng point, double zoom) => LatLng(
    point.latitude - _panel / 2 * _latPerPx(zoom, point.latitude),
    point.longitude,
  );

  /// 지금 보이는 칸의 가운데 (+ 표시가 있는 곳). 구글 지도·무료 지도 공통
  LatLng get _currentCenter {
    if (_google == true) return _visibleFrom(_center, _zoom);
    if (!_mapReady) return _start;
    return _visibleFrom(_map.camera.center, _map.camera.zoom);
  }

  bool get _ready => _google == true ? _gmap != null : _mapReady;

  /// 지금 화면에 보이는 지도의 가운데. 구글 지도는 실제로 보이는 범위를 물어 가운데를 구한다
  /// (웹에서는 카메라 이동 알림이 늦거나 빠질 때가 있어 저장해 둔 값만 믿으면 어긋났다)
  Future<LatLng> _visibleCenter() async {
    final map = _gmap;
    if (_google == true && map != null) {
      try {
        final r = await map.getVisibleRegion();
        return LatLng(
          (r.northeast.latitude + r.southwest.latitude) / 2,
          (r.northeast.longitude + r.southwest.longitude) / 2,
        );
      } catch (_) {}
    }
    return _currentCenter;
  }

  Future<void> _nearbyCenter() async => _nearby(await _visibleCenter());

  gm.LatLng _g(LatLng p) => gm.LatLng(p.latitude, p.longitude);

  void _moveTo(LatLng point, double zoom) {
    final camera = _cameraFor(point, zoom);
    if (_google == true) {
      _gmap?.animateCamera(gm.CameraUpdate.newLatLngZoom(_g(camera), zoom));
    } else {
      _map.move(camera, zoom);
    }
  }

  double get _currentZoom =>
      _google == true ? _zoom : (_mapReady ? _map.camera.zoom : 12);

  /// 찾은 장소가 모두 보이게 지도를 맞춘다
  void _fitResults(LatLng? tapped) {
    if (!_ready) return;
    final points = [
      ..._results.map(_point),
      if (tapped != null) tapped,
    ];
    if (points.isEmpty) return;
    final distinct = points.map((p) => '${p.latitude},${p.longitude}').toSet();
    if (distinct.length == 1) {
      _moveTo(points.first, 16);
      return;
    }
    if (_google == true) {
      double s = 90, w = 180, n = -90, e = -180;
      for (final p in points) {
        if (p.latitude < s) s = p.latitude;
        if (p.latitude > n) n = p.latitude;
        if (p.longitude < w) w = p.longitude;
        if (p.longitude > e) e = p.longitude;
      }
      // 아래 목록 판에 가리지 않게, 판 높이만큼 남쪽으로 범위를 늘려서 맞춘다
      final visible = math.max(120.0, _mapHeight - _panel - 112);
      final extra = (n - s) * _panel / visible;
      _gmap?.animateCamera(
        gm.CameraUpdate.newLatLngBounds(
          gm.LatLngBounds(
            southwest: gm.LatLng(s - extra, w),
            northeast: gm.LatLng(n, e),
          ),
          56,
        ),
      );
      return;
    }
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: EdgeInsets.fromLTRB(48, 64, 48, 48 + _panel),
        maxZoom: 17,
      ),
    );
  }

  void _focus(int index) {
    setState(() => _focused = index);
    if (_ready) {
      _moveTo(_point(_results[index]), _currentZoom < 15 ? 16 : _currentZoom);
      if (_google == true) {
        _gmap?.showMarkerInfoWindow(gm.MarkerId('place-$index'));
      }
    }
  }

  void _choose(Map<String, dynamic> place) {
    Navigator.of(context).pop(<String, dynamic>{...place, 'found': true});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        // 지도와 목록을 겹치지 않고 위아래로 나눈다.
        // (웹에서 구글 지도 위에 목록을 겹치면 목록 글자·버튼이 그려지지 않았다)
        child: LayoutBuilder(
          builder: (context, box) {
            final listHeight = (box.maxHeight * .38).clamp(170.0, 340.0);
            return Column(
              children: [
                _searchBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, mapBox) {
                      _mapHeight = mapBox.maxHeight;
                      _panel = 0;
                      return _mapView();
                    },
                  ),
                ),
                Container(
                  height: listHeight,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: _resultList(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _searchBar() => Container(
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('place-picker-query'),
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: '예: 도톤보리 라멘, 하카타역 호텔',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const ValueKey('place-picker-search'),
          onPressed: _loading ? null : _search,
          style: FilledButton.styleFrom(
            minimumSize: const Size(64, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('검색', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );

  Widget _mapView() => Stack(
    children: [
      if (_google == null)
        const ColoredBox(color: AppColors.background, child: SizedBox.expand())
      else if (_google == true)
        _googleMap()
      else
        _osmMap(),
      // 지도 가운데 표시 (목록 판 위로 보이는 칸의 가운데): 원하는 곳을 맞추고 아래 버튼을 누른다
      Positioned(
        left: 0,
        right: 0,
        top: (_mapHeight - _panel) / 2 - 18,
        child: const IgnorePointer(
          child: Center(
            child: Icon(
              Icons.add_circle_outline_rounded,
              size: 36,
              color: AppColors.navy,
              shadows: [Shadow(color: Colors.white, blurRadius: 4)],
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: _panel + 14,
        child: Center(
          child: PointerInterceptor(
            child: FilledButton.icon(
            key: const ValueKey('place-picker-here'),
            onPressed: _loading ? null : _nearbyCenter,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text(
              '지도 가운데 근처 장소 찾기',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              backgroundColor: AppColors.navy,
              elevation: 3,
              shape: const StadiumBorder(),
            ),
          ),
          ),
        ),
      ),
      if (_loading)
        Positioned(
          left: 0,
          right: 0,
          bottom: _panel,
          child: const LinearProgressIndicator(minHeight: 3),
        ),
      if (_google == false)
        Positioned(
          left: 6,
          bottom: _panel + 4,
          child: ColoredBox(
            color: Colors.white70,
            child: Text(
              _tileUrl != null
                  ? 'Google · 지도 데이터 ©${DateTime.now().year} Google'
                  : '© OpenStreetMap contributors · 장소 정보 Google',
              style: const TextStyle(fontSize: 9),
            ),
          ),
        ),
    ],
  );

  /// 앱이 직접 그리는 지도. 웹은 구글 지도 그림, 키가 없으면 무료 지도(OpenStreetMap) 그림
  Widget _osmMap() =>
FlutterMap(
    mapController: _map,
    options: MapOptions(
      initialCenter: _cameraFor(_start, _knowsCity ? 12 : 5),
      initialZoom: _knowsCity ? 12 : 5,
      maxZoom: 20,
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
      onMapReady: () {
        _mapReady = true;
        _fitResults(_tapped);
      },
      onTap: (_, point) => _nearby(point),
    ),
    children: [
      TileLayer(
        key: ValueKey(_tileUrl ?? 'osm'),
        urlTemplate:
            _tileUrl ?? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        maxNativeZoom: _tileUrl != null ? 22 : 19,
        userAgentPackageName: 'com.aiplanner.ai_travel_planner',
      ),
      MarkerLayer(
        markers: [
          if (_tapped != null)
            Marker(
              point: _tapped!,
              width: 22,
              height: 22,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.textPrimary.withValues(alpha: .25),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.textPrimary, width: 2),
                ),
              ),
            ),
          for (final (i, place) in _results.indexed)
            Marker(
              point: _point(place),
              width: 34,
              height: 40,
              alignment: Alignment.topCenter,
              child: GestureDetector(
                onTap: () => _focus(i),
                child: _Pin(number: i + 1, active: i == _focused),
              ),
            ),
        ],
      ),
    ],
  );

  /// 구글 지도: 가게·호텔 아이콘이 그대로 보이고, 빈 곳을 누르면 그 자리 주변 장소를 찾는다
  Widget _googleMap() => gm.GoogleMap(
    initialCameraPosition: gm.CameraPosition(
      target: _g(_cameraFor(_start, _zoom)),
      zoom: _zoom,
    ),
    onMapCreated: (controller) {
      _gmap = controller;
      _fitResults(_tapped);
    },
    onCameraMove: (position) {
      _center = LatLng(position.target.latitude, position.target.longitude);
      _zoom = position.zoom;
    },
    onTap: (p) => _nearby(LatLng(p.latitude, p.longitude)),
    myLocationButtonEnabled: false,
    mapToolbarEnabled: false,
    zoomControlsEnabled: false,
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
    markers: {
      for (final (i, place) in _results.indexed)
        gm.Marker(
          markerId: gm.MarkerId('place-$i'),
          position: _g(_point(place)),
          icon: gm.BitmapDescriptor.defaultMarkerWithHue(
            i == _focused
                ? gm.BitmapDescriptor.hueRed
                : gm.BitmapDescriptor.hueAzure,
          ),
          infoWindow: gm.InfoWindow(
            title: '${i + 1}. ${place['name'] ?? ''}',
            snippet: '아래 목록에서 "선택"을 누르세요',
          ),
          onTap: () => _focus(i),
        ),
    },
    circles: {
      if (_tapped != null)
        gm.Circle(
          circleId: const gm.CircleId('tapped'),
          center: _g(_tapped!),
          radius: nearbyRadiusMeters,
          strokeWidth: 2,
          strokeColor: AppColors.navy,
          fillColor: AppColors.navy.withValues(alpha: .12),
        ),
    },
  );

  Widget _resultList() {
    if (_results.isEmpty) {
      return Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.all(20),
        alignment: Alignment.center,
        child: Text(
          _loading
              ? '장소를 찾는 중이에요…'
              : _message ?? '위에서 장소를 검색하거나 지도를 눌러 주세요.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }
    return Container(
      color: Colors.white,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: _results.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 60),
        itemBuilder: (context, i) {
          final place = _results[i];
          final active = i == _focused;
          return Material(
            color: active ? AppColors.primarySoft : Colors.transparent,
            child: InkWell(
              key: ValueKey('place-picker-result-$i'),
              onTap: () => _focus(i),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(
                  children: [
                    _Pin(number: i + 1, active: active),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            place['name']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if ((place['address']?.toString() ?? '').isNotEmpty)
                            Text(
                              place['address'].toString(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: ValueKey('place-picker-choose-$i'),
                      onPressed: () => _choose(place),
                      // 앱 공통 버튼은 가로 폭을 화면 끝까지 늘리게 되어 있어서(minimumSize 가로 무한),
                      // 한 줄(Row) 안에 넣으면 그 줄이 통째로 그려지지 않았다. 여기서는 크기를 따로 준다
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 40),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text(
                        '선택',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.number, required this.active});
  final int number;
  final bool active;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    height: 40,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        Icon(
          Icons.location_on,
          size: 38,
          color: active ? AppColors.error : AppColors.primary,
          shadows: const [Shadow(color: Colors.white, blurRadius: 3)],
        ),
        Positioned(
          top: 7,
          child: Text(
            '$number',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    ),
  );
}
