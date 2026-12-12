package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import com.travel.planner.util.JunkPlaces;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/** 장기 투어 품질 규칙: 이상한 장소 거르기, 멀리 옮기는 날은 먼저 옮기기, 긴 이동 경고 한 줄로 */
class QualityRulesTest {
    private final PlanService engine = new PlanService();

    static Place sight(String id, String name, String city, double lat, double lng) {
        Place p = TestPlaces.place(id, name, city, lat, lng, "관광지", "관광", TestPlaces.H_9_17);
        p.setRating(4.4); p.setUserRatingCount(800); p.setRecommendedDuration(60);
        return p;
    }

    @Test
    void junkNamesAndUnreviewedSightsAreNotVisitCandidates() {
        for (String name : List.of("Himeji Station north crowd exchange square A", "Original floor tiles along these streets",
                "姫路駅北駅前広場", "Farm-Fresh Market Yottette", "JAPANKART Osaka Branch", "시영 주차장",
                "오카야마역 광장", "도고온센 역전 광장", "JR 하카타 에키마에 광장", "시청 광장", "선포트 다카마쓰 다목적 광장", "ビーフィットネスJR和歌山駅前店")) {
            Place p = sight("j-" + name.hashCode(), name, "히메지", 34.83, 134.69);
            assertFalse(engine.isVisitCandidate(p), name);
        }
        Place plaza = sight("pz", "오카야마역 광장", "오카야마", 34.66, 133.92);
        plaza.setCategory("공원");
        assertFalse(engine.isVisitCandidate(plaza), "분류가 공원이어도 역 광장은 거른다");
        Place english = sight("pe", "Okayama Station East Square", "오카야마", 34.66, 133.92);
        assertFalse(engine.isVisitCandidate(english), "영어 이름의 역 광장");
        Place quiet = sight("q", "작은 신사", "히메지", 34.83, 134.69);
        quiet.setUserRatingCount(3);
        assertFalse(engine.isVisitCandidate(quiet), "리뷰 3개뿐인 관광지");
        Place castle = sight("c", "히메지 성", "히메지", 34.839, 134.694);
        assertTrue(engine.isVisitCandidate(castle));
        Place unknownReviews = sight("u", "옛 거리", "히메지", 34.83, 134.69);
        unknownReviews.setUserRatingCount(null);
        assertTrue(engine.isVisitCandidate(unknownReviews), "리뷰 수를 모르면 거르지 않는다");
    }

    @Test
    void saunaIsNotRecommendedAsLodging() {
        assertTrue(JunkPlaces.saunaOnly(TestPlaces.place("s", "Kobe Sauna & Spa", "고베", 34.69, 135.19, "숙소", null, TestPlaces.H_24)));
        assertFalse(JunkPlaces.saunaOnly(TestPlaces.place("h", "Hotel Spa Resort Kobe", "고베", 34.69, 135.19, "숙소", null, TestPlaces.H_24)));
    }

    @Test
    void longMoveDayGoesToTheNewCityFirst() {
        // 1일차 교토 숙소 → 2일차 이세(약 110km). 교토에 점수 높은 곳이 많아도 2일차는 이세부터 간다
        PlanRequest req = new PlanRequest();
        LocalDate start = LocalDate.of(2026, 12, 1);
        req.setStartDate(start); req.setEndDate(start.plusDays(2));
        req.setThemes(new ArrayList<>(List.of("관광")));
        req.setCompanion("혼자"); req.setTransportation("도보 및 대중교통");
        req.setCities(new ArrayList<>(List.of("교토", "이세")));
        List<Place> all = new ArrayList<>();
        for (int i = 0; i < 12; i++) { var k = sight("k" + i, "교토 명소 " + i, "교토", 35.00 + i * 0.004, 135.76 + (i % 3) * 0.004); k.setRating(4.8); k.setUserRatingCount(30000); all.add(k); }
        for (int i = 0; i < 3; i++) { var s = sight("i" + i, "이세 명소 " + i, "이세", 34.46 + i * 0.003, 136.72 + (i % 3) * 0.003); s.setRating(4.0); s.setUserRatingCount(40); s.setOpeningHours(TestPlaces.H_10_22); all.add(s); }
        PlanService.TripInput in = new PlanService.TripInput();
        in.request = req; in.candidates = all;
        in.dayCities = List.of("교토", "이세", "이세");
        in.lodgingByNight.put(1, TestPlaces.place("hk", "교토 호텔", "교토", 35.01, 135.765, "숙소", null, TestPlaces.H_24));
        in.lodgingByNight.put(2, TestPlaces.place("hi", "이세 호텔", "이세", 34.47, 136.725, "숙소", null, TestPlaces.H_24));
        var plan = engine.planTrip(in);
        var day2 = plan.getDays().get(1);
        var firstVisit = day2.getItems().stream().filter(x -> x.getType() == PlanService.SimulatedItinerary.Type.VISIT
                && x.getPlace() != null && !"숙소".equals(x.getPlace().getCategory())).findFirst().orElseThrow();
        assertEquals("이세", firstVisit.getPlace().getCity(), "2일차 첫 방문지는 이세: " + day2.getItems().stream().map(PlanService.SimulatedItinerary::getDisplayName).toList());
        assertTrue(day2.getItems().stream().noneMatch(x -> x.getPlace() != null && "교토".equals(x.getPlace().getCity()) && !"숙소".equals(x.getPlace().getCategory())));
    }

