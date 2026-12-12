package com.travel.planner.service;

import org.junit.jupiter.api.Test;
import java.util.List;
import java.util.Map;
import static org.junit.jupiter.api.Assertions.*;

/** 유후인처럼 흔히 쓰는 이름을 장소 DB 의 도시 이름(유후시)으로 바꿔 DB 장소를 쓰는지 */
class DbCityNameTest {
    @Test void yufuinUsesDbNameWhenOnlyDbNameHasPlaces() {
        assertEquals(List.of("후쿠오카", "유후시"),
                PlanGenerationService.useDbCityNames(List.of("후쿠오카", " 유후인 "), Map.of("후쿠오카", 900L, "유후시", 120L)));
    }
    @Test void keepsTypedNameWhenItAlreadyHasPlacesOrDbIsEmpty() {
        assertEquals(List.of("유후인"), PlanGenerationService.useDbCityNames(List.of("유후인"), Map.of("유후인", 30L, "유후시", 120L)));
        assertEquals(List.of("유후인"), PlanGenerationService.useDbCityNames(List.of("유후인"), Map.of()));
    }
    @Test void sameCityTwiceIsKeptOnce() {
        assertEquals(List.of("유후시"), PlanGenerationService.useDbCityNames(List.of("유후인", "유후시"), Map.of("유후시", 5L)));
    }
}
