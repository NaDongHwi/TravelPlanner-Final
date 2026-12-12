package com.travel.planner.service;

import com.travel.planner.service.PlanService.SimulatedItinerary;
import com.travel.planner.service.PlanService.SimulatedItinerary.Type;
import com.travel.planner.service.PlanService.TripPlan;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/** 새벽·한밤 입국과 출국: 오류를 내지 않고, 실제 여행자들이 하는 방법(공항 휴식·택시·심야버스·공항 근처 숙소)으로 짠다 */
class FlightEdgeTimesTest {
    private final PlanService planService = new PlanService();
    /** 저장 직전 검사에 쓰는 이동 정보 (실제 노선 자료 없이 엔진의 이동 시간을 그대로 쓴다) */
    private final RailRouteService noTransitData = new RailRouteService(null, null, null, null, null, null, null, null) {
        @Override public com.travel.planner.dto.TransitLegDto leg(double fromLat, double fromLng, String fromName, double toLat, double toLng, String toName,
                String transportation, int scheduleMinutes, LocalDate date, Integer departMinute) { return null; }
    };

    private TripPlan plan(int days, String in, String out, List<String> warnings) {
        var trip = PlanServiceTest.osakaTrip(days, in, out, "관광", "맛집");
        TripPlan plan = planService.planTrip(trip);
        TimelineConsistency.repair(plan.getDays(), noTransitData, trip.request, warnings);
        warnings.addAll(plan.getWarnings());
        return plan;
    }

    @Test void lateNightArrivalGoesStraightToTheHotelWithAdviceInsteadOfAnError() {
        var warnings = new ArrayList<String>();
        TripPlan plan = plan(3, "23:30", "오후", warnings);
        var day1 = plan.getDays().get(0).getItems();
        assertEquals(List.of(Type.START, Type.END), day1.stream().map(SimulatedItinerary::getType).toList());
        assertTrue(warnings.stream().anyMatch(w -> w.contains("심야버스") && w.contains("택시")), warnings.toString());
        // 다음 날은 평소처럼 9시에 시작
        assertEquals(9 * 60, plan.getDays().get(1).getItems().get(0).getStartMin());
    }

    @Test void eveningArrivalPastThePreferredEndIsNotAnError() {
        var warnings = new ArrayList<String>();
        TripPlan plan = plan(3, "21:00", "오후", warnings);
        assertEquals(Type.END, plan.getDays().get(0).getItems().getLast().getType());
        assertTrue(warnings.stream().anyMatch(w -> w.contains("1일차는 늦은 입국")), warnings.toString());
    }

    @Test void earlyMorningArrivalRestsAtTheAirportUntilTheDayStarts() {
        var warnings = new ArrayList<String>();
        TripPlan plan = plan(3, "05:30", "오후", warnings);
        var day1 = plan.getDays().get(0).getItems();
        SimulatedItinerary rest = day1.get(1);
        assertEquals(Type.FREE, rest.getType());
        assertTrue(rest.getDisplayName().contains("아침 식사"), rest.getDisplayName());
        assertEquals(7 * 60, rest.getStartMin());
        assertEquals(9 * 60, rest.getEndMin());
        // 쉬는 동안 관광지에 가지 않는다
        assertTrue(day1.stream().filter(i -> i.getType() == Type.VISIT).allMatch(i -> i.getStartMin() >= 9 * 60));
    }

    @Test void arrivalBeforeTheFirstTrainWaitsForIt() {
        TripPlan plan = plan(3, "01:00", "오후", new ArrayList<>());
        SimulatedItinerary rest = plan.getDays().get(0).getItems().get(1);
        assertEquals(Type.FREE, rest.getType());
        assertTrue(rest.getDisplayName().startsWith("첫차 전"), rest.getDisplayName());
    }

    @Test void afterMidnightDepartureMeansTheLastNight() {
        var warnings = new ArrayList<String>();
        TripPlan plan = plan(3, "오후", "00:30", warnings);
        var last = plan.getDays().get(2).getItems();
        // 마지막 날도 관광하고, 밤 22:30(00:30 - 2시간)까지 공항에 도착한다
        assertTrue(last.stream().anyMatch(i -> i.getType() == Type.VISIT));
        assertTrue(last.getLast().getStartMin() <= 22 * 60 + 30, "공항 도착 " + last.getLast().getTime());
        assertTrue(last.getLast().getStartMin() >= 18 * 60, "공항 도착 " + last.getLast().getTime());
        assertTrue(warnings.stream().anyMatch(w -> w.contains("자정을 넘겨")), warnings.toString());
        assertEquals(24 * 60 + 30, PlanService.takeoffMinutes("00:30"));
        assertEquals(4 * 60, PlanService.takeoffMinutes("04:00"));
    }

    @Test void earlyDepartureLeavesAtNightByTaxiInsteadOfFailing() {
        var warnings = new ArrayList<String>();
        TripPlan plan = plan(3, "오후", "04:00", warnings);
        var last = plan.getDays().get(2).getItems();
        assertEquals(Type.START, last.getFirst().getType());
        assertTrue(last.getFirst().getStartMin() >= 0, last.getFirst().getTime());
        assertTrue(warnings.stream().anyMatch(w -> w.contains("택시")), warnings.toString());
    }

    /** 어떤 시각을 넣어도 일정 만들기·저장 직전 검사가 실패하지 않는다 */
    @Test void everyHourOfArrivalAndDepartureProducesAPlan() {
        for (int days : new int[]{2, 3}) {
            for (int h = 0; h < 24; h++) {
                for (String m : new String[]{"00", "30"}) {
                    String t = String.format("%02d:%s", h, m);
                    assertDoesNotThrow(() -> plan(days, t, "오후", new ArrayList<>()), "입국 " + t + ", " + days + "일");
                    assertDoesNotThrow(() -> plan(days, "오후", t, new ArrayList<>()), "출국 " + t + ", " + days + "일");
                }
            }
            for (String[] pair : new String[][]{{"00:30", "05:00"}, {"05:00", "23:30"}, {"23:30", "06:00"}, {"22:00", "00:30"}, {"01:00", "01:00"}}) {
                assertDoesNotThrow(() -> plan(days, pair[0], pair[1], new ArrayList<>()), pair[0] + " → " + pair[1] + ", " + days + "일");
            }
        }
    }
}
