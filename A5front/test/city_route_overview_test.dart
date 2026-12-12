import 'package:flutter/material.dart';
import 'package:ai_travel_planner/features/schedule/widgets/itinerary_route_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_travel_planner/features/schedule/widgets/city_route_overview.dart';
import 'package:ai_travel_planner/features/schedule/pages/itinerary_result_page.dart';
import 'package:ai_travel_planner/core/network/planner_api.dart';

class CityApi extends PlannerApi {
  @override
  Future<String> getHotelCurrencyPreference() async => 'JPY';
  @override
  Future<Map<String, dynamic>> getExchangeRate() async => {'krwPerJpy': 8.5};
}

void main() {
  test(
    'generated day order wins, repeated adjacent cities collapse and return visits remain',
    () {
      final stops = itineraryCityStops(
        {
          'cities': ['도쿄', '가마쿠라'],
        },
        {
          'days': [
            {'day': 4, 'city': '도쿄'},
            {'day': 1, 'city': '가마쿠라'},
            {'day': 2, 'city': '가마쿠라'},
            {'day': 3, 'city': '요코하마'},
          ],
        },
      );
      expect(stops.map((s) => s.city), ['가마쿠라', '요코하마', '도쿄']);
      expect(stops.map((s) => s.day), [1, 3, 4]);
      // 연속 체류는 시작~끝 일차로 보인다
      expect(stops.map((s) => s.dayRange), ['1~2일차', '3일차', '4일차']);
      expect(routeOrderLabel([0, 2]), '1·3');
      expect(routeOrderLabel([0, 2, 4, 6, 8, 10, 12]), '1·3 외 5');
      expect(stops.every((s) => s.point != null), true);
      expect(
        itineraryCityStops({}, {
          'days': [
            {'day': 1, 'city': '도쿄'},
            {'day': 2, 'city': '요코하마'},
            {'day': 3, 'city': '도쿄'},
          ],
        }).length,
        3,
      );
    },
  );
  testWidgets(
    'first shows cities only, closes to itinerary and reopens from PDF neighbor',
    (t) async {
      // 처음 한 번만 자동으로 띄우는 기록(SharedPreferences)을 테스트용 빈 저장소로 둔다
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(393, 852);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: ItineraryResultPage(
            loadMapTiles: false,
            api: CityApi(),
            request: {
              'title': '가마쿠라 여행',
              'tripDays': 1,
              'cities': ['도쿄', '가마쿠라'],
            },
            response: {
              'planId': 1,
              'days': [
                {'day': 1, 'city': '가마쿠라'},
              ],
              'timeline': [
                {
                  'day': 1,
                  'time': '09:00',
                  'placeName': '첫 관광지',
                  'latitude': 35.32,
                  'longitude': 139.53,
                },
                {
                  'day': 1,
                  'time': '12:00',
                  'placeName': '다음 관광지',
                  'latitude': 35.34,
                  'longitude': 139.55,
                },
              ],
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('city-route-overview')), findsOneWidget);
      final overview = t.widget<CityRouteOverview>(
        find.byType(CityRouteOverview),
      );
      expect(overview.stops.map((s) => s.city), ['가마쿠라']);
      await t.tap(find.text('일정 보기'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('city-route-overview')), findsNothing);
      expect(t.widget<ItineraryRouteMap>(find.byType(ItineraryRouteMap)).selectionRevision, greaterThan(0));
      expect(find.byKey(const ValueKey('map-pin-button-2')), findsNothing);
      // 화면 개편 뒤로 지도는 늘 위에 보여서 '지도 고정' 버튼(toggle-fixed-map)이 없다
      await t.tap(find.byKey(const ValueKey('toggle-map-places')));
      await t.pumpAndSettle();
      final pin = find.byKey(const ValueKey('map-pin-button-2'));
      await t.tap(pin);
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(pin).selected, true);
      expect(find.byKey(const ValueKey('timeline-card-0-1')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('show-city-route')));
      await t.pumpAndSettle();
      expect(find.text('전체 도시 경로'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