    @Test
    void longTravelWarningsBecomeOneLine() {
        List<String> w = new ArrayList<>(List.of("다른 안내"));
        for (int d : new int[]{3, 1, 9, 30, 33}) w.add("Day " + d + ": 이동에만 약 " + (200 + d) + "분이 듭니다. 숙소와 방문지, 또는 방문지 사이가 멉니다.");
        PlanService.condenseLongTravelWarnings(w);
        assertEquals(2, w.size(), w.toString());
        assertTrue(w.get(1).startsWith("이동 시간이 긴 날이 5일 있습니다(1일차, 3일차, 9일차, 30일차, 33일차, 가장 긴 날 약 3시간 53분)"), w.get(1));
    }

    @Test
    void transitTripSkipsPlacesReachableOnlyByLongTaxi() throws Exception {
        // 산속 온천은 택시로만 50분: 대중교통 여행이면 넣지 않는다
        PlanService eng = new PlanService();
        var rail = new RailRouteService(null, null, null, null, null, null, null, null) {
            @Override public com.travel.planner.dto.TransitLegDto leg(double fLat, double fLng, String fn, double tLat, double tLng, String tn,
                                                                     String mode, int est, java.time.LocalDate date, Integer dep) {
                var leg = new com.travel.planner.dto.TransitLegDto();
                boolean mountain = Math.abs(tLat - 33.60) < 0.01 || Math.abs(fLat - 33.60) < 0.01;
                leg.setMinutes(mountain ? 50 : Math.max(est, 5));
                if (mountain) { leg.setSource("taxi"); leg.setMode("택시"); }
                return leg;
            }
        };
        var field = PlanService.class.getDeclaredField("routeTimes"); field.setAccessible(true); field.set(eng, rail);
        PlanRequest req = new PlanRequest();
        LocalDate start = LocalDate.of(2026, 12, 1);
        req.setStartDate(start); req.setEndDate(start.plusDays(1));
        req.setThemes(new ArrayList<>(List.of("온천"))); req.setCompanion("혼자"); req.setTransportation("도보 및 대중교통");
        req.setCities(new ArrayList<>(List.of("후쿠오카")));
        List<Place> all = new ArrayList<>();
        for (int i = 0; i < 6; i++) all.add(sight("f" + i, "후쿠오카 명소 " + i, "후쿠오카", 33.59 + i * 0.002, 130.40 + i * 0.002));
        Place onsen = TestPlaces.place("on", "산속 온천", "후쿠오카", 33.60, 130.20, "관광지", "온천", TestPlaces.H_9_17);
        onsen.setRating(4.8); onsen.setUserRatingCount(5000); onsen.setRecommendedDuration(90);
        all.add(onsen);
        PlanService.TripInput in = new PlanService.TripInput();
        in.request = req; in.candidates = all; in.dayCities = List.of("후쿠오카", "후쿠오카");
        in.lodgingByNight.put(1, TestPlaces.place("h", "하카타 호텔", "후쿠오카", 33.59, 130.42, "숙소", null, TestPlaces.H_24));
        var plan = eng.planTrip(in);
        assertTrue(plan.getDays().stream().flatMap(d -> d.getItems().stream()).noneMatch(x -> x.getPlace() != null && "on".equals(x.getPlace().getPlaceId())));
    }

