import 'package:flutter_test/flutter_test.dart';
import 'package:ai_travel_planner/core/state/itinerary_presentation.dart';

void main() {
  test('missing lodging prices say so instead of inventing an amount', () {
    final place = {'category': '숙소', 'placeName': 'Hotel'};
    for (final text in [
      itineraryPlaceInformation(place),
      itineraryPlaceInformation(place, admin: true),
    ]) {
      // 금액은 지어내지 않고, 요금을 못 찾았다는 사실은 숙박비 칸에 보인다
      expect(text, contains('숙박비: 요금 정보 없음'));
      expect(text, isNot(contains('¥')));
    }
  });
  test('verified lodging price keeps the simple lodging cost label', () {
    final text = itineraryPlaceInformation({
      'category': '숙소',
      'lowestNightPerRoomYen': 9800,
    });
    expect(text, contains('숙박비: ¥9800'));
    expect(text, isNot(contains('객실')));
  });
}
