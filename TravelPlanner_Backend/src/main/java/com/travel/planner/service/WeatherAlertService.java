package com.travel.planner.service;

import com.travel.planner.entity.Itinerary;
import com.travel.planner.entity.Place;
import com.travel.planner.entity.Plan;
import com.travel.planner.repository.PlanRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.function.BiFunction;

/**
 * 앱의 날씨 알림(아침·저녁 정한 시각)에 보여 줄 내용.
 * 오늘부터 5일 안의 여행 날짜 중, 그날 실제로 가는 곳에 비·눈 예보(강수확률 50% 이상)가 있는 날만 돌려준다.
 * 앱은 이 목록을 받아 가장 가까운 날 한 건을 알림으로 띄운다.
 */
@Service
@RequiredArgsConstructor
public class WeatherAlertService {
    static final int DAYS_AHEAD = 5;
    /** 알림 내용을 믿고 쓸 수 있는 시간 (앱은 이보다 오래된 저장본은 쓰지 않는다) */
    static final long VALID_HOURS = 12;
    private static final ZoneId JST = ZoneId.of("Asia/Tokyo");

    private final PlanRepository plans;
    private final WeatherService weather;
    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private PlanWeatherSnapshotService snapshots;

    public List<Map<String, Object>> alertsFor(String email) {
        LocalDate today = LocalDate.now(JST);
        List<Plan> detailed = new ArrayList<>();
        for (Plan plan : plans.findAllByUserEmail(email)) {
            if (!upcoming(plan, today)) continue;
            plans.findDetailById(plan.getId()).ifPresent(detailed::add);
        }
        Map<Long, Map<LocalDate, Boolean>> reflected = new HashMap<>();
        return alerts(detailed, today, Instant.now(), weather::getDailyOutlook,
                (planId, date) -> snapshots != null && Boolean.TRUE.equals(
                        reflected.computeIfAbsent(planId, snapshots::load).get(date)));
    }

    static boolean upcoming(Plan plan, LocalDate today) {
        return !plan.undated() && plan.getStartDate() != null && plan.getEndDate() != null
                && !plan.getEndDate().isBefore(today) && !plan.getStartDate().isAfter(today.plusDays(DAYS_AHEAD));
    }

    /** 순수 계산부 (테스트용): 일정 목록 + 예보 조회 함수 → 알림 목록. 같은 지역 예보는 한 번만 묻는다. */
    static List<Map<String, Object>> alerts(List<Plan> plans, LocalDate today, Instant now,
                                            BiFunction<Double, Double, Map<LocalDate, WeatherService.DayOutlook>> outlook) {
        return alerts(plans, today, now, outlook, (planId, date) -> false);
    }

    /** rainReflected: 일정을 만들 때 그날 비 예보를 이미 반영했는지. 반영한 날은 다시 짜자고 묻지 않는다. */
    static List<Map<String, Object>> alerts(List<Plan> plans, LocalDate today, Instant now,
                                            BiFunction<Double, Double, Map<LocalDate, WeatherService.DayOutlook>> outlook,
                                            java.util.function.BiPredicate<Long, LocalDate> rainReflected) {
        List<Map<String, Object>> result = new ArrayList<>();
        Map<String, Map<LocalDate, WeatherService.DayOutlook>> asked = new HashMap<>();
        for (Plan plan : plans) {
            if (!upcoming(plan, today)) continue;
            LocalDate from = plan.getStartDate().isBefore(today) ? today : plan.getStartDate();
            LocalDate to = plan.getEndDate().isAfter(today.plusDays(DAYS_AHEAD)) ? today.plusDays(DAYS_AHEAD) : plan.getEndDate();
            for (LocalDate date = from; !date.isAfter(to); date = date.plusDays(1)) {
                int day = (int) ChronoUnit.DAYS.between(plan.getStartDate(), date) + 1;
                Place place = firstPlace(plan, day);
                if (place == null) continue;
                String key = Math.round(place.getLatitude() * 20) + ":" + Math.round(place.getLongitude() * 20);
                var days = asked.computeIfAbsent(key, k -> outlook.apply(place.getLatitude(), place.getLongitude()));
                WeatherService.DayOutlook o = days == null ? null : days.get(date);
                if (o == null || !o.rainy() || rainReflected.test(plan.getId(), date)) continue;
                Map<String, Object> alert = new LinkedHashMap<>();
                alert.put("planId", plan.getId());
                alert.put("title", plan.getTitle() == null ? "여행" : plan.getTitle());
                alert.put("date", date.toString());
                alert.put("city", place.getCity() == null ? "" : place.getCity());
                alert.put("precipitationProbability", o.precipitationProbability());
                alert.put("description", o.description().isBlank() ? "비 예보" : o.description());
                alert.put("fetchedAt", now.toString());
                alert.put("validUntil", now.plus(VALID_HOURS, ChronoUnit.HOURS).toString());
                result.add(alert);
            }
        }
        result.sort(Comparator.comparing(a -> String.valueOf(a.get("date"))));
        return result;
    }

    /** 그날 실제로 가는 첫 장소 (공항·자유시간 같은 가짜 장소와 좌표 없는 곳은 건너뛴다) */
    static Place firstPlace(Plan plan, int day) {
        if (plan.getItineraries() == null) return null;
        return plan.getItineraries().stream()
                .filter(i -> i.getDayNumber() != null && i.getDayNumber() == day)
                .sorted(Comparator.comparing(Itinerary::getSequence, Comparator.nullsLast(Comparator.naturalOrder())))
                .map(Itinerary::getPlace)
                .filter(p -> p != null && p.getLatitude() != null && p.getLongitude() != null)
                .filter(p -> !PlanService.isPseudoCategory(p.getCategory()) && !PlanService.isGateway(p))
                .findFirst().orElse(null);
    }
}
