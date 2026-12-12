package com.travel.planner.service;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class MealSearchBudgetTest {
    @Test
    void searchBudgetGrowsWithMissingMealsBetweenTwelveAndThreeHundred() {
        assertEquals(12, MealCandidateRecovery.searchBudget(0));
        assertEquals(12, MealCandidateRecovery.searchBudget(3));   // 짧은 일정은 예전과 같다
        assertEquals(15, MealCandidateRecovery.searchBudget(5));
        assertEquals(30, MealCandidateRecovery.searchBudget(10));
        assertEquals(120, MealCandidateRecovery.searchBudget(40));  // 긴 일정은 빈 식사 수만큼 늘어난다
        assertEquals(300, MealCandidateRecovery.searchBudget(500)); // 1년 일정도 300번까지만
    }

    @Test
    void longTripsMayRevisitARestaurantAfterAWeek() {
        var byDay = new java.util.HashMap<Integer, java.util.Set<String>>();
        byDay.put(10, java.util.Set.of("sushi"));
        assertTrue(MealCandidateRecovery.usedWithin(byDay, 16, "sushi", 7));   // 6일 뒤: 아직 안 됨
        assertFalse(MealCandidateRecovery.usedWithin(byDay, 17, "sushi", 7));  // 7일 뒤: 다시 가도 됨
        assertTrue(MealCandidateRecovery.usedWithin(byDay, 4, "sushi", 7));    // 6일 전에 갈 예정이어도 안 됨
        assertFalse(MealCandidateRecovery.usedWithin(byDay, 16, "ramen", 7));
    }

    @Test
    void restaurantsUseALowerReviewBarThanSights() {
        assertTrue(GoogleMapsService.passesFoodBar(3.9, 60));
        assertFalse(GoogleMapsService.passesFoodBar(3.7, 500));
        assertFalse(GoogleMapsService.passesFoodBar(4.5, 40));
    }
}
