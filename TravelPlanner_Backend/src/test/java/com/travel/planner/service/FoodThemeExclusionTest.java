package com.travel.planner.service;

import com.travel.planner.entity.Place;
import com.travel.planner.util.PlaceKind;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/**
 * "식도락(맛집)"을 제외 테마로 골라도 끼니는 식당에서 먹어야 한다.
 * 예전에는 식당이 전부 맛집 테마로 분류돼 후보에서 빠지고, 식사 자리를 못 채워 일정 생성이 모두 실패했다.
 */
class FoodThemeExclusionTest {
    private final PlanService planService = new PlanService();

    private static long restaurantMeals(PlanService.TripPlan plan) {
        return plan.getDays().stream().flatMap(d -> d.getItems().stream())
                .filter(i -> i.getPlace() != null && PlaceKind.of(i.getPlace()) == PlaceKind.RESTAURANT)
                .count();
    }

    @Test
    void excludingFoodThemeStillSchedulesMealsAtRestaurants() {
        PlanService.TripInput in = PlanServiceTest.osakaTrip(2, "오전", "오후", "문화", "사진");
        in.request.setExcludedThemes(new ArrayList<>(List.of("맛집")));
        PlanService.TripPlan plan = planService.planTrip(in);
        assertTrue(restaurantMeals(plan) >= 2, "식도락을 빼도 점심·저녁은 식당으로 채운다: " + restaurantMeals(plan));
    }

    @Test
    void theNewNameIsTheSameTheme() {
        PlanService.TripInput in = PlanServiceTest.osakaTrip(2, "오전", "오후", "문화", "사진");
        in.request.setExcludedThemes(new ArrayList<>(List.of("식도락")));
        assertTrue(restaurantMeals(planService.planTrip(in)) >= 2);
    }

    @Test
    void mealSlotFillingIgnoresFoodExclusion() {
        Place museum = TestPlaces.place("M", "박물관", "오사카", 34.705, 135.505, "관광지", "문화", TestPlaces.H_9_17);
        Place ramen = TestPlaces.place("R", "라멘집", "오사카", 34.702, 135.502, "식음", "맛집", TestPlaces.H_RESTAURANT);
        var plan = new PlanService.TripPlan();
        var day = new PlanService.DayPlan(1, MealSlotReuseTest.DAY1, "오사카");
        day.getItems().add(new PlanService.SimulatedItinerary(PlanService.SimulatedItinerary.Type.VISIT, museum, null, 600, 720, 0, museum.getLatitude(), museum.getLongitude()));
        day.getItems().add(new PlanService.SimulatedItinerary(PlanService.SimulatedItinerary.Type.MEAL, null, "점심", 735, 795, 0, museum.getLatitude(), museum.getLongitude()));
        plan.getDays().add(day);
        var input = new PlanService.TripInput();
        input.request = new com.travel.planner.dto.PlanRequest();
        input.request.setTransportation("대중교통");
        input.request.setExcludedThemes(List.of("식도락"));
        input.candidates = new ArrayList<>(List.of(museum, ramen));
        new MealCandidateRecovery(null, null).fillExistingSlots(input, plan);
        assertEquals("라멘집", plan.getDays().getFirst().getItems().get(1).getPlace().getName());
    }
}
