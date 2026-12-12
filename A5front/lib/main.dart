import 'core/widgets/weather_notifications.dart';
import 'core/state/trip_draft.dart';
import 'core/state/display_settings.dart';
import 'core/state/trip_recency.dart';
import 'core/network/planner_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/generation_notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TripDraft.instance.loadDefaults();
  // 마이페이지에서 고른 글씨 크기·굵기
  await DisplaySettings.load();
  // 최근에 만들거나 본 여행 순서 (홈·내 여행 목록 맨 위)
  await TripRecency.load();
  // 저장된 로그인 정보로 바로 로그인 상태를 만든다 (로그아웃 버튼을 누르기 전까지 유지)
  await PlannerApi.instance.restoreSession();
  await PlannerApi.instance.restoreWeatherSession();
  // 홈·최근 앱 버튼으로 나갔다 돌아왔을 때 화면을 새로 그리게 한다
  WidgetsBinding.instance.addObserver(_RedrawOnResume());
  runApp(const ProviderScope(child: AITravelPlannerApp()));
}

/// 일부 안드로이드 기기에서 최근 앱 화면으로 나갔다 돌아오면 Flutter 가 새 화면을 그리지 않아,
/// 안드로이드가 찍어 둔 어두운 화면(최근 앱 미리보기)이 그대로 남고 터치해도 바뀌지 않았다.
/// 돌아올 때 화면을 강제로 한 번 그리고, 창이 다 준비된 뒤를 위해 잠시 뒤 한 번 더 그린다.
class _RedrawOnResume with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final binding = WidgetsBinding.instance;
    binding.scheduleForcedFrame();
    for (final ms in const [150, 600]) {
      Future.delayed(Duration(milliseconds: ms), binding.scheduleForcedFrame);
    }
  }
}

class AITravelPlannerApp extends StatelessWidget {
  const AITravelPlannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Travel Planner',
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: appRouter,
      builder: (context, child) => DisplaySettings.apply(
        context,
        _PhoneWidthFrame(
          child: WeatherNotifications(
            child: GenerationNotifications(child: child!),
          ),
        ),
      ),
    );
  }
}

/// 태블릿을 가로로 눕혔을 때 모든 화면을 폰 너비로 가운데에 보여 준다.
/// 화면 안쪽 코드가 너비를 MediaQuery 로 재도 폰 너비로 보이도록 MediaQuery 도 함께 줄인다.
class _PhoneWidthFrame extends StatelessWidget {
  const _PhoneWidthFrame({required this.child});
  final Widget child;

  static const maxWidth = 720.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // 세로 화면(태블릿 세로 포함)은 화면 전체를 쓰고, 가로로 넓을 때만 가운데로 모은다
    final landscape = media.size.width > media.size.height;
    if (!landscape || media.size.width <= maxWidth) return child;
    return ColoredBox(
      color: const Color(0xFFE9ECEF),
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
