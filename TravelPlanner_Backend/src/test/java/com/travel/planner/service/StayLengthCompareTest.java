package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import com.travel.planner.util.JapanCities;
import com.travel.planner.util.PlaceKind;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

/** 장기 투어 품질 비교용 (값만 찍는다): 도시 수, 도시별 일수, 빈 날·볼거리 1곳뿐인 날, 이동이 4시간 넘는 날 */
class StayLengthCompareTest {
    static final Set<String> BIG = Set.of("도쿄", "오사카", "교토", "삿포로", "후쿠오카", "나고야", "요코하마", "히로시마", "센다이");
    static final Set<String> MID = Set.of("고베", "나라", "가나자와", "하코다테", "히메지", "오카야마", "구라시키", "와카야마", "이세", "다카마쓰", "마쓰야마", "오쓰", "도쿠시마", "고치", "마쓰에");

    static int sightsFor(String c) { return BIG.contains(c) ? 90 : MID.contains(c) ? 28 : 7; }

    void run(String first, int days, String in) {
        LocalDate start = LocalDate.of(2026, 11, 3);
        Map<String, Long> counts = new HashMap<>();
        for (String c : List.of("도쿄", "오사카", "교토", "삿포로", "후쿠오카", "나고야", "요코하마", "히로시마", "센다이")) counts.put(c, 300L);
        PlanService engine = new PlanService();
        // 표의 모든 도시에 DB 장소 수를 준다 (대도시 300, 관광 도시 90, 그 밖 25)
        for (String c : new ArrayList<>(allCityNames())) counts.putIfAbsent(c, MID.contains(c) ? 90L : 25L);
        List<String> cities = JapanCities.expandForTour(List.of(first), days, in, null, counts, start);
        PlanRequest req = new PlanRequest();
        req.setStartDate(start); req.setEndDate(start.plusDays(days - 1L));
        req.setThemes(new ArrayList<>(List.of("관광", "사진", "문화")));
        req.setCompanion("혼자"); req.setTransportation("도보 및 대중교통");
        req.setInCity(in); req.setInTime("11:00"); req.setExcludeSuburbs(false);
        req.setCities(new ArrayList<>(cities));
        List<Place> all = new ArrayList<>();
        for (String c : cities) all.addAll(TourSimulationTest.placesFor(c, sightsFor(c), Math.max(12, sightsFor(c) / 2)));
        Map<String, double[]> centers = engine.cityCenters(all, cities);
        List<String> blocks = engine.assignDayCities(req, days, centers, null, null, new HashMap<>(), engine.sightMinutesByCity(req, all), true);
        var hub = com.travel.planner.util.HubPlan.build(blocks, centers);
        List<String> dayCities = hub.dayCities, nightCities = hub.nightCities;
        PlanService.TripInput input = new PlanService.TripInput();
        input.request = req; input.candidates = all; input.dayCities = dayCities;
        for (int night = 1; night < days; night++) {
            String nc = nightCities.get(night - 1);
            double[] p = centers.get(nc);
            input.lodgingByNight.put(night, TestPlaces.place("H-" + nc, nc + " 호텔", nc, p[0], p[1], "숙소", null, TestPlaces.H_24));
        }
        var plan = engine.planTrip(input);
        Map<String, Integer> per = new LinkedHashMap<>();
        for (String c : dayCities) per.merge(c, 1, Integer::sum);
        int empty = 0, thin = 0, longTravel = 0, moves = 0;
        for (int d = 0; d < plan.getDays().size(); d++) {
            var day = plan.getDays().get(d);
            long sights = day.getItems().stream().filter(i -> i.getType() == PlanService.SimulatedItinerary.Type.VISIT && i.getPlace() != null
                    && !PlaceKind.of(i.getPlace()).isFood() && !"숙소".equals(i.getPlace().getCategory())).count();
            if (sights == 0) { empty++; System.out.println("COMPARE-EMPTY d" + (d + 1) + " " + dayCities.get(d) + " night=" + (d > 0 ? nightCities.get(d - 1) : "-") + ">" + nightCities.get(d) + " " + day.getItems().stream().map(i -> i.getDisplayName() + "@" + i.getStartMin()).toList()); } else if (sights == 1) thin++;
            int travel = day.getItems().stream().mapToInt(PlanService.SimulatedItinerary::getTravelMinutes).sum();
            if (travel > 240) longTravel++;
            if (d > 0 && !Objects.equals(nightCities.get(d), nightCities.get(d - 1))) moves++;
        }
         System.out.println("COMPARE " + first + days + " cities=" + cities.size() + " hotelMoves=" + moves + " empty=" + empty + " thin=" + thin + " longTravel=" + longTravel + " per=" + per + " hubs=" + hub.satellites);
    }

    static Collection<String> allCityNames() {
        List<String> names = new ArrayList<>();
        for (String c : List.of("고베", "나라", "가나자와", "하코다테", "히메지", "오카야마", "구라시키", "와카야마", "이세", "다카마쓰", "마쓰야마", "오쓰", "도쿠시마", "고치", "마쓰에",
                "사카이", "요시노", "아스카", "우지", "히코네", "나가하마", "기후", "이누야마", "게로", "다카야마", "시라카와고", "아와지", "나루토", "도요오카", "돗토리", "하마마쓰", "시즈오카", "누마즈", "이마바리"))
            names.add(c);
        return names;
    }

    @Test void osakaThreeMonths() { run("오사카", 91, "간사이국제공항"); }
    @Test void tokyoOneMonth() { run("도쿄", 30, "나리타공항"); }
}
