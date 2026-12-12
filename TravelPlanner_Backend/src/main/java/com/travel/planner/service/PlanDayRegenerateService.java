package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Itinerary;
import com.travel.planner.entity.Place;
import com.travel.planner.entity.Plan;
import com.travel.planner.repository.PlaceRepository;
import com.travel.planner.repository.PlanRepository;
import com.travel.planner.service.PlanService.DayItem;
import com.travel.planner.service.PlanService.SimulatedItinerary;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.util.*;

/**
 * "이 날만 다시 짜기": 저장된 일정에서 하루만 새로 짠다.
 *
 * 그날의 출발·도착(공항·숙소)과 고정 일정, 다른 날 일정은 그대로 둔다. 다른 날에 들어간 장소는 후보에서 빼고(중복 방지),
 * 그날 지금 들어 있던 장소는 점수를 낮춰 되도록 다른 곳이 들어가게 한다. 새로 짠 하루가 저장된 뒤에만 예전 하루와 바뀐다.
 */
@Service
@RequiredArgsConstructor
public class PlanDayRegenerateService {
    private final PlanRepository plans;
    private final PlaceRepository places;
    private final PlanService planService;
    private final PlanPersistenceService persistence;
    @Autowired(required = false) private RailRouteService routes;
    @Autowired(required = false) private PlaceDescriptionService descriptions;
    @Autowired(required = false) private PlaceNameService names;

    /** @return 새 일정에 대한 안내 문구 (경고 포함) */
    @Transactional
    public List<String> regenerateDay(String email, Long planId, int dayNumber) {
        Plan plan = plans.findDetailById(planId).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.NOT_FOUND, "일정을 찾을 수 없습니다."));
        if (plan.getUser() == null || email == null || !email.equals(plan.getUser().getEmail()))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인의 일정만 다시 짤 수 있습니다.");
        int totalDays = plan.totalDays();
        if (dayNumber < 1 || dayNumber > totalDays)
            throw new IllegalArgumentException("일차가 여행 기간(1~" + totalDays + "일차)을 벗어납니다: " + dayNumber);

        Map<Integer, List<DayItem>> byDay = savedDays(plan);
        if (!byDay.containsKey(dayNumber)) throw new IllegalArgumentException(dayNumber + "일차 일정을 찾지 못했습니다.");
        PlanRequest request = persistence.restoreRequest(plan);
        List<Place> pool = places.findByCityIn(request.getCities());
        PlanService.TripInput in = input(request, totalDays, dayNumber, byDay, pool, plan.getRejectedPlaceIds());

        PlanService.TripPlan result = planService.planTrip(in);
        if (result.getDays().size() != 1) throw new PlanGenerationException(dayNumber + "일차 일정을 다시 짜지 못했습니다.");
        List<String> warnings = new ArrayList<>(result.getWarnings());
        if (routes != null) TimelineConsistency.repair(result.getDays(), totalDays, routes, request, warnings);
        List<SimulatedItinerary> items = result.getDays().getFirst().getItems();

        List<Place> shown = new ArrayList<>();
        for (SimulatedItinerary item : items) if (item.getPlace() != null) shown.add(item.getPlace());
        if (descriptions != null) descriptions.fillMissing(shown);
        if (names != null) names.fillMissing(shown);
        persistence.replaceDay(plan, dayNumber, items);
        plans.save(plan);
        return warnings;
    }

    /** 저장된 일정 → 일차별 줄 (화면 순서대로) */
    static Map<Integer, List<DayItem>> savedDays(Plan plan) {
        Map<Integer, List<Itinerary>> rows = new TreeMap<>();
        for (Itinerary i : plan.getItineraries()) {
            if (i.getDayNumber() == null) continue;
            rows.computeIfAbsent(i.getDayNumber(), d -> new ArrayList<>()).add(i);
        }
        Map<Integer, List<DayItem>> days = new TreeMap<>();
        rows.forEach((day, list) -> {
            list.sort(Comparator.comparing(Itinerary::getSequence));
            days.put(day, PlanReplaceService.toDayItems(list));
        });
        return days;
    }

    /**
     * 하루만 짜는 엔진 입력. 출발·도착 지점과 일차별 도시는 저장된 일정에서 그대로 가져온다.
     *  - 다른 날에 들어간 장소: 후보에서 뺀다 (같은 곳이 두 번 들어가지 않게)
     *  - 그날 있던 장소와 예전에 바꿔 달라고 했던 장소: 점수를 낮춘다 (avoidPlaceIds)
     */
    static PlanService.TripInput input(PlanRequest request, int totalDays, int dayNumber, Map<Integer, List<DayItem>> byDay,
                                       List<Place> pool, String rejectedIds) {
        Set<String> otherDays = new HashSet<>();
        Set<String> avoid = new LinkedHashSet<>();
        byDay.forEach((day, items) -> {
            for (DayItem item : items) {
                if (item.type != SimulatedItinerary.Type.VISIT || item.place == null || item.place.getPlaceId() == null) continue;
                (day == dayNumber ? avoid : otherDays).add(item.place.getPlaceId());
            }
        });
        if (rejectedIds != null) for (String id : rejectedIds.split(",")) if (!id.isBlank()) avoid.add(id.trim());
        List<String> requested = request.getAvoidPlaceIds() == null ? new ArrayList<>() : new ArrayList<>(request.getAvoidPlaceIds());
        requested.addAll(avoid);
        request.setAvoidPlaceIds(requested);

        PlanService.TripInput in = new PlanService.TripInput();
        in.request = request;
        in.candidates = new ArrayList<>(pool.stream().filter(p -> !otherDays.contains(p.getPlaceId())).toList());
        in.onlyDay = dayNumber;
        in.progressLabel = dayNumber + "일차를 다시 짜고 있습니다";
        List<String> cities = new ArrayList<>();
        boolean allCities = true;
        for (int day = 1; day <= totalDays; day++) {
            List<DayItem> items = byDay.getOrDefault(day, List.of());
            Place start = items.isEmpty() || items.getFirst().type != SimulatedItinerary.Type.START ? null : items.getFirst().place;
            Place end = items.isEmpty() || items.getLast().type != SimulatedItinerary.Type.END ? null : items.getLast().place;
            if (day == 1 && PlanService.isGateway(start)) in.arrivalAirport = start;
            if (day == totalDays && PlanService.isGateway(end)) in.departureAirport = end;
            if (day < totalDays && PlanService.isLodging(end)) in.lodgingByNight.put(day, end);
            if (day > 1 && !in.lodgingByNight.containsKey(day - 1) && PlanService.isLodging(start)) in.lodgingByNight.put(day - 1, start);
            String city = dominantCity(items);
            if (city == null) allCities = false;
            cities.add(city);
        }
        if (allCities) in.dayCities = cities;
        return in;
    }

    private static String dominantCity(List<DayItem> items) {
        Map<String, Integer> counts = new LinkedHashMap<>();
        for (DayItem item : items) {
            if (item.type == SimulatedItinerary.Type.VISIT && item.place != null && item.place.getCity() != null)
                counts.merge(item.place.getCity(), 1, Integer::sum);
        }
        return counts.entrySet().stream().max(Map.Entry.comparingByValue()).map(Map.Entry::getKey).orElse(null);
    }
}
