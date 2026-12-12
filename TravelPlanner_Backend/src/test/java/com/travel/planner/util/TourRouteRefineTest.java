package com.travel.planner.util;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/** 장기 투어 도시 순서: 권역별로 이은 뒤 도시 단위로 다듬어 되돌아가는 긴 이동을 줄인다 */
class TourRouteRefineTest {
    static double km(List<String> route, boolean loop) {
        double t = 0;
        for (int i = 1; i < route.size(); i++) {
            var a = JapanCities.find(route.get(i - 1)); var b = JapanCities.find(route.get(i));
            t += DistanceUtil.calculateDistance(a.lat, a.lng, b.lat, b.lng);
        }
        if (loop) { var a = JapanCities.find(route.get(route.size() - 1)); var b = JapanCities.find(route.get(0)); t += DistanceUtil.calculateDistance(a.lat, a.lng, b.lat, b.lng); }
        return t;
    }

    @Test
    void refineNeverLengthensAndKeepsEnds() {
        List<String> route = new ArrayList<>(List.of("오사카", "고베", "히메지", "와카야마", "나라", "교토", "오쓰", "이세", "도요오카", "돗토리",
                "마쓰에", "구라시키", "오카야마", "히로시마", "이마바리", "마쓰야마", "고치", "다카마쓰", "도쿠시마", "나고야", "하마마쓰", "시즈오카", "누마즈"));
        for (boolean loop : new boolean[]{true, false}) {
            List<String> out = JapanCities.refine(route, loop);
            System.out.println("REFINE loop=" + loop + " " + Math.round(km(route, loop)) + "km → " + Math.round(km(out, loop)) + "km " + out);
            assertTrue(km(out, loop) <= km(route, loop) + 1e-6);
            assertEquals(new HashSet<>(route), new HashSet<>(out));
            assertEquals("오사카", out.get(0));
            if (!loop) assertEquals("누마즈", out.get(out.size() - 1));
            int ise = out.indexOf("이세"), otsu = out.indexOf("오쓰"), toyooka = out.indexOf("도요오카");
            assertFalse(Math.abs(ise - otsu) == 1 && Math.abs(ise - toyooka) == 1, "오쓰 → 이세 → 도요오카 같은 되돌아가기는 없어야 한다: " + out);
        }
    }

    @Test
    void osakaThreeMonthTourRoute() {
        List<String> route = JapanCities.expandForTour(List.of("오사카"), 91, "간사이국제공항", null, Map.of(), LocalDate.of(2026, 11, 3));
        System.out.println("TOUR osaka91 " + Math.round(km(route, true)) + "km " + route);
        assertEquals("오사카", route.get(0));
    }
}
