package com.travel.planner.controller;

import com.travel.planner.service.PlanDayRegenerateService;
import com.travel.planner.service.SavedPlanQueryService;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.LinkedHashMap;
import java.util.Map;

/** 저장된 일정에서 하루만 다시 짜기. 다른 날 일정은 그대로 두고, 바뀐 일정 전체(request·response)를 돌려준다. */
@RestController
@RequiredArgsConstructor
@RequestMapping("/api/v1/plans/{planId}/days/{dayNumber}/regenerate")
public class PlanDayRegenerateController {
    private final PlanDayRegenerateService regenerate;
    private final SavedPlanQueryService saved;

    @PostMapping
    public Map<String, Object> regenerateDay(Authentication auth, @PathVariable Long planId, @PathVariable int dayNumber) {
        var warnings = regenerate.regenerateDay(auth.getName(), planId, dayNumber);
        Map<String, Object> result = new LinkedHashMap<>(saved.detail(auth.getName(), planId));
        result.put("warnings", warnings);
        return result;
    }
}
