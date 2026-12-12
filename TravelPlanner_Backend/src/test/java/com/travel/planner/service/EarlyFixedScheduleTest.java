package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.service.PlanService.SimulatedItinerary;
import com.travel.planner.service.PlanService.SimulatedItinerary.Type;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/** 고정 일정이 하루 시작 직후라 실제 이동 시간으로 늦을 때: 실패 대신 일찍 나서거나 앞 방문지를 뺀다 */
class EarlyFixedScheduleTest {
    static RailRouteService rail(int minutes) {
        return new RailRouteService(null, null, null, null, null, null, null, null) {
            @Override public com.travel.planner.dto.TransitLegDto leg(double fLat, double fLng, String fn, double tLat, double tLng, String tn,
                                                                     String mode, int est, LocalDate date, Integer dep) {
                var leg = new com.travel.planner.dto.TransitLegDto();
                leg.setMinutes(Math.abs(tLat - 35.71) < 0.001 ? minutes : 15);
                return leg;
            }
        };
    }

    static PlanService.TripPlan days(SimulatedItinerary... dayTwo) {
        var hotel = TestPlaces.place("h", "요코하마 호텔", "요코하마", 35.45, 139.63, "숙소", null, TestPlaces.H_24);
        var plan = new PlanService.TripPlan();
        var d1 = new PlanService.DayPlan(1, LocalDate.of(2026, 11, 11), "요코하마");
        d1.getItems().add(new SimulatedItinerary(Type.END, hotel, null, 20 * 60, null, 0, hotel.getLatitude(), hotel.getLongitude()));
        var d2 = new PlanService.DayPlan(2, LocalDate.of(2026, 11, 12), "도쿄");
        d2.getItems().addAll(List.of(dayTwo));
        var d3 = new PlanService.DayPlan(3, LocalDate.of(2026, 11, 13), "도쿄");
        d3.getItems().add(new SimulatedItinerary(Type.START, hotel, null, 9 * 60, 9 * 60, 0, hotel.getLatitude(), hotel.getLongitude()));
        plan.getDays().addAll(List.of(d1, d2, d3));
        return plan;
    }

    @Test
    void leavesEarlierWhenTheFixedScheduleIsRightAfterTheUsualStart() {
        var hotel = TestPlaces.place("h", "요코하마 호텔", "요코하마", 35.45, 139.63, "숙소", null, TestPlaces.H_24);
        var tree = new SimulatedItinerary(Type.FIXED, null, "도쿄 스카이트리", 10 * 60, 12 * 60, 60, 35.71, 139.81);
        var plan = days(new SimulatedItinerary(Type.START, hotel, null, 9 * 60, 9 * 60, 0, hotel.getLatitude(), hotel.getLongitude()), tree,
                new SimulatedItinerary(Type.END, hotel, null, 20 * 60, null, 60, hotel.getLatitude(), hotel.getLongitude()));
        List<String> warnings = new ArrayList<>();
        TimelineConsistency.repair(plan.getDays(), rail(80), new PlanRequest(), warnings);   // 실제로는 80분 걸린다
        var items = plan.getDays().get(1).getItems();
        assertEquals(Type.START, items.get(0).getType());
        assertTrue(items.get(0).getStartMin() <= 10 * 60 - 80, "10시 고정 일정에 맞춰 일찍 나선다: " + items.get(0).getStartMin());
        assertEquals(10 * 60, items.get(1).getStartMin());
        assertTrue(warnings.stream().anyMatch(w -> w.contains("숙소를 나섭니다")), warnings.toString());
    }

    @Test
    void dropsAnEarlierVisitInsteadOfFailing() {
        var hotel = TestPlaces.place("h", "요코하마 호텔", "요코하마", 35.45, 139.63, "숙소", null, TestPlaces.H_24);
        var cafe = TestPlaces.place("c", "카페", "요코하마", 35.46, 139.63, "관광지", "관광", TestPlaces.H_24);
        var tree = new SimulatedItinerary(Type.FIXED, null, "도쿄 스카이트리", 10 * 60, 12 * 60, 30, 35.71, 139.81);
        var plan = days(new SimulatedItinerary(Type.START, hotel, null, 9 * 60, 9 * 60, 0, hotel.getLatitude(), hotel.getLongitude()),
                new SimulatedItinerary(Type.VISIT, cafe, null, 9 * 60 + 15, 9 * 60 + 30, 15, cafe.getLatitude(), cafe.getLongitude()), tree,
                new SimulatedItinerary(Type.END, hotel, null, 20 * 60, null, 60, hotel.getLatitude(), hotel.getLongitude()));
        TimelineConsistency.repair(plan.getDays(), rail(70), new PlanRequest(), new ArrayList<>());
        var items = plan.getDays().get(1).getItems();
        assertTrue(items.stream().noneMatch(x -> x.getPlace() != null && "c".equals(x.getPlace().getPlaceId())), "늦게 만드는 앞 방문지는 뺀다");
        assertEquals(10 * 60, items.stream().filter(x -> x.getType() == Type.FIXED).findFirst().orElseThrow().getStartMin());
    }
}
