package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.service.PlanService.SimulatedItinerary;
import com.travel.planner.service.PlanService.SimulatedItinerary.Type;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;

class MealSlotReuseTest {
    static final LocalDate DAY1 = LocalDate.of(2026, 7, 2);

    /** 1일차 점심은 그 식당, 2일차 점심 자리는 비어 있고 주변 식당은 그 한 곳뿐인 일정 */
    private static PlanService.TripPlan plan(com.travel.planner.entity.Place shrine, com.travel.planner.entity.Place museum, com.travel.planner.entity.Place ramen) {
        var plan = new PlanService.TripPlan();
        var day1 = new PlanService.DayPlan(1, DAY1, "오사카");
        day1.getItems().add(new SimulatedItinerary(Type.VISIT, shrine, null, 10 * 60, 11 * 60 + 30, 0, shrine.getLatitude(), shrine.getLongitude()));
        day1.getItems().add(new SimulatedItinerary(Type.VISIT, ramen, null, 12 * 60, 13 * 60, 10, ramen.getLatitude(), ramen.getLongitude()));
        var day2 = new PlanService.DayPlan(2, DAY1.plusDays(1), "오사카");
        day2.getItems().add(new SimulatedItinerary(Type.VISIT, museum, null, 10 * 60, 12 * 60, 0, museum.getLatitude(), museum.getLongitude()));
        day2.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심", 12 * 60 + 15, 13 * 60 + 15, 0, museum.getLatitude(), museum.getLongitude()));
        day2.getItems().add(new SimulatedItinerary(Type.VISIT, shrine, null, 15 * 60, 16 * 60, 30, shrine.getLatitude(), shrine.getLongitude()));
        plan.getDays().add(day1);
        plan.getDays().add(day2);
        return plan;
    }

    private static PlanService.TripInput input(List<com.travel.planner.entity.Place> places) {
        var input = new PlanService.TripInput();
        var request = new PlanRequest();
        request.setTransportation("대중교통");
        input.request = request;
        input.candidates = new ArrayList<>(places);
        return input;
    }

    @Test
    void emptyLunchUsesARestaurantFromAnotherDayRatherThanFailing() {
        var shrine = TestPlaces.place("s", "신사", "오사카", 34.700, 135.500, "관광지", "관광", TestPlaces.H_24);
        var museum = TestPlaces.place("m", "박물관", "오사카", 34.705, 135.505, "관광지", "문화", TestPlaces.H_9_17);
        var ramen = TestPlaces.place("r", "라멘집", "오사카", 34.702, 135.502, "식음", "맛집", TestPlaces.H_RESTAURANT);
        var plan = plan(shrine, museum, ramen);
        new MealCandidateRecovery(null, null).fillExistingSlots(input(List.of(shrine, museum, ramen)), plan);
        var lunch = plan.getDays().get(1).getItems().get(1);
        assertEquals(Type.VISIT, lunch.getType());
        assertNotNull(lunch.getPlace());
        assertEquals("라멘집", lunch.getPlace().getName());
    }

    @Test
    void theSameRestaurantIsNeverUsedTwiceOnOneDay() {
        var shrine = TestPlaces.place("s", "신사", "오사카", 34.700, 135.500, "관광지", "관광", TestPlaces.H_24);
        var museum = TestPlaces.place("m", "박물관", "오사카", 34.705, 135.505, "관광지", "문화", TestPlaces.H_9_17);
        var ramen = TestPlaces.place("r", "라멘집", "오사카", 34.702, 135.502, "식음", "맛집", TestPlaces.H_RESTAURANT);
        var plan = plan(shrine, museum, ramen);
        // 2일차에도 이미 그 라멘집을 들렀다면 점심 자리에 다시 넣지 않는다
        plan.getDays().get(1).getItems().add(new SimulatedItinerary(Type.VISIT, ramen, null, 17 * 60, 18 * 60, 10, ramen.getLatitude(), ramen.getLongitude()));
        new MealCandidateRecovery(null, null).fillExistingSlots(input(List.of(shrine, museum, ramen)), plan);
        assertNull(plan.getDays().get(1).getItems().get(1).getPlace());
    }

