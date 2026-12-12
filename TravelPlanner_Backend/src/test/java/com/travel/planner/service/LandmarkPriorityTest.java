package com.travel.planner.service;

import com.travel.planner.util.PlaceKind;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

/** 대표 명소: 실제 여행자라면 빼지 않을 곳(리뷰가 아주 많은 관광지)은 테마가 달라도 들어갈 기회가 커진다 */
class LandmarkPriorityTest {
    @Test void onlyVeryPopularAttractionsGetTheBonus() {
        assertEquals(0.0, PlanService.landmarkBonus(PlaceKind.ATTRACTION, 3_000));
        assertEquals(12.0, PlanService.landmarkBonus(PlaceKind.ATTRACTION, 8_000));
        assertEquals(25.0, PlanService.landmarkBonus(PlaceKind.ATTRACTION, 20_000));
        assertEquals(40.0, PlanService.landmarkBonus(PlaceKind.ATTRACTION, 120_000));
        // 식당·쇼핑·테마파크는 리뷰가 많아도 더하지 않는다 (하루를 차지하거나 일정을 한쪽으로 몰지 않게)
        assertEquals(0.0, PlanService.landmarkBonus(PlaceKind.RESTAURANT, 120_000));
        assertEquals(0.0, PlanService.landmarkBonus(PlaceKind.SHOPPING, 120_000));
        assertEquals(0.0, PlanService.landmarkBonus(PlaceKind.THEME_PARK, 120_000));
        assertEquals(0.0, PlanService.landmarkBonus(PlaceKind.ATTRACTION, null));
    }

    @Test void aFoodTripStillVisitsTheCitysBiggestLandmark() {
        var plain = PlanServiceTest.osakaTrip(3, "오후", "오전", "맛집");
        String castle = TestPlaces.find(plain.candidates, "오사카 성").getPlaceId();
        assertFalse(RegenerateVarietyTest.visits(new PlanService().planTrip(plain)).contains(castle));

        var famous = PlanServiceTest.osakaTrip(3, "오후", "오전", "맛집");
        TestPlaces.find(famous.candidates, "오사카 성").setUserRatingCount(90_000);
        var plan = new PlanService().planTrip(famous);
        assertTrue(RegenerateVarietyTest.visits(plan).contains(castle));
        new PlanServiceTest().checkInvariants(plan, famous);
    }
}
