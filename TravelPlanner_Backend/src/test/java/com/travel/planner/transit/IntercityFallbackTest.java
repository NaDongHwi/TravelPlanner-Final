package com.travel.planner.transit;

import com.travel.planner.dto.TransitLegDto;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** 노선 자료로 경로를 못 찾은 긴 구간은 택시(수십만 원)가 아니라 JR 로 추정한다 */
class IntercityFallbackTest {
    @Test void otaruToHakodateIsJrNotTaxi() {
        // 오타루 → 하코다테 직선 약 160km
        TransitLegDto leg = TransitLegPlanner.intercityRail(new TransitLegDto(), 160, "오타루", "하코다테", 240);
        assertEquals("distance", leg.getSource());
        assertTrue(leg.getMode().startsWith("JR"));
        assertTrue(leg.getFareYen() < 15000, "요금은 JR 수준이어야 한다: " + leg.getFareYen());
        assertTrue(leg.getMinutes() >= 150 && leg.getMinutes() <= 330, "시간: " + leg.getMinutes());
        assertEquals(1, leg.getSteps().size());
        // 같은 거리 택시였다면 수십만 엔
        assertTrue(TransitLegPlanner.taxiFare(160) > 50000);
    }
    @Test void shortJumpHasNoExpressSurcharge() {
        TransitLegDto leg = TransitLegPlanner.intercityRail(new TransitLegDto(), 35, "A", "B", 60);
        assertEquals("JR 등", leg.getMode());
        assertEquals(RailFareModel.jrFare(35 * 1.3), leg.getFareYen());
    }
}