    @Test
    void lunchOnTheWayFromTheAirportCanUseARestaurantNearTheNextStop() {
        // 신치토세 공항 도착 → 오타루 운하. 공항 근처엔 식당 후보가 없고, 오타루 쪽에만 있다.
        var airport = TestPlaces.place("a", "신치토세 공항", "삿포로", 42.7752, 141.6923, "관광지", "관광", TestPlaces.H_24);
        var canal = TestPlaces.place("c", "오타루 운하", "오타루", 43.1985, 140.9945, "관광지", "관광", TestPlaces.H_24);
        var sushi = TestPlaces.place("r", "오타루 초밥집", "오타루", 43.1970, 140.9940, "식음", "맛집", TestPlaces.H_RESTAURANT);
        var plan = new PlanService.TripPlan();
        var day1 = new PlanService.DayPlan(1, DAY1, "오타루");
        day1.getItems().add(new SimulatedItinerary(Type.VISIT, airport, null, 11 * 60, 12 * 60, 0, airport.getLatitude(), airport.getLongitude()));
        day1.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심", 12 * 60 + 30, 13 * 60 + 30, 0, airport.getLatitude(), airport.getLongitude()));
        day1.getItems().add(new SimulatedItinerary(Type.VISIT, canal, null, 15 * 60 + 30, 17 * 60, 90, canal.getLatitude(), canal.getLongitude()));
        plan.getDays().add(day1);
        new MealCandidateRecovery(null, null).fillExistingSlots(input(List.of(airport, canal, sushi)), plan);
        var lunch = plan.getDays().get(0).getItems().get(1);
        assertNotNull(lunch.getPlace());
        assertEquals("오타루 초밥집", lunch.getPlace().getName());
    }

