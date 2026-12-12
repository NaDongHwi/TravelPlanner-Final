package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/** 새 일정 제목: 입력한 여행 이름을 그대로 저장하고, 비었을 때만 자동 이름 */
class InitialTitleTest {
    static PlanRequest request(String title) {
        PlanRequest r = new PlanRequest();
        r.setCities(new ArrayList<>(List.of("도쿄", "요코하마")));
        r.setTitle(title);
        return r;
    }

    @Test
    void userTitleIsKept() {
        assertEquals("QA1106_신규생성_16일", PlanPersistenceService.initialTitle(request("  QA1106_신규생성_16일 ")));
        assertEquals("엄마랑 도쿄", PlanPersistenceService.initialTitle(request("엄마랑\n  도쿄")));
    }

    @Test
    void blankTitleFallsBackToCities() {
        assertTrue(PlanPersistenceService.initialTitle(request(null)).endsWith(" 여행"));
        assertEquals(PlanPersistenceService.initialTitle(request(null)), PlanPersistenceService.initialTitle(request("   ")));
    }

    @Test
    void longTitleIsCutTo60Characters() {
        String t = PlanPersistenceService.initialTitle(request("가".repeat(80)));
        assertEquals(60, t.codePointCount(0, t.length()));
    }
}
