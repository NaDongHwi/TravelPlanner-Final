package com.travel.planner.util;

import com.travel.planner.entity.Region;
import org.junit.jupiter.api.Test;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import static org.junit.jupiter.api.Assertions.*;

/** 장기·전국 투어: 섬 연결, 권역 순서, 계절 방향 */
class NationwideTourTest {
    @Test void hokkaidoLinksToHonshuButNotOkinawaOrFerryIslands() {
        assertTrue(JapanCities.linkedByLand('H', 'M'));
        assertTrue(JapanCities.linkedByLand('M', 'M'));
        assertFalse(JapanCities.linkedByLand('H', 'O'));
        assertFalse(JapanCities.linkedByLand('M', 'S'));
        assertFalse(JapanCities.linkedByLand('S', 'S'));
    }

    @Test void sapporoOnlyThreeMonthTripCanReachTohoku() {
        List<String> out = JapanCities.expandForTour(List.of("삿포로"), 91, "신치토세공항", "신치토세공항", Map.of(),
                LocalDate.of(2026, 11, 3));
        assertTrue(out.size() > 13, "홋카이도 도시만으로 끝나지 않는다: " + out);
        assertTrue(out.stream().anyMatch(c -> JapanRegionDirectory.find(c) == Region.TOHOKU), out.toString());
        assertEquals("삿포로", out.get(0));
        assertFalse(out.contains("오키나와"));
        assertFalse(out.contains("사도"));
    }

    @Test void yearLongTripCoversManyRegionsWithoutZigzag() {
        List<String> out = JapanCities.expandForTour(List.of("도쿄"), 365, "나리타공항", "나리타공항", Map.of(),
                LocalDate.of(2027, 4, 1));
        assertTrue(out.size() >= 60, "도시 " + out.size());
        // 같은 권역의 도시는 한데 모여 있다 (권역이 바뀌는 횟수 ≈ 권역 수)
        int changes = 0;
        Region prev = null;
        List<Region> seen = new ArrayList<>();
        for (String c : out) {
            Region r = JapanRegionDirectory.find(c);
            if (r != prev) { changes++; if (!seen.contains(r)) seen.add(r); }
            prev = r;
        }
        assertTrue(seen.size() >= 6, seen.toString());
        assertTrue(changes <= seen.size() + 2, "권역을 " + changes + "번 오간다: " + out);
    }

    @Test void autumnLoopGoesSouthLater() {
        // 같은 공항으로 돌아오는 가을~겨울 여행(9~12월): 시간이 갈수록 남쪽(따뜻한 쪽)으로
        List<String> north = List.of("삿포로", "오타루", "하코다테", "아오모리", "센다이", "도쿄", "나고야", "오사카", "히로시마", "후쿠오카", "가고시마");
        List<String> reversed = new ArrayList<>(north);
        java.util.Collections.reverse(reversed.subList(1, reversed.size()));
        LocalDate winter = LocalDate.of(2026, 9, 1);
        // 삿포로에서 시작해 남쪽으로 내려가는 쪽이 계절에 맞다
        assertEquals(north, JapanCities.seasonDirection(new ArrayList<>(north), true, winter, 120));
        assertEquals(north, JapanCities.seasonDirection(reversed, true, winter, 120));
        // 짧은 여행은 계절을 보지 않는다
        assertEquals(reversed, JapanCities.seasonDirection(new ArrayList<>(reversed), true, winter, 10));
    }

    @Test void springLoopGoesNorthLater() {
        // 3~6월: 벚꽃처럼 남쪽에서 북쪽으로 → 가고시마 쪽을 먼저
        List<String> north = List.of("도쿄", "센다이", "아오모리", "하코다테", "삿포로", "후쿠오카", "가고시마", "히로시마", "오사카", "나고야");
        List<String> picked = JapanCities.seasonDirection(new ArrayList<>(north), true, LocalDate.of(2027, 3, 1), 120);
        assertTrue(picked.indexOf("가고시마") < picked.indexOf("삿포로"), picked.toString());
    }

    @Test void idealLatitudeFollowsSeasons() {
        assertTrue(JapanCities.idealLatitude(8) > 42);
        assertTrue(JapanCities.idealLatitude(1.5) < 32);
    }
}
