package com.travel.planner.service;

import com.travel.planner.dto.AiRouteResponse;
import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.time.LocalTime;
import java.util.*;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

/** 고정 일정: 실제 장소의 위치를 채우고, 일정 줄에 사진·주소·영업시간을 붙인다 */
class FixedPlaceServiceTest {
    static Place dotonbori() {
        Place p = new Place();
        p.setPlaceId("ChIJdotonbori123"); p.setName("도톤보리"); p.setCategory("관광지");
        p.setLatitude(34.6687); p.setLongitude(135.5013);
        p.setAddress("〒542-0071 오사카부 오사카시 주오구 도톤보리"); p.setSummary("오사카를 대표하는 번화가");
        return p;
    }

    static PlanRequest.FixedScheduleInput fixed(String name, LocalDate date, int h) {
        var f = new PlanRequest.FixedScheduleInput();
        f.setName(name); f.setDate(date); f.setStartTime(LocalTime.of(h, 0)); f.setEndTime(LocalTime.of(h + 1, 0));
        return f;
    }

    @Test
    void resolveFillsLocationOncePerNameAndSkipsPlacesOutsideJapan() {
        AtomicInteger calls = new AtomicInteger();
        GoogleMapsService google = new GoogleMapsService(null) {
            @Override public Place findPlaceWithDetails(String query, String lang) {
                calls.incrementAndGet();
                if (query.equals("서울역")) { Place p = dotonbori(); p.setLatitude(37.55); p.setLongitude(126.97); p.setAddress("대한민국 서울"); return p; }
                return dotonbori();
            }
        };
        var service = new FixedPlaceService(null, google);
        var req = new PlanRequest();
        LocalDate d = LocalDate.of(2026, 11, 2);
        req.setFixedSchedules(new ArrayList<>(List.of(fixed("도톤보리", d, 15), fixed("도톤보리", d.plusDays(1), 15), fixed("서울역", d, 10))));
        service.resolve(req);
        var a = req.getFixedSchedules().get(0);
        assertEquals(34.6687, a.getLatitude());
        assertEquals("ChIJdotonbori123", a.getPlaceId());
        assertNotNull(a.getAddress());
        assertEquals(2, calls.get());                       // 같은 이름은 한 번만 찾는다
        assertNull(req.getFixedSchedules().get(2).getLatitude()); // 일본 밖 장소는 채우지 않는다
    }

    @Test
    void timelineFixedRowGetsPlaceInfoButStaysFixed() {
        GoogleMapsService google = new GoogleMapsService(null) {
            @Override public Place findPlaceWithDetails(String query, String lang) { return dotonbori(); }
        };
        var service = new FixedPlaceService(null, google);
        LocalDate start = LocalDate.of(2026, 11, 1);
        var req = new PlanRequest();
        req.setFixedSchedules(new ArrayList<>(List.of(fixed("도톤보리", start.plusDays(1), 15))));
        service.resolve(req);
        var item = new AiRouteResponse.TimelineItem();
        item.setDay(2); item.setTime("15:00"); item.setCategory(PlanService.CATEGORY_FIXED); item.setPlaceName("도톤보리");
        var other = new AiRouteResponse.TimelineItem();
        other.setDay(1); other.setTime("15:00"); other.setCategory(PlanService.CATEGORY_FIXED);
        service.decorate(List.of(item, other), req, start);
        assertEquals("ChIJdotonbori123", item.getPlaceId());
        assertEquals(PlanService.CATEGORY_FIXED, item.getCategory());
        assertEquals("오사카를 대표하는 번화가", item.getSummary());
        assertTrue(item.getFormattedAddress().contains("도톤보리"));
        assertNull(other.getPlaceId());                      // 다른 날 같은 시각은 건드리지 않는다
    }

    @Test
    void matchUsesDayNumberForUndatedPlansAndStoredJsonKeepsPlaceId() {
        var f = fixed("도톤보리", null, 15); f.setDayNumber(3); f.setPlaceId("ChIJdotonbori123");
        assertSame(f, FixedPlaceService.match(List.of(f), 3, null, "15:00"));
        assertNull(FixedPlaceService.match(List.of(f), 2, null, "15:00"));
        var back = com.travel.planner.util.FixedScheduleCodec.fromJson(com.travel.planner.util.FixedScheduleCodec.toJson(List.of(f)));
        assertEquals("ChIJdotonbori123", back.getFirst().getPlaceId());
        var round = FixedPlaceService.fromMap(FixedPlaceService.toMap(dotonbori()));
        assertEquals(135.5013, round.getLongitude());
    }

    @Test
    void placeEnteredAsFixedScheduleIsNotRecommendedAgain() {
        var f = fixed("글리코사인", LocalDate.of(2026, 11, 3), 14);
        f.setPlaceId("ChIJglico"); f.setLatitude(34.66875); f.setLongitude(135.50106);
        Place same = new Place(); same.setPlaceId("ChIJglico"); same.setName("Glico Man Sign"); same.setLatitude(34.6688); same.setLongitude(135.5011);
        Place copy = new Place(); copy.setPlaceId("other-id"); copy.setName("글리코 사인"); copy.setLatitude(34.66880); copy.setLongitude(135.50110);
        Place neighbor = new Place(); neighbor.setPlaceId("ChIJriver"); neighbor.setName("톤보리 리버 워크"); neighbor.setLatitude(34.6686); neighbor.setLongitude(135.5013);
        assertTrue(PlanService.sameAsFixed(same, List.of(f)));
        assertTrue(PlanService.sameAsFixed(copy, List.of(f)));
        assertFalse(PlanService.sameAsFixed(neighbor, List.of(f)));   // 바로 옆 다른 장소는 그대로 추천
    }
}
