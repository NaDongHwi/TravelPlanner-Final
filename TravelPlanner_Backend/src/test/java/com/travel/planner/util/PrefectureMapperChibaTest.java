package com.travel.planner.util;

import com.travel.planner.entity.Region;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** 구글 한국어 주소의 "지바현" 표기도 간토로 알아본다 */
class PrefectureMapperChibaTest {
    @Test void chibaSpelledJibaIsKanto() {
        assertEquals(Region.KANTO, PrefectureMapper.getRegionFromAddress("일본 지바현 지바시"));
        assertEquals(Region.KANTO, PrefectureMapper.getRegionFromAddress("일본 지바현 나리타시"));
        assertEquals(Region.KANTO, PrefectureMapper.getRegionFromAddress("일본 치바현 지바시"));
    }
}
