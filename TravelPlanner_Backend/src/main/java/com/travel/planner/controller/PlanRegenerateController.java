package com.travel.planner.controller;

import com.travel.planner.dto.PlanRequest;
import com.travel.planner.service.PlanGenerationJobs;
import com.travel.planner.service.PlanRegenerateService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;

import java.util.Map;

/** 저장된 일정을 같은 조건으로 다시 짜기 (regenerateMode=different 이면 지금 일정과 다른 장소 위주로). 일정 생성과 같은 백그라운드 작업으로 돌고, 진행 상황은 /generation-jobs/{id} 로 본다. */
@RestController
@RequiredArgsConstructor
@RequestMapping("/api/v1/plans/{planId}/regenerate")
public class PlanRegenerateController {
    private final PlanGenerationJobs jobs;
    private final PlanRegenerateService regenerate;
    private final ObjectMapper mapper;

    @PostMapping
    public PlanGenerationJobs.Result submit(Authentication auth, @PathVariable Long planId,
                                            @RequestBody(required = false) Map<String, Object> body) {
        Object raw = body == null ? null : body.get("clientRequestId");
        String id = raw == null ? null : String.valueOf(raw);
        if (id == null || !id.matches("[A-Za-z0-9_-]{1,80}"))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "생성 요청 번호가 올바르지 않습니다.");
        String email = auth.getName();
        var source = regenerate.source(email, planId);
        source.request().setClientRequestId(id);
        // "다른 장소로 다시 짜기": 지금 일정의 장소를 되도록 피한다. 날씨 다시 짜기 등 기본값은 같은 조건 그대로
        if (body != null && "different".equals(String.valueOf(body.get("regenerateMode"))))
            source.request().setAvoidPlaceIds(source.currentPlaceIds());
        String fingerprint = mapper.writeValueAsString(source.request());
        // 엔진이 요청을 고치므로 복사본을 넘긴다
        PlanRequest input = mapper.readValue(fingerprint, PlanRequest.class);
        return jobs.submit(email, id, fingerprint, () -> regenerate.regenerate(email, source, input));
    }
}
