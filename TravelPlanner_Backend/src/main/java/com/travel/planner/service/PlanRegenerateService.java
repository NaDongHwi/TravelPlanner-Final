package com.travel.planner.service;

import com.travel.planner.dto.AiRouteResponse;
import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Accommodation;
import com.travel.planner.entity.Plan;
import com.travel.planner.repository.PlanRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.time.temporal.ChronoUnit;
import java.util.*;

/**
 * 저장된 일정을 같은 조건(고정 일정·숙소·숙박 예산 포함)으로 새로 짠다. 예: 날씨 알림의 "날씨에 맞춰 다시 짜기".
 * 새 일정이 만들어진 뒤에만 예전 일정과 바꾼다(제목·태그를 옮기고 예전 일정을 지움). 실패하면 예전 일정은 그대로다.
 */
@Service
@RequiredArgsConstructor
public class PlanRegenerateService {
    private final PlanRepository plans;
    private final PlanPersistenceService persistence;
    private final PlanGenerationService generator;
    @Autowired(required = false) private HotelBudgetService hotelBudget;
    @Autowired(required = false) private PlanTagService tags;

    /** 다시 짤 때 넘길 것: 생성 조건 + 옮길 제목·태그 */
    public record Source(Long planId, PlanRequest request, String title, List<String> tags, List<String> currentPlaceIds) {
        public Source(Long planId, PlanRequest request, String title, List<String> tags) { this(planId, request, title, tags, List.of()); }
    }

    @Transactional(readOnly = true)
    public Source source(String email, Long planId) {
        Plan plan = plans.findDetailById(planId).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.NOT_FOUND, "일정을 찾을 수 없습니다."));
        if (plan.getUser() == null || email == null || !email.equals(plan.getUser().getEmail()))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인의 일정만 다시 짤 수 있습니다.");
        Map<String, Object> budget = hotelBudget == null ? Map.of() : safeBudget(planId);
        List<String> savedTags = tags == null ? null : tags.tags(planId).orElse(null);
        return new Source(planId, request(plan, persistence.restoreRequest(plan), budget), plan.getTitle(), savedTags, currentPlaceIds(plan));
    }

    /**
     * 지금 일정에 들어 있는 방문지·식당 (숙소·공항·고정 일정·자유 시간 제외)과, 예전에 바꿔 달라고 했던 장소.
     * "다른 장소로 다시 짜기"에서 되도록 피한다.
     */
    static List<String> currentPlaceIds(Plan plan) {
        Set<String> ids = new LinkedHashSet<>();
        if (plan.getItineraries() != null) {
            for (var i : plan.getItineraries()) {
                var p = i.getPlace();
                if (p == null || p.getPlaceId() == null || p.getPlaceId().startsWith("DUMMY_") || PlanService.isLodging(p) || PlanService.isGateway(p)
                        || PlanService.isPseudoCategory(p.getCategory()) || "교통".equals(p.getCategory())) continue;
                ids.add(p.getPlaceId());
            }
        }
        if (plan.getRejectedPlaceIds() != null) {
            for (String id : plan.getRejectedPlaceIds().split(",")) if (!id.isBlank()) ids.add(id.trim());
        }
        return new ArrayList<>(ids);
    }

    private Map<String, Object> safeBudget(Long planId) {
        try { return hotelBudget.settings(planId); } catch (Exception e) { return Map.of(); }
    }

    /** 저장된 일정 → 생성 요청. restoreRequest 에 없는 숙소·숙박 예산·인원을 채운다. */
    static PlanRequest request(Plan plan, PlanRequest base, Map<String, Object> budget) {
        base.setAdults(plan.getAdults());
        List<PlanRequest.AccommodationInput> stays = new ArrayList<>();
        if (plan.getAccommodations() != null) {
            List<Accommodation> sorted = new ArrayList<>(plan.getAccommodations());
            sorted.sort(Comparator.comparing(Accommodation::getCheckIn, Comparator.nullsLast(Comparator.naturalOrder())));
            for (Accommodation a : sorted) {
                if (a.getName() == null || a.getName().isBlank()) continue;
                var stay = new PlanRequest.AccommodationInput();
                stay.setName(a.getName());
                stay.setAddress(a.getAddress());
                if (plan.undated()) {
                    if (a.getCheckIn() != null) stay.setCheckInDay((int) ChronoUnit.DAYS.between(Plan.UNDATED_BASE, a.getCheckIn()) + 1);
                    if (a.getCheckOut() != null) stay.setCheckOutDay((int) ChronoUnit.DAYS.between(Plan.UNDATED_BASE, a.getCheckOut()) + 1);
                } else {
                    stay.setCheckIn(a.getCheckIn());
                    stay.setCheckOut(a.getCheckOut());
                }
                // 사용자가 직접 넣은 숙박비만 그대로 쓴다. 추정 요금은 새로 계산한다.
                if ("user".equals(a.getPriceSource())) stay.setPriceYen(a.getPriceYen());
                stays.add(stay);
            }
        }
        base.setAccommodations(stays.isEmpty() ? null : stays);
        if (budget != null && budget.get("hotelBudgetYen") instanceof Number n) {
            base.setHotelBudgetYen(n.longValue());
            Object mode = budget.get("hotelBudgetMode");
            base.setHotelBudgetMode(mode == null ? null : String.valueOf(mode));
        }
        return base;
    }

    /** 생성 작업 안에서 실행: 새로 짜고, 성공했을 때만 예전 일정과 바꾼다 */
    public AiRouteResponse regenerate(String email, Source source, PlanRequest input) {
        AiRouteResponse response = generator.createPlan(email, input);
        Long created = response.getPlanId();
        if (created == null || created.equals(source.planId())) return response;
        if (source.title() != null && !source.title().isBlank()) {
            try {
                response.setTitle(persistence.renamePlan(email, created, source.title()));
            } catch (Exception e) {
                System.out.println("[다시 짜기] 제목을 옮기지 못함: " + e.getClass().getSimpleName());
            }
        }
        if (tags != null && source.tags() != null) {
            try { tags.replace(email, created, source.tags()); }
            catch (Exception e) { System.out.println("[다시 짜기] 태그를 옮기지 못함: " + e.getClass().getSimpleName()); }
        }
        try {
            persistence.deletePlan(email, source.planId());
        } catch (Exception e) {
            // 예전 일정이 이미 지워졌어도 새 일정은 남긴다
            System.out.println("[다시 짜기] 예전 일정을 지우지 못함: " + e.getClass().getSimpleName());
        }
        return response;
    }
}
