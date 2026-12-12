package com.travel.planner.service;

import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

import static org.junit.jupiter.api.Assertions.*;

/** 내 여행 목록의 "제목 바꾸기" 입력 정리 */
class PlanRenameTest {
    @Test
    void titleIsTrimmedAndSpacesCollapsed() {
        assertEquals("가족 오사카 여행", PlanPersistenceService.cleanTitle("  가족   오사카\n여행  "));
    }

    @Test
    void emptyOrTooLongTitleIsRejected() {
        assertThrows(ResponseStatusException.class, () -> PlanPersistenceService.cleanTitle("   "));
        assertThrows(ResponseStatusException.class, () -> PlanPersistenceService.cleanTitle(null));
        assertThrows(ResponseStatusException.class, () -> PlanPersistenceService.cleanTitle("가".repeat(61)));
        assertEquals(60, PlanPersistenceService.cleanTitle("가".repeat(60)).length());
    }
}
