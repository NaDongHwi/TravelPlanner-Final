import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 최근에 본(누른) 여행 순서. 앞일수록 최근.
/// 홈의 여행 목록은 이 순서대로 "최근 본 여행"을 맨 위에 올리고,
/// 캘린더는 같은 날 여행이 겹치면 이 순서가 앞선 여행을 대표로 칠한다.
class TripRecency {
  TripRecency._();

  /// 예전 캘린더 "대표 여행" 저장 키를 그대로 써서 이미 고른 순서를 잃지 않는다
  static const _key = 'calendar_main_trip_priority_v1';
  static final ValueNotifier<List<int>> order = ValueNotifier<List<int>>(const []);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = (prefs.getStringList(_key) ?? const [])
          .map(int.tryParse)
          .whereType<int>()
          .toList();
      // 불러오는 사이에 이미 누른 여행이 있으면 그 순서를 앞에 둔다
      order.value = [
        ...order.value,
        ...ids.where((id) => !order.value.contains(id)),
      ];
    } catch (_) {}
  }

  /// 이 여행을 방금 봤다: 맨 앞으로 옮기고 기기에 저장
  static void touch(int id) {
    order.value = [id, ...order.value.where((e) => e != id)].take(50).toList();
    final value = order.value.map((e) => '$e').toList();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setStringList(_key, value))
        .catchError((Object _) => false);
  }

  /// 0이 가장 최근. 본 적 없으면 null
  static int? rank(int id) {
    final i = order.value.indexOf(id);
    return i < 0 ? null : i;
  }
}
