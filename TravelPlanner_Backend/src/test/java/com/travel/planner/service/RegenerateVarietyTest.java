package com.travel.planner.service;

import com.travel.planner.entity.Itinerary;
import com.travel.planner.entity.Place;
import com.travel.planner.entity.Plan;
import com.travel.planner.service.PlanService.DayItem;
import com.travel.planner.service.PlanService.SimulatedItinerary;
import com.travel.planner.service.PlanService.SimulatedItinerary.Type;
import com.travel.planner.service.PlanService.TripPlan;
import com.travel.planner.util.TimeUtil;
import org.junit.jupiter.api.Test;

import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

/** 다시 짜기: 같은 일정이 또 나오지 않는다 (전체를 다른 장소로 / 하루만) */
class RegenerateVarietyTest {
    private final PlanService planService = new PlanService();

    static List<String> visits(TripPlan plan) {
        List<String> ids = new ArrayList<>();
        for (var day : plan.getDays()) for (var item : day.getItems()) if (item.getType() == Type.VISIT) ids.add(item.getPlace().getPlaceId());
        return ids;
    }

    @Test void sameConditionsGiveTheSamePlanButAvoidingCurrentPlacesGivesAMostlyNewOne() {
        TripPlan first = planService.planTrip(PlanServiceTest.osakaTrip(4, "오전", "오후", "관광", "맛집", "쇼핑"));
        TripPlan again = planService.planTrip(PlanServiceTest.osakaTrip(4, "오전", "오후", "관광", "맛집", "쇼핑"));
        assertEquals(visits(first), visits(again));   // 예전 "다시 생성"이 똑같던 이유: 엔진은 같은 입력에 같은 답을 낸다

        var input = PlanServiceTest.osakaTrip(4, "오전", "오후", "관광", "맛집", "쇼핑");
        input.request.setAvoidPlaceIds(visits(first));
        TripPlan different = planService.planTrip(input);
        Set<String> common = new HashSet<>(visits(first));
        common.retainAll(visits(different));
        // 테스트용 장소가 82곳뿐인데도 절반 넘게 바뀐다 (실제 DB 는 훨씬 많다)
        assertTrue(common.size() * 2 < visits(first).size(), "겹치는 곳 " + common.size() + "/" + visits(first).size());
        assertTrue(visits(different).size() >= visits(first).size() - 2, "방문 수가 크게 줄면 안 된다");
        new PlanServiceTest().checkInvariants(different, input);
    }

    /** 저장된 일정처럼 만든다 (줄마다 Itinerary) */
    static Plan saved(TripPlan trip) {
        Plan plan = new Plan();
        plan.setItineraries(new ArrayList<>());
        long id = 1;
        for (var day : trip.getDays()) {
            int seq = 1;
            for (SimulatedItinerary item : day.getItems()) {
                Itinerary row = new Itinerary();
                row.setId(id++);
                row.setDayNumber(day.getDayNumber());
                row.setSequence(seq++);
                Place place = item.getPlace();
                if (place == null) { place = new Place(); place.setPlaceId(item.getType() == Type.MEAL ? "DUMMY_MEAL" : "DUMMY_FREE"); }
                row.setPlace(place);
                row.setTime(TimeUtil.format(item.getStartMin()));
                if (item.getEndMin() != null) row.setEndTime(TimeUtil.format(item.getEndMin()));
                plan.getItineraries().add(row);
            }
        }
        return plan;
    }