    @Test
    void restaurantWithoutOpeningHoursIsTheLastResortNotAFailure() {
        // 주변 식당이 영업시간 정보가 없는 한 곳뿐이면, 일정 전체를 실패시키지 않고 보통 식당 시간으로 보고 넣는다
        var shrine = TestPlaces.place("s", "신사", "오사카", 34.700, 135.500, "관광지", "관광", TestPlaces.H_24);
        var museum = TestPlaces.place("m", "박물관", "오사카", 34.705, 135.505, "관광지", "문화", TestPlaces.H_9_17);
        var udon = TestPlaces.place("u", "우동집", "오사카", 34.704, 135.504, "식음", "맛집", null);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "오사카");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, museum, null, 10 * 60, 11 * 60 + 30, 0, museum.getLatitude(), museum.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심", 11 * 60 + 40, 12 * 60 + 40, 0, museum.getLatitude(), museum.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.VISIT, shrine, null, 14 * 60, 15 * 60, 20, shrine.getLatitude(), shrine.getLongitude()));
        plan.getDays().add(day);
        new MealCandidateRecovery(null, null).fillExistingSlots(input(List.of(shrine, museum, udon)), plan);
        var lunch = plan.getDays().get(0).getItems().get(1);
        assertEquals(Type.VISIT, lunch.getType());
        assertEquals("우동집", lunch.getPlace().getName());
        assertEquals(true, lunch.getStartMin() >= 11 * 60, "보통 식당 시간(11시~) 안에서");
    }

    @Test
    void lunchBetweenTwoCitiesBecomesAMealOnTheMoveInsteadOfFailing() {
        // 오사카 숙소에서 나와 히로시마로 옮기는 날: 앞뒤가 300km 떨어져 어느 쪽 식당도 시간이 안 맞는 점심 자리
        var hotel = TestPlaces.place("h", "오사카 호텔", "오사카", 34.700, 135.500, "숙소", null, TestPlaces.H_24);
        var dome = TestPlaces.place("d", "원폭 돔", "히로시마", 34.395, 132.453, "관광지", "문화", TestPlaces.H_24);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "히로시마");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, hotel, null, 9 * 60, 9 * 60, 0, hotel.getLatitude(), hotel.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심 식사 (주변 자유 식사)", 11 * 60 + 35, 12 * 60 + 35, 0, hotel.getLatitude(), hotel.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.VISIT, dome, null, 13 * 60, 14 * 60, 150, dome.getLatitude(), dome.getLongitude()));
        plan.getDays().add(day);
        assertEquals(true, MealCandidateRecovery.missing(day.getItems().get(1)));
        MealCandidateRecovery.markMealsOnTheMove(plan);
        var lunch = day.getItems().get(1);
        assertEquals(false, MealCandidateRecovery.missing(lunch), "이동 중 식사는 빈자리로 세지 않는다");
        assertEquals("점심 이동 중 식사 (역 도시락·역 안 식당)", lunch.getTitle());
    }

    @Test
    void lunchInsideOneCityStaysMissing() {
        var shrine = TestPlaces.place("s", "신사", "오사카", 34.700, 135.500, "관광지", "관광", TestPlaces.H_24);
        var museum = TestPlaces.place("m", "박물관", "오사카", 34.705, 135.505, "관광지", "문화", TestPlaces.H_9_17);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "오사카");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, museum, null, 10 * 60, 11 * 60 + 30, 0, museum.getLatitude(), museum.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심 식사 (주변 자유 식사)", 11 * 60 + 40, 12 * 60 + 40, 0, museum.getLatitude(), museum.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.VISIT, shrine, null, 14 * 60, 15 * 60, 20, shrine.getLatitude(), shrine.getLongitude()));
        plan.getDays().add(day);
        MealCandidateRecovery.markMealsOnTheMove(plan);
        assertEquals(true, MealCandidateRecovery.missing(day.getItems().get(1)), "같은 도시 안에서는 식당을 찾아야 한다");
    }

    @Test
    void cafeServesLunchWhenNoRestaurantFits() {
        var deck1 = TestPlaces.place("o1", "전망관", "이마바리", 34.120, 133.000, "관광지", "관광", TestPlaces.H_24);
        var deck2 = TestPlaces.place("o2", "전망대", "이마바리", 34.121, 133.001, "관광지", "관광", TestPlaces.H_24);
        var cafe = TestPlaces.place("c", "전망 카페", "이마바리", 34.1205, 133.0005, "식음", "카페", TestPlaces.H_RESTAURANT);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "이마바리");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, deck1, null, 10 * 60, 11 * 60 + 20, 0, deck1.getLatitude(), deck1.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심 식사 (주변 자유 식사)", 11 * 60 + 35, 12 * 60 + 35, 0, deck1.getLatitude(), deck1.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.VISIT, deck2, null, 12 * 60 + 40, 13 * 60 + 30, 5, deck2.getLatitude(), deck2.getLongitude()));
        plan.getDays().add(day);
        new MealCandidateRecovery(null, null).fillExistingSlots(input(List.of(deck1, deck2, cafe)), plan);
        assertEquals("전망 카페", day.getItems().get(1).getPlace().getName());
    }

    @Test
    void remoteLunchWithNoReachableFoodBecomesALightMeal() {
        // 전망대 두 곳 사이 80분, 가장 가까운 식당이 6km 밖이라 다녀오면 먹을 시간이 없다
        var deck1 = TestPlaces.place("o1", "전망관", "이마바리", 34.120, 133.000, "관광지", "관광", TestPlaces.H_24);
        var deck2 = TestPlaces.place("o2", "전망대", "이마바리", 34.121, 133.001, "관광지", "관광", TestPlaces.H_24);
        var far = TestPlaces.place("r", "시내 식당", "이마바리", 34.170, 133.020, "식음", "맛집", TestPlaces.H_RESTAURANT);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "이마바리");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, deck1, null, 10 * 60, 11 * 60 + 20, 0, deck1.getLatitude(), deck1.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "점심 식사 (주변 자유 식사)", 11 * 60 + 35, 12 * 60 + 35, 0, deck1.getLatitude(), deck1.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.VISIT, deck2, null, 12 * 60 + 40, 13 * 60 + 30, 5, deck2.getLatitude(), deck2.getLongitude()));
        plan.getDays().add(day);
        var recovery = new MealCandidateRecovery(null, null);
        var in = input(List.of(deck1, deck2, far));
        recovery.fillExistingSlots(in, plan);
        assertNull(day.getItems().get(1).getPlace());
        recovery.markRemoteMeals(in, plan);
        assertEquals(false, MealCandidateRecovery.missing(day.getItems().get(1)));
        assertEquals(true, day.getItems().get(1).getTitle().startsWith("점심 간단한 식사"));
    }

    @Test
    void lastDinnerAtARemoteSpotWithNoFoodNearbyIsALightMeal() {
        // 마지막 날 외딴 전망대(17:28까지) 뒤 저녁, 8km 안에 식당이 하나도 없다
        var deck = TestPlaces.place("y", "요코야마 전망대", "이세", 34.300, 136.800, "관광지", "관광", TestPlaces.H_24);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, DAY1, "이세");
        day.getItems().add(new SimulatedItinerary(Type.VISIT, deck, null, 16 * 60 + 30, 17 * 60 + 28, 0, deck.getLatitude(), deck.getLongitude()));
        day.getItems().add(new SimulatedItinerary(Type.MEAL, null, "저녁 식사 (주변 자유 식사)", 18 * 60, 19 * 60, 0, deck.getLatitude(), deck.getLongitude()));
        plan.getDays().add(day);
        var recovery = new MealCandidateRecovery(null, null);
        var in = input(List.of(deck));
        recovery.fillExistingSlots(in, plan);
        recovery.markRemoteMeals(in, plan);
        var dinner = day.getItems().get(1);
        assertEquals(false, MealCandidateRecovery.missing(dinner));
        assertEquals("저녁 간단한 식사 (근처 8km 안에 식당이 없어요 · 매점·편의점)", dinner.getTitle());
    }
}
