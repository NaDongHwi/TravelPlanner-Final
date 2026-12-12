import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/state/theme_labels.dart';

/// 일정 목록(GET /api/v1/plans) 한 줄을 화면에서 쓰기 쉽게 정리한 것
class TripSummary {
  TripSummary({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.tripDays,
    required this.cities,
    required this.themes,
    required this.savedTags,
    required this.coverPlaceId,
  });

  final int id;
  final String title;
  final DateTime? start, end;
  final int tripDays;
  final List<String> cities, themes;

  /// 사용자가 저장한 태그. 한 번도 고치지 않았으면 null (그때는 테마를 태그로 보여 준다)
  final List<String>? savedTags;
  final String? coverPlaceId;

  /// 앱에서 고를 수 있는 테마 (일정 만들기 테마 화면과 같은 목록)
  static const appThemes = [
    '식도락',
    '쇼핑',
    '관광',
    '힐링',
    '사진',
    '서브컬쳐',
    '문화',
    '자연',
    '야경',
    '온천',
    '액티비티',
    '카페',
  ];

  static TripSummary fromJson(Map<String, dynamic> json) {
    List<String> strings(Object? value) => value is List
        ? value
              .map((e) => e?.toString().trim() ?? '')
              .where((e) => e.isNotEmpty)
              .toList()
        : <String>[];
    final start = DateTime.tryParse(json['startDate']?.toString() ?? '');
    final end = DateTime.tryParse(json['endDate']?.toString() ?? '');
    final days =
        (json['tripDays'] as num?)?.toInt() ??
        (start != null && end != null ? end.difference(start).inDays + 1 : 1);
    return TripSummary(
      id: (json['id'] as num).toInt(),
      title: json['title']?.toString() ?? '여행',
      start: start == null ? null : DateUtils.dateOnly(start),
      end: end == null ? null : DateUtils.dateOnly(end),
      tripDays: days < 1 ? 1 : days,
      cities: strings(json['cities']),
      // 테마·태그는 화면 이름으로 (예: 맛집 → 식도락)
      themes: strings(json['themes']).map(themeLabel).toList(),
      savedTags: json['tags'] is List
          ? strings(json['tags']).map(themeLabel).toList()
          : null,
      coverPlaceId: json['coverPlaceId']?.toString(),
    );
  }

  List<String> get tags => savedTags ?? themes;
  bool get dated => start != null && end != null;
  Color get color => AppColors.tripColor(id);

  String get cityLabel {
    if (cities.isEmpty) return '';
    return cities.length == 1 ? cities.first : '${cities.length}개 도시';
  }

  String get durationLabel =>
      tripDays <= 1 ? '당일치기' : '${tripDays - 1}박 $tripDays일';

  /// 2025.12.28 - 1.1 처럼 (같은 해면 끝 날짜의 연도를 뺀다)
  String get dateLabel {
    if (!dated) return '$durationLabel · 날짜 미정';
    final s = start!, e = end!;
    final head = '${s.year}.${s.month}.${s.day}';
    if (s == e) return head;
    final tail = s.year == e.year && s.month == e.month
        ? '${e.day}'
        : s.year == e.year
        ? '${e.month}.${e.day}'
        : '${e.year}.${e.month}.${e.day}';
    return '$head - $tail';
  }

  bool covers(DateTime day) {
    if (!dated) return false;
    final d = DateUtils.dateOnly(day);
    return !d.isBefore(start!) && !d.isAfter(end!);
  }

  /// D-3 / 여행 중 / 지난 여행 / 날짜 미정
  String status(DateTime today) {
    if (!dated) return '날짜 미정';
    final t = DateUtils.dateOnly(today);
    if (t.isBefore(start!)) return 'D-${start!.difference(t).inDays}';
    if (t.isAfter(end!)) return '지난 여행';
    return '여행 중';
  }

  bool isPast(DateTime today) =>
      dated && DateUtils.dateOnly(today).isAfter(end!);
}
