package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import com.travel.planner.util.CityStations;
import com.travel.planner.util.DistanceUtil;
import com.travel.planner.util.JapanCities;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/** 공항을 고르지 않은 여행: 첫날은 대표 역에서 시작하고 마지막 날은 대표 역에서 끝난다 */
class StationGatewayTest {
    private final PlanService engine = new PlanService();

    static Place station(String city) {
        CityStations.Hub hub = CityStations.of(city);
        Place p = TestPlaces.place(CityStations.PLACE_ID_PREFIX + city, hub.name, city, hub.lat, hub.lng, "교통", null, TestPlaces.H_24);
        p.setNameKo(hub.name);
        return p;
    }

    static Place sight(String id, String name, double lat, double lng) {
        Place p = TestPlaces.place(id, name, "오사카", lat, lng, "관광지", "관광", TestPlaces.H_9_17);
        p.setRating(4.5); p.setUserRatingCount(2000); p.setRecommendedDuration(60);
        return p;
    }

    @Test
    void everyHubIsInsideItsCity() {
        for (var e : CityStations.HUBS.entrySet()) {
            JapanCities.City city = JapanCities.find(e.getKey());
            assertNotNull(city, "도시 표에 없는 이름: " + e.getKey());
            double km = DistanceUtil.calculateDistance(city.lat, city.lng, e.getValue().lat, e.getValue().lng);
            assertTrue(km < 15, e.getKey() + " 대표 역이 도심에서 " + Math.round(km) + "km 떨어져 있음 (좌표 확인)");
            assertTrue(e.getValue().name.endsWith("역") || e.getValue().name.contains("터미널"), e.getValue().name);
        }
        assertEquals("오사카역", CityStations.of("오사카시").name);
        assertNull(CityStations.of("없는도시"));
    }

    @Test
    void tripWithoutAirportsStartsAndEndsAtStation() {
        PlanRequest req = new PlanRequest();
        LocalDate start = LocalDate.of(2026, 12, 1);
        req.setStartDate(start); req.setEndDate(start.plusDays(1));
        req.setThemes(new ArrayList<>(List.of("관광")));
        req.setCompanion("혼자"); req.setTransportation("도보 및 대중교통");
        req.setCities(new ArrayList<>(List.of("오사카")));
        List<Place> all = new ArrayList<>();
        for (int i = 0; i < 14; i++) all.add(sight("o" + i, "오사카 명소 " + i, 34.66 + (i % 5) * 0.01, 135.48 + (i / 5) * 0.01));

        Place st = station("오사카");
        PlanService.TripInput in = new PlanService.TripInput();
        in.request = req; in.candidates = all;
        in.arrivalAirport = st; in.departureAirport = st;
        in.dayCities = List.of("오사카", "오사카");
        in.lodgingByNight.put(1, TestPlaces.place("h1", "난바 호텔", "오사카", 34.667, 135.501, "숙소", null, TestPlaces.H_24));
        var plan = engine.planTrip(in);

        var day1 = plan.getDays().get(0).getItems();
        var day2 = plan.getDays().get(1).getItems();
        assertEquals(PlanService.SimulatedItinerary.Type.START, day1.get(0).getType());
        assertEquals("오사카역", day1.get(0).getPlace().getName(), "첫날은 숙소가 아니라 대표 역에서 시작");
        assertEquals("숙소", day1.get(day1.size() - 1).getPlace().getCategory(), "첫날 밤은 숙소로");
        assertEquals("숙소", day2.get(0).getPlace().getCategory(), "둘째 날은 숙소에서 출발");
        assertEquals("오사카역", day2.get(day2.size() - 1).getPlace().getName(), "마지막 날은 대표 역에서 끝");
        assertTrue(day1.stream().noneMatch(x -> x.getType() == PlanService.SimulatedItinerary.Type.VISIT && PlanService.isStation(x.getPlace())));

        assertTrue(PlanService.isGateway(st) && !PlanService.isAirport(st) && !engine.isVisitCandidate(st));
        assertEquals("역에 도착해 일정 시작", TimelineAssembler.describe(day1.get(0)));
        assertEquals("역 도착 · 여행 마무리", TimelineAssembler.describe(day2.get(day2.size() - 1)));
    }

    @Test
    void departureByStationLeavesTimeToReachAirport() {
        PlanRequest req = new PlanRequest();
        LocalDate start = LocalDate.of(2026, 12, 1);
        req.setStartDate(start); req.setEndDate(start);
        req.setOutTime("18:00");
        Place st = station("오사카");
        var ctx = engine.buildDayContext(req, 1, 1, st, st);
        // 18:00 출국편: 공항 2시간 전 + 역→공항 평균 60분 → 역에는 15:00까지
        assertEquals(15 * 60, ctx.hardDeadlineMin);
    }
}
