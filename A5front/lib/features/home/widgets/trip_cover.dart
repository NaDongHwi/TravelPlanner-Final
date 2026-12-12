import 'package:flutter/material.dart';

import '../../../core/network/planner_api.dart';
import 'trip_summary.dart';

/// 내 여행 목록의 동그란 대표 사진. 첫 관광지의 구글 사진 위에 도시 이름을 얹는다.
/// 사진이 없으면 여행 색으로 칠한 원에 도시 이름만 보여 준다.
class TripCover extends StatefulWidget {
  const TripCover({super.key, required this.trip, this.size = 72, this.api});
  final TripSummary trip;
  final double size;
  final PlannerApi? api;

  @override
  State<TripCover> createState() => _TripCoverState();
}

class _TripCoverState extends State<TripCover> {
  String? _photo;
  String _author = '';
  bool _broken = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TripCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.coverPlaceId != widget.trip.coverPlaceId) {
      _photo = null;
      _broken = false;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.trip.coverPlaceId;
    if (id == null || id.isEmpty) return;
    final api = widget.api ?? PlannerApi.instance;
    final result = await api.getPlacePhoto(id);
    if (!mounted || id != widget.trip.coverPlaceId) return;
    final uri = result['available'] == true
        ? result['photoUri']?.toString()
        : null;
    if (uri != null && uri.startsWith('https://'))
      setState(() {
        _photo = uri;
        _author = result['author']?.toString().trim() ?? '';
      });
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final size = widget.size;
    final label = trip.cities.isEmpty
        ? trip.title
        : trip.cities.length == 1
        ? trip.cities.first
        : '${trip.cities.first} 외';
    final hasPhoto = _photo != null && !_broken;
    final circle = SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    trip.color,
                    Color.lerp(trip.color, Colors.black, .35)!,
                  ],
                ),
              ),
            ),
            if (hasPhoto)
              Image.network(
                _photo!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_broken) setState(() => _broken = true);
                  });
                  return const SizedBox.shrink();
                },
              ),
            if (hasPhoto) ColoredBox(color: Colors.black.withValues(alpha: .28)),
            // 사진 출처는 동그라미 아래쪽 안에 작게 (구글 사진은 출처 표시가 필요)
            if (hasPhoto)
              Positioned(
                left: size * .2,
                right: size * .2,
                bottom: size * .08,
                child: Text(
                  _author.isEmpty ? 'Google' : _author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: (size * .09).clamp(6.5, 9.0),
                    color: Colors.white70,
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: size * .1),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * .17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    shadows: const [
                      Shadow(color: Colors.black38, blurRadius: 6),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return circle;
  }
}

/// 여행 화면 맨 위에 까는 큰 대표 사진. 사진 위에 [child](제목 등)를 흰 글씨로 얹는다.
/// 사진이 없으면 여행 색 그라데이션만 보여 준다.
class TripHeroImage extends StatefulWidget {
  const TripHeroImage({
    super.key,
    required this.placeId,
    required this.color,
    required this.child,
    this.height = 260,
    this.api,
  });
  final String? placeId;
  final Color color;
  final Widget child;
  final double height;
  final PlannerApi? api;

  @override
  State<TripHeroImage> createState() => _TripHeroImageState();
}

class _TripHeroImageState extends State<TripHeroImage> {
  String? _photo;
  String _author = '';
  bool _broken = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.placeId;
    if (id == null || id.isEmpty) return;
    try {
      // 화면 폭 전체에 까는 사진이라 큰 사진을 받는다 (작은 사진은 흐릿하게 보임)
      final result = await (widget.api ?? PlannerApi.instance).getPlacePhoto(
        id,
        large: true,
      );
      if (!mounted) return;
      final uri = result['available'] == true
          ? result['photoUri']?.toString()
          : null;
      if (uri != null && uri.startsWith('https://'))
        setState(() {
          _photo = uri;
          _author = result['author']?.toString().trim() ?? '';
        });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _photo != null && !_broken;
    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  widget.color,
                  Color.lerp(widget.color, Colors.black, .45)!,
                ],
              ),
            ),
          ),
          if (hasPhoto)
            Image.network(
              _photo!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_broken) setState(() => _broken = true);
                });
                return const SizedBox.shrink();
              },
            ),
          // 위·아래를 어둡게 해서 흰 글씨와 뒤로가기 버튼이 잘 보이게
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .35, .6, 1],
                colors: [
                  Color(0x66000000),
                  Color(0x00000000),
                  Color(0x22000000),
                  Color(0xB3000000),
                ],
              ),
            ),
          ),
          Positioned(left: 20, right: 20, bottom: 18, child: widget.child),
          if (hasPhoto)
            Positioned(
              right: 10,
              top: MediaQuery.paddingOf(context).top + 14,
              child: Text(
                _author.isEmpty ? '사진: Google' : '사진: $_author',
                style: const TextStyle(fontSize: 10, color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }
}