    /** 가짜 경로: busLat 근처를 오가면 버스 구간, 그 밖은 JR */
    static RailRouteService fakeRail(double busLat) {
        return new RailRouteService(null, null, null, null, null, null, null, null) {
            @Override public com.travel.planner.dto.TransitLegDto leg(double fLat, double fLng, String fn, double tLat, double tLng, String tn,
                                                                     String mode, int est, java.time.LocalDate date, Integer dep) {
                var leg = new com.travel.planner.dto.TransitLegDto();
                leg.setMinutes(Math.max(est, 5));
                var ride = new com.travel.planner.dto.TransitLegDto.Step();
                ride.setType("승차");
                boolean bus = Math.abs(tLat - busLat) < 0.05 || Math.abs(fLat - busLat) < 0.05;
                ride.setCategory(bus ? "버스" : "JR");
                leg.getSteps().add(ride);
                return leg;
            }
        };
    }

    PlanService.TripPlan dayTrip(double tripLat, double busLat) throws Exception {
        PlanService eng = new PlanService();
        var field = PlanService.class.getDeclaredField("routeTimes"); field.setAccessible(true); field.set(eng, fakeRail(busLat));
        PlanRequest req = new PlanRequest();
        LocalDate start = LocalDate.of(2026, 12, 1);
        req.setStartDate(start); req.setEndDate(start.plusDays(19));     // 20일 투어
        req.setThemes(new ArrayList<>(List.of("관광"))); req.setCompanion("혼자"); req.setTransportation("도보 및 대중교통");
        req.setCities(new ArrayList<>(List.of("오사카", "근교")));
        List<Place> all = new ArrayList<>();
        for (int i = 0; i < 40; i++) all.add(sight("o" + i, "오사카 명소 " + i, "오사카", 34.69 + (i % 6) * 0.004, 135.50 + (i / 6) * 0.004));
        for (int i = 0; i < 12; i++) {
            var p = sight("t" + i, "근교 명소 " + i, "근교", tripLat + (i % 4) * 0.004, 135.20 + (i / 4) * 0.004);
            p.setOpeningHours(TestPlaces.H_10_22);   // 밤까지 여는 실내 명소 (야외는 해 질 녘까지라 시각 비교가 안 된다)
            p.setPlaceType("실내");
            all.add(p);
        }
        PlanService.TripInput in = new PlanService.TripInput();
        in.request = req; in.candidates = all;
        List<String> cities = new ArrayList<>(Collections.nCopies(20, "오사카"));
        cities.set(2, "근교");
        in.dayCities = cities;
        var hotel = TestPlaces.place("h", "오사카 호텔", "오사카", 34.70, 135.50, "숙소", null, TestPlaces.H_24);
        for (int n = 1; n < 20; n++) in.lodgingByNight.put(n, hotel);
        return eng.planTrip(in);
    }

    static int lastSightEnd(PlanService.TripPlan plan, int day) {
        return plan.getDays().get(day - 1).getItems().stream()
                .filter(x -> x.getType() == PlanService.SimulatedItinerary.Type.VISIT && x.getPlace() != null && "관광지".equals(x.getPlace().getCategory()))
                .mapToInt(x -> x.getEndMin() == null ? x.getStartMin() : x.getEndMin()).max().orElse(0);
    }

    @Test
    void dayTripByBusEndsByFivePm() throws Exception {
        var plan = dayTrip(34.80, 34.80);     // 근교 = 버스로 가는 곳
        int end = lastSightEnd(plan, 3);
        assertTrue(end > 0 && end <= 17 * 60, "버스 당일치기는 오후 5시까지: " + end);
    }

    @Test
    void dayTripByRailCanStayIntoTheEvening() throws Exception {
        var plan = dayTrip(34.80, 10.0);      // 근교 = 전철로 가는 곳
        int end = lastSightEnd(plan, 3);
        assertTrue(end > 17 * 60 && end <= 20 * 60, "전철 당일치기는 저녁 8시까지: " + end);
    }
}
