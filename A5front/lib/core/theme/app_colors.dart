import 'package:flutter/material.dart';

/// 앱 전체 색. 이름은 그대로 두고 값만 대형 여행 앱처럼 깔끔한 톤으로 맞췄다.
class AppColors {
  static const primary = Color(0xFF3182F6);
  static const primaryDark = Color(0xFF1B64DA);
  static const primarySoft = Color(0xFFE8F3FF);
  static const background = Color(0xFFF4F6F8);
  static const surface = Color(0xFFFFFFFF);

  static const textPrimary = Color(0xFF191F28);
  // 회색 글씨가 흐려 잘 안 보인다는 의견이 있어 한 단계씩 진하게 (흰 바탕 대비 4.5:1 이상)
  static const textSecondary = Color(0xFF4E5968);
  static const textTertiary = Color(0xFF6B7684);

  static const border = Color(0xFFE5E8EB);
  static const divider = Color(0xFFF2F4F6);
  static const success = Color(0xFF03B26C);
  static const warning = Color(0xFFFFB331);
  static const error = Color(0xFFF04452);

  /// 포인트 색: 로그인 화면 노을에서 가져온 코랄. D-day·여행 중 같은 배지에만 쓴다
  static const accent = Color(0xFFFF7A59);
  static const accentSoft = Color(0xFFFFEEE8);

  /// 선택 표시 색: 로그인 화면 밤하늘 남색. 선택된 칩·탭은 모두 이 색
  static const navy = Color(0xFF1B2A4A);

  static const emergencyBackground = Color(0xFFFFF0F1);
  static const emergency = Color(0xFFF04452);

  /// 일정 종류별 번호 색 (관광 / 식사 / 숙소 / 이동)
  static const sight = Color(0xFF7B61FF);
  static const food = Color(0xFFFF8A3D);
  static const stay = Color(0xFF20C997);
  static const move = Color(0xFF8B95A1);

  /// 내 여행 캘린더·목록에서 여행마다 붙는 색
  /// 앱 기본 파랑과 겹치지 않는 색들 (캘린더 막대가 강조 표시로 헷갈리지 않게)
  static const tripPalette = [
    Color(0xFFFF7A59),
    Color(0xFF20C997),
    Color(0xFFB161F5),
    Color(0xFFFFB020),
    Color(0xFFEC5F9A),
    Color(0xFF00B8D9),
    Color(0xFF7C8B3A),
    Color(0xFF8E6CEF),
  ];

  static Color tripColor(int id) => tripPalette[id.abs() % tripPalette.length];

  /// 일정 종류 글자(식사·카페·숙소·공항…)로 번호 색을 고른다
  static Color forCategory(String category) {
    if (RegExp(r'식사|식음|식당|간식|카페|디저트').hasMatch(category)) return food;
    if (RegExp(r'숙소|숙박|호텔|료칸').hasMatch(category)) return stay;
    if (RegExp(r'공항|교통|이동|자유').hasMatch(category)) return move;
    return sight;
  }
}
