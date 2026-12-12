package com.travel.planner.util;

import org.junit.jupiter.api.Test;

import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

class HubPlanTest {
    static List<String> blocks(Object... cityAndDays) {
        List<String> out = new ArrayList<>();
        for (int i = 0; i < cityAndDays.length; i += 2) for (int k = 0; k < (Integer) cityAndDays[i + 1]; k++) out.add((String) cityAndDays[i]);
        return out;
    }

    @Test
    void nearbyTownsBecomeDayTripsFromTheHub() {
        var plan = HubPlan.build(blocks("오사카", 5, "사카이", 1, "나라", 2, "고베", 2, "교토", 5, "우지", 1, "도요오카", 2), Map.of());
        System.out.println("HUB " + plan.dayCities + " / " + plan.nightCities + " / " + plan.satellites);
        assertEquals(18, plan.dayCities.size());
        // 나라·고베·사카이는 오사카에 묵으며 당일치기, 우지는 교토에서
        for (int d = 0; d < plan.dayCities.size(); d++) {
            String city = plan.dayCities.get(d), night = plan.nightCities.get(d);
            if (List.of("사카이", "나라", "고베").contains(city)) assertEquals("오사카", night, "d" + d);
            if (city.equals("우지")) assertEquals("교토", night);
        }
        // 온천 마을(기노사키가 있는 도요오카)은 하룻밤 묵는다
        assertEquals("도요오카", plan.nightCities.get(plan.dayCities.indexOf("도요오카")));
        // 숙소를 옮기는 횟수: 오사카 → 교토 → 도요오카 = 2번
        int moves = 0;
        for (int d = 1; d < plan.nightCities.size(); d++) if (!plan.nightCities.get(d).equals(plan.nightCities.get(d - 1))) moves++;
        assertEquals(2, moves, plan.nightCities.toString());
        // 거점 첫날은 거점에서 보내고, 당일치기를 연달아 몰지 않는다
        assertEquals("오사카", plan.dayCities.get(0));
        assertEquals("오사카", plan.dayCities.get(2));
    }

    @Test
    void farTownsKeepTheirOwnStay() {
        var plan = HubPlan.build(blocks("히로시마", 4, "마쓰에", 2, "돗토리", 2), Map.of());
        assertEquals(plan.dayCities, plan.nightCities, "당일치기 거리 밖이면 그대로 묵는다");
    }

    @Test
    void veryCloseTouristCitiesShareOneHotel() {
        var plan = HubPlan.build(blocks("오카야마", 3, "구라시키", 2), Map.of());
        assertTrue(plan.nightCities.stream().allMatch("오카야마"::equals), plan.nightCities.toString());
    }
}
