package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import com.travel.planner.util.JapanCities;
import com.travel.planner.util.PlaceKind;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/**
 * 장기 투어를 끝까지 돌려 보는 점검: 도시 더하기 → 도시별 날짜 → 숙소 → 일정 엔진.
 * 구글·DB 없이 도시마다 가짜 장소를 만들어 쓴다 (도시마다 볼거리 양을 다르게).
 */
class TourSimulationTest {
    private final PlanService engine = new PlanService();

    static List<Place> placesFor(String city, int sights, int foods) {
        var c = JapanCities.find(city);
        List<Place> out = new ArrayList<>();
        for (int i = 0; i < sights; i++) {
            var p = TestPlaces.place(city + "-S" + i, city + " 명소 " + i, city, c.lat + (i % 6) * 0.006, c.lng + (i / 6) * 0.006,
                    "관광지", i % 3 == 0 ? "관광,사진" : i % 3 == 1 ? "문화" : "사진,자연", TestPlaces.H_9_17);
            p.setRating(4.3); p.setUserRatingCount(500); p.setRecommendedDuration(75);
            out.add(p);
        }
        for (int i = 0; i < foods; i++) {
            var p = TestPlaces.place(city + "-F" + i, city + " 식당 " + i, city, c.lat + 0.003 + (i % 5) * 0.005, c.lng + 0.003 + (i / 5) * 0.005,
                    "식음", "맛집", TestPlaces.H_RESTAURANT);
            p.setRating(4.2); p.setUserRatingCount(300);
            out.add(p);
        }
        return out;
    }

    record Result(List<String> cities, List<String> dayCities, PlanService.TripPlan plan) {}

    Result run(String first, int days, LocalDate start, String in, String out) {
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
            boolean big = c.equals(first) || List.of("센다이", "하코다테", "도쿄", "오사카", "교토", "후쿠오카", "나고야", "히로시마").contains(c);
            all.addAll(placesFor(c, big ? 60 : 6 + rnd.nextInt(18), big ? 40 : 12));
        }
        Map<String, double[]> centers = engine.cityCenters(all, cities);
        List<String> dayCities = engine.assignDayCities(req, days, centers, null, null, new HashMap<>(), engine.sightMinutesByCity(req, all));
        PlanService.TripInput input = new PlanService.TripInput();
        input.request = req;
        input.candidates = all;
        input.dayCities = dayCities;
        // 숙소: 그 날 도시의 가운데
        for (int night = 1; night < days; night++) {
            String c = dayCities.get(night - 1);
            double[] p = centers.get(c);
            input.lodgingByNight.put(night, TestPlaces.place("H-" + c, c + " 호텔", c, p[0], p[1], "숙소", null, TestPlaces.H_24));
        }
        return new Result(cities, dayCities, engine.planTrip(input));
    }

    static long sights(PlanService.DayPlan d) {
        return d.getItems().stream().filter(i -> i.getType() == PlanService.SimulatedItinerary.Type.VISIT && i.getPlace() != null
                && !PlaceKind.of(i.getPlace()).isFood()).count();
    }

    static void report(String name, Result r) {
        Map<String, Integer> perCity = new LinkedHashMap<>();
        for (String c : r.dayCities()) perCity.merge(String.valueOf(c), 1, Integer::sum);
        int empty = 0; List<Integer> emptyDays = new ArrayList<>();
        for (var d : r.plan().getDays()) if (sights(d) == 0) { empty++; emptyDays.add(d.getDayNumber()); }
        // 같은 도시로 다시 돌아오는 횟수 (경로가 엉켰는지)
        List<String> blocks = new ArrayList<>();
        for (String c : r.dayCities()) if (blocks.isEmpty() || !blocks.get(blocks.size() - 1).equals(c)) blocks.add(c);
        System.out.println("SIM " + name + " cities=" + r.cities().size() + " perCity=" + perCity);
        System.out.println("SIM " + name + " emptyDays=" + empty + " " + emptyDays + " blocks=" + blocks.size() + " warnings=" + r.plan().getWarnings().size());
        for (String w : r.plan().getWarnings()) System.out.println("SIM   warn: " + w);
    }

    @Test void sapporoThreeMonths() {
        Result r = run("삿포로", 91, LocalDate.of(2026, 11, 3), "신치토세공항", "신치토세공항");
        report("sapporo91", r);
        assertEquals(91, r.plan().getDays().size());
        assertEquals("삿포로", r.dayCities().get(0));
        assertTrue(r.dayCities().stream().noneMatch(Objects::isNull), r.dayCities().toString());
    }

    @Test void tokyoOneYear() {
        Result r = run("도쿄", 365, LocalDate.of(2027, 4, 1), "나리타공항", "간사이국제공항");
        report("tokyo365", r);
        assertEquals(365, r.plan().getDays().size());
        assertTrue(r.dayCities().stream().noneMatch(Objects::isNull));
    }
}
