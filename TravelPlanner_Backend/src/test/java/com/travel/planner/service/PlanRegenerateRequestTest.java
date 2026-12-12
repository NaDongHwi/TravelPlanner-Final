package com.travel.planner.service;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Accommodation;
import com.travel.planner.entity.Plan;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

/** 다시 짜기: 저장된 숙소·숙박 예산·인원이 새 생성 요청에 그대로 들어가는지 */
class PlanRegenerateRequestTest {
    static Accommodation stay(String name, LocalDate in, LocalDate out, Integer price, String source) {
        var a = new Accommodation();
        a.setName(name); a.setAddress(name + " 주소"); a.setCheckIn(in); a.setCheckOut(out);
        a.setPriceYen(price); a.setPriceSource(source);
        return a;
    }

    @Test
    void datedPlanKeepsLodgingDatesUserPriceAndBudget() {
        var plan = new Plan();
        plan.setStartDate(LocalDate.of(2026, 11, 1));
        plan.setEndDate(LocalDate.of(2026, 11, 4));
        plan.setAdults(2);
        plan.getAccommodations().add(stay("B 호텔", LocalDate.of(2026, 11, 3), LocalDate.of(2026, 11, 4), 30000, "rakuten"));
        plan.getAccommodations().add(stay("A 호텔", LocalDate.of(2026, 11, 1), LocalDate.of(2026, 11, 3), 50000, "user"));
        var req = PlanRegenerateService.request(plan, new PlanRequest(), Map.of("hotelBudgetYen", 15000, "hotelBudgetMode", "night"));
        assertEquals(2, req.getAdults());
        assertEquals(2, req.getAccommodations().size());
        var first = req.getAccommodations().getFirst();
        assertEquals("A 호텔", first.getName());
        assertEquals(LocalDate.of(2026, 11, 1), first.getCheckIn());
        assertEquals(50000, first.getPriceYen());
        assertNull(req.getAccommodations().get(1).getPriceYen());   // 추정 요금은 새로 계산
        assertEquals(15000L, req.getHotelBudgetYen());
        assertEquals("night", req.getHotelBudgetMode());
    }

    @Test
    void undatedPlanUsesDayNumbersAndNoLodgingMeansNull() {
        var plan = new Plan();
        plan.setStartDate(Plan.UNDATED_BASE);
        plan.setEndDate(Plan.UNDATED_BASE.plusDays(2));
        plan.setTripDays(3);
        plan.getAccommodations().add(stay("C 료칸", Plan.UNDATED_BASE, Plan.UNDATED_BASE.plusDays(2), null, null));
        var req = PlanRegenerateService.request(plan, new PlanRequest(), Map.of());
        var s = req.getAccommodations().getFirst();
        assertNull(s.getCheckIn());
        assertEquals(1, s.getCheckInDay());
        assertEquals(3, s.getCheckOutDay());
        assertNull(req.getHotelBudgetYen());

        var empty = new Plan();
        empty.setStartDate(LocalDate.of(2026, 11, 1));
        empty.setEndDate(LocalDate.of(2026, 11, 2));
        assertNull(PlanRegenerateService.request(empty, new PlanRequest(), Map.of()).getAccommodations());
    }
}
