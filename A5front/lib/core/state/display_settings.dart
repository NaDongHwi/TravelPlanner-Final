import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 글씨 크기·굵기 설정 (마이페이지 "글씨 보기 설정").
/// 시력이 좋지 않은 분들을 위해 앱 전체 글씨를 키우거나 굵게 보여 준다. 이 기기에 저장한다.
class DisplaySettings {
  DisplaySettings._();

  static const scales = <double>[1.0, 1.15, 1.3];
  static const scaleNames = <String>['보통', '크게', '아주 크게'];

  static final ValueNotifier<({double scale, bool bold})> value =
      ValueNotifier((scale: 1.0, bold: false));

  static const _scaleKey = 'display_text_scale_v1', _boldKey = 'display_bold_v1';

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scale = prefs.getDouble(_scaleKey) ?? 1.0;
      value.value = (
        scale: scales.contains(scale) ? scale : 1.0,
        bold: prefs.getBool(_boldKey) ?? false,
      );
    } catch (_) {}
  }

  static void update({double? scale, bool? bold}) {
    value.value = (
      scale: scale ?? value.value.scale,
      bold: bold ?? value.value.bold,
    );
    final saved = value.value;
    SharedPreferences.getInstance()
        .then((prefs) async {
          await prefs.setDouble(_scaleKey, saved.scale);
          await prefs.setBool(_boldKey, saved.bold);
        })
        .catchError((Object _) {});
  }

  /// 앱 전체에 글씨 설정을 입힌다 (기기 자체 글씨 크기 설정에 곱한다. 화면이 깨지지 않게 최대 1.6배)
  static Widget apply(BuildContext context, Widget child) =>
      ValueListenableBuilder<({double scale, bool bold})>(
        valueListenable: value,
        builder: (context, prefs, _) {
          final media = MediaQuery.of(context);
          if (prefs.scale == 1.0 && !prefs.bold) return child;
          final system = media.textScaler.scale(100) / 100;
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(
                (system * prefs.scale).clamp(1.0, 1.6),
              ),
              boldText: media.boldText || prefs.bold,
            ),
            child: child,
          );
        },
      );
}
