package com.travel.planner.service;

import com.travel.planner.util.CityNames;
import org.junit.jupiter.api.Test;
import java.util.List;
import java.util.Map;
import static org.junit.jupiter.api.Assertions.*;

/** 장기 투어 도시별 날짜: 볼거리가 모자랄 때 한 도시에 빈 날을 몰아주지 않는다 */
class TourQuotaTest {
    @Test void surplusIsSpreadInsteadOfPiledOnFirstCity() {
        // 91일, 7개 도시. 첫 도시(삿포로)만 볼거리가 많고 나머지는 적다
        List<String> cities = List.of("삿포로", "오타루", "하코다테", "노보리베쓰", "후라노", "비에이조", "아사히카와");
        int[] quota = {13, 13, 13, 13, 13, 13, 13};
        Map<String, Integer> minutes = Map.of("삿포로", 300 * 30, "오타루", 300 * 12, "하코다테", 300 * 12,
                "노보리베쓰", 300 * 8, "후라노", 300 * 8, "비에이조", 300 * 6, "아사히카와", 300 * 4);
        PlanService.rebalanceQuota(quota, cities, minutes);
        assertEquals(91, java.util.Arrays.stream(quota).sum());
        // 예전 방식이면 남는 날이 모두 첫 도시로 가서 삿포로가 33일이 됐다
        assertTrue(quota[0] <= 28, "삿포로 " + quota[0] + "일");
        // 빈 날(날 수 - 볼거리 일수)이 도시마다 고르게 나뉜다
        double[] cap = {22.5, 9, 9, 6, 6, 4.5, 3};
        double max = -99, min = 99;
        for (int i = 0; i < 7; i++) { double e = quota[i] - cap[i]; max = Math.max(max, e); min = Math.min(min, e); }
        assertTrue(max - min <= 1.5, "빈 날 차이 " + (max - min) + " " + java.util.Arrays.toString(quota));
    }
    @Test void richCitiesStillGetSpareDaysFirst() {
        List<String> cities = List.of("A", "B");
        int[] quota = {5, 5};
        PlanService.rebalanceQuota(quota, cities, Map.of("A", 300 * 20, "B", 300 * 2));
        assertArrayEquals(new int[]{8, 2}, quota); // B 는 볼거리 1.5일 치 → 2일, 남는 3일은 A
    }
    @Test void displayNames() {
        assertEquals("비에이", CityNames.display("비에이조"));
        assertEquals("유후인", CityNames.display("유후시"));
        assertEquals("삿포로", CityNames.display("삿포로"));
        assertEquals("삿포로, 비에이", CityNames.displayJoined("삿포로,비에이조"));
    }
}
