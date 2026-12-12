package com.travel.planner.service;

import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/** 구글 긴급 수집 상한: 고른 도시가 먼저 수집되고, 상한 밖(일정 생성 밖)에서는 제한이 없다 */
class EmergencyBudgetTest {
    @Test
    void selectedCitiesComeFirst() {
        List<String> out = PlanGenerationService.selectedFirst(List.of("아오모리", "삿포로", "하코다테", "오타루"), List.of("아오모리", "하코다테"));
        assertEquals(List.of("삿포로", "오타루", "아오모리", "하코다테"), out);
        assertEquals(List.of("삿포로"), PlanGenerationService.selectedFirst(List.of("삿포로"), null));
    }

    @Test
    void budgetIsUnlimitedOutsideGeneration() {
        assertEquals(Integer.MAX_VALUE, PlanGenerationService.emergencyBudgetLeft());
        assertTrue(PlanGenerationService.MAX_EMERGENCY_CALLS <= 30);
        assertTrue(PlanGenerationService.MAX_STAGE_CALLS < PlanGenerationService.MAX_EMERGENCY_CALLS);
    }
}