    @Test void onlyTheChosenDayChangesAndItKeepsItsHotelAndAvoidsOtherDaysPlaces() {
        var original = PlanServiceTest.osakaTrip(4, "오전", "오후", "관광", "맛집", "쇼핑");
        TripPlan trip = planService.planTrip(original);
        Plan plan = saved(trip);
        plan.setRejectedPlaceIds("T_REJECTED_SOMEWHERE");
        Map<Integer, List<DayItem>> byDay = PlanDayRegenerateService.savedDays(plan);
        assertEquals(Type.START, byDay.get(2).getFirst().type);
        assertEquals(Type.END, byDay.get(2).getLast().type);

        var request = PlanServiceTest.osakaTrip(4, "오전", "오후", "관광", "맛집", "쇼핑").request;
        var in = PlanDayRegenerateService.input(request, 4, 2, byDay, new ArrayList<>(original.candidates), plan.getRejectedPlaceIds());
        assertEquals("HOTEL_NAMBA", in.lodgingByNight.get(1).getPlaceId());
        assertEquals("HOTEL_NAMBA", in.lodgingByNight.get(2).getPlaceId());
        assertNotNull(in.arrivalAirport);
        assertNotNull(in.departureAirport);
        assertTrue(request.getAvoidPlaceIds().contains("T_REJECTED_SOMEWHERE"));

        TripPlan replanned = planService.planTrip(in);
        assertEquals(1, replanned.getDays().size());
        var day = replanned.getDays().getFirst();
        assertEquals(2, day.getDayNumber());
        assertEquals("HOTEL_NAMBA", day.getItems().getFirst().getPlace().getPlaceId());
        assertEquals("HOTEL_NAMBA", day.getItems().getLast().getPlace().getPlaceId());
        assertEquals(9 * 60, day.getItems().getFirst().getStartMin());

        Set<String> otherDays = new HashSet<>();
        Set<String> oldDay2 = new HashSet<>();
        for (var d : trip.getDays()) for (var item : d.getItems()) if (item.getType() == Type.VISIT)
            (d.getDayNumber() == 2 ? oldDay2 : otherDays).add(item.getPlace().getPlaceId());
        List<String> newDay2 = day.getItems().stream().filter(i -> i.getType() == Type.VISIT).map(i -> i.getPlace().getPlaceId()).toList();
        assertTrue(newDay2.size() >= 4, "방문 " + newDay2);
        assertTrue(newDay2.stream().noneMatch(otherDays::contains), "다른 날 장소가 또 들어감 " + newDay2);
        long kept = newDay2.stream().filter(oldDay2::contains).count();
        assertTrue(kept * 2 < newDay2.size(), "그날 장소가 대부분 그대로 " + kept + "/" + newDay2.size());
    }

    @Test void currentPlacesToAvoidSkipHotelsAirportsAndPlaceholders() {
        TripPlan trip = planService.planTrip(PlanServiceTest.osakaTrip(3, "오전", "오후", "관광", "맛집"));
        Plan plan = saved(trip);
        plan.setRejectedPlaceIds("X1, X2");
        List<String> ids = PlanRegenerateService.currentPlaceIds(plan);
        assertFalse(ids.contains("HOTEL_NAMBA"));
        assertTrue(ids.stream().noneMatch(id -> id.startsWith("DUMMY_") || id.startsWith(com.travel.planner.util.AirportDirectory.PLACE_ID_PREFIX)), ids.toString());
        assertTrue(ids.containsAll(List.of("X1", "X2")));
        assertTrue(ids.containsAll(visits(trip)));
    }

    @Test void lastDayReplanStillReachesTheAirportInTime() {
        var original = PlanServiceTest.osakaTrip(3, "오전", "15:00", "관광", "맛집");
        TripPlan trip = planService.planTrip(original);
        var byDay = PlanDayRegenerateService.savedDays(saved(trip));
        var request = PlanServiceTest.osakaTrip(3, "오전", "15:00", "관광", "맛집").request;
        TripPlan replanned = planService.planTrip(PlanDayRegenerateService.input(request, 3, 3, byDay, new ArrayList<>(original.candidates), null));
        var last = replanned.getDays().getFirst().getItems().getLast();
        assertEquals(Type.END, last.getType());
        assertTrue(PlanService.isAirport(last.getPlace()));
        assertTrue(last.getStartMin() <= 13 * 60, "공항 도착 " + last.getTime());
    }
}
