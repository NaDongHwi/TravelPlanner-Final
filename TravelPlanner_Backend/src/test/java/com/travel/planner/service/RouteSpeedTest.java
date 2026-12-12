package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.dto.TransitLegDto;
import com.travel.planner.entity.Place;
import com.travel.planner.util.JapanCities;
import com.travel.planner.util.TravelTimeEstimator;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/**
 * 속도 개선 전후 비교: 같은 조건으로 일정을 짜서 결과(장소·시각)가 똑같은지, 철도 경로 계산 횟수가 얼마나 줄었는지 본다.
 * 실제 철도망 대신 "추정치보다 조금 긴" 가짜 경로 시간을 쓴다 (실제처럼 추정치 이상).
 * 일정을 한 번 짠 뒤 보충하고 다시 짜는 흐름을 흉내 내려고 같은 입력으로 두 번 짠다.
 */
class RouteSpeedTest {
    /** 가짜 철도: 같은 구간이면 늘 같은 시간, 계산할 때마다 횟수를 센다 */
    static final class FakeRail extends RailRouteService {
        int calls;
        FakeRail() { super(null, null, null, null, null, null, null, null); }
        @Override
        public TransitLegDto leg(double fromLat, double fromLng, String fromName, double toLat, double toLng, String toName,
                                 String transportation, int scheduleMinutes, java.time.LocalDate date, Integer departMinute) {
            calls++;
            int estimate = TravelTimeEstimator.minutes(fromLat, fromLng, toLat, toLng, transportation);
            int noise = Math.floorMod(Objects.hash(fromLat, fromLng, toLat, toLng), 12);
            TransitLegDto leg = new TransitLegDto();
            leg.setMinutes((int) Math.round(estimate * 1.4) + noise);
            return leg;
        }
        /** 실제처럼 요일 종류가 같은 날끼리 같은 열쇠 (가짜 경로는 날짜와 상관없이 같으므로 결과가 같아야 한다) */
        @Override
        public String timetableKey(java.time.LocalDate date) {
            return date == null ? "-" : String.valueOf(com.travel.planner.transit.JapanHolidays.dayType(date));
        }
    }

    @AfterEach void restore() { PlanService.routeShortcuts = true; }

    record Run(List<String> itinerary, int routeCalls, long millis) {}

    Run run(boolean shortcuts, String first, int days, LocalDate start, String in, String out) throws Exception {
        PlanService.routeShortcuts = shortcuts;
        PlanService engine = new PlanService();
        FakeRail rail = new FakeRail();
        var field = PlanService.class.getDeclaredField("routeTimes");
        field.setAccessible(true);
        field.set(engine, rail);

        PlanRequest req = new PlanRequest();
        req.setStartDate(start);
        req.setEndDate(start.plusDays(days - 1L));
        req.setThemes(new ArrayList<>(List.of("관광", "사진", "문화")));
        req.setCompanion("혼자");
        req.setTransportation("도보 및 대중교통");
        req.setInCity(in); req.setOutCity(out); req.setInTime("09:00"); req.setOutTime("22:00");
        req.setExcludeSuburbs(false);
        List<String> cities = JapanCities.expandForTour(List.of(first), days, in, out, Map.of(), start);
        req.setCities(new ArrayList<>(cities));
        List<Place> all = new ArrayList<>();
        Random rnd = new Random(7);
        for (String c : cities) {
            boolean big = c.equals(first) || List.of("요코하마", "센다이", "나고야", "오사카", "교토").contains(c);
            all.addAll(TourSimulationTest.placesFor(c, big ? 60 : 6 + rnd.nextInt(18), big ? 40 : 12));
        }
        Map<String, double[]> centers = engine.cityCenters(all, cities);
        List<String> dayCities = engine.assignDayCities(req, days, centers, null, null, new HashMap<>(), engine.sightMinutesByCity(req, all));
        PlanService.TripInput input = new PlanService.TripInput();
        input.request = req;
        input.candidates = all;
        input.dayCities = dayCities;
        for (int night = 1; night < days; night++) {
            String c = dayCities.get(night - 1);
            double[] p = centers.get(c);
            input.lodgingByNight.put(night, TestPlaces.place("H-" + c, c + " 호텔", c, p[0], p[1], "숙소", null, TestPlaces.H_24));
        }
        long t0 = System.nanoTime();
        engine.planTrip(input);                       // 첫 계산
        PlanService.TripPlan plan = engine.planTrip(input);   // 보충 뒤 다시 짜기
        long ms = (System.nanoTime() - t0) / 1_000_000;
        List<String> lines = new ArrayList<>();
        for (var d : plan.getDays())
            for (var i : d.getItems())
                lines.add(d.getDayNumber() + " " + i.getType() + " " + (i.getPlace() == null ? i.getTitle() : i.getPlace().getPlaceId())
                        + " " + i.getStartMin() + "-" + i.getEndMin() + " t" + i.getTravelMinutes());
        return new Run(lines, rail.calls, ms);
    }

    @Test void tokyoThreeMonthsSameResultFewerRouteCalls() throws Exception {
        LocalDate start = LocalDate.of(2026, 11, 3);
        Run before = run(false, "도쿄", 91, start, "나리타공항", "나리타공항");
        Run after = run(true, "도쿄", 91, start, "나리타공항", "나리타공항");
        System.out.println("SPEED tokyo91 before calls=" + before.routeCalls() + " " + before.millis() + "ms / after calls="
                + after.routeCalls() + " " + after.millis() + "ms");
        assertEquals(before.itinerary(), after.itinerary(), "속도 개선 뒤에도 일정은 똑같아야 한다");
        assertTrue(after.routeCalls() * 2 < before.routeCalls(), before.routeCalls() + " → " + after.routeCalls());
    }

    @Test void shortTripSameResult() throws Exception {
        LocalDate start = LocalDate.of(2026, 12, 10);
        Run before = run(false, "오사카", 4, start, "간사이국제공항", "간사이국제공항");
        Run after = run(true, "오사카", 4, start, "간사이국제공항", "간사이국제공항");
        System.out.println("SPEED osaka4 before calls=" + before.routeCalls() + " / after calls=" + after.routeCalls());
        assertEquals(before.itinerary(), after.itinerary());
        assertTrue(after.routeCalls() <= before.routeCalls());
    }
}
