package com.travel.planner.service;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.travel.planner.entity.Plan;
import com.travel.planner.repository.PlanRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Optional;

/**
 * 내 여행 일정에 붙이는 태그 (예: "힐링", "가족여행", "졸업여행").
 *
 * - 주 DB(plan 테이블) 구조는 바꾸지 않는다. 일정 기간(plan_period)처럼 보조 DB(test_planner_app_metadata)에
 *   표 하나를 두고, 서버가 켜질 때 없으면 만든다. 그래서 따로 SQL 을 실행할 필요가 없다.
 * - 한 번도 태그를 고치지 않은 일정은 "없음"(Optional.empty)으로 돌려준다. 앱은 그때 일정의 테마를 기본 태그로 보여 준다.
 *   사용자가 태그를 모두 지우면 빈 목록으로 저장되어 테마도 보이지 않는다.
 */
@Service
public class PlanTagService {

    static final int MAX_TAGS = 10;
    static final int MAX_LENGTH = 12;
    private static final String TABLE = "test_planner_app_metadata.plan_tag";

    private final JdbcTemplate jdbc;
    private final PlanRepository plans;
    private final ObjectMapper json = new ObjectMapper();
    private volatile boolean tableReady;

    public PlanTagService(JdbcTemplate jdbc, PlanRepository plans) {
        this.jdbc = jdbc;
        this.plans = plans;
    }

    /** 저장된 태그. 한 번도 저장하지 않았거나 읽지 못하면 empty */
    public Optional<List<String>> tags(Long planId) {
        if (planId == null || !ensureTable()) return Optional.empty();
        try {
            List<String> rows = jdbc.queryForList(
                    "SELECT tags_json FROM " + TABLE + " WHERE planner_database=DATABASE() AND plan_id=?",
                    String.class, planId);
            if (rows.isEmpty() || rows.getFirst() == null) return Optional.empty();
            return Optional.of(clean(json.readValue(rows.getFirst(), new TypeReference<List<String>>() {})));
        } catch (Exception e) {
            return Optional.empty();
        }
    }

    /** 본인 일정의 태그를 통째로 바꾼다 */
    public List<String> replace(String email, Long planId, List<String> requested) {
        Plan plan = plans.findById(planId).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.NOT_FOUND, "일정을 찾을 수 없습니다."));
        if (plan.getUser() == null || email == null || !email.equals(plan.getUser().getEmail()))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인의 일정만 바꿀 수 있습니다.");
        List<String> tags = clean(requested);
        if (!ensureTable())
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "태그를 저장할 곳을 준비하지 못했습니다.");
        try {
            jdbc.update("INSERT INTO " + TABLE + " (planner_database,plan_id,tags_json) VALUES (DATABASE(),?,?) "
                    + "ON DUPLICATE KEY UPDATE tags_json=VALUES(tags_json)", planId, json.writeValueAsString(tags));
        } catch (Exception e) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "태그를 저장하지 못했습니다.");
        }
        return tags;
    }

    /** 일정을 지울 때 태그도 지운다 (실패해도 일정 삭제는 막지 않는다) */
    public void remove(Long planId) {
        if (planId == null || !ensureTable()) return;
        try {
            jdbc.update("DELETE FROM " + TABLE + " WHERE planner_database=DATABASE() AND plan_id=?", planId);
        } catch (Exception ignored) {
        }
    }

    /** 앞뒤 공백·중복·빈 값 제거, 글자 수와 개수 제한 */
    static List<String> clean(List<String> raw) {
        LinkedHashSet<String> out = new LinkedHashSet<>();
        if (raw != null) for (String tag : raw) {
            if (tag == null) continue;
            String t = tag.replaceAll("[\\p{Cntrl}]", "").replaceAll("\\s+", " ").trim();
            if (t.startsWith("#")) t = t.substring(1).trim();
            if (t.isEmpty()) continue;
            if (t.length() > MAX_LENGTH) t = t.substring(0, MAX_LENGTH).trim();
            out.add(t);
            if (out.size() >= MAX_TAGS) break;
        }
        return new ArrayList<>(out);
    }

    private boolean ensureTable() {
        if (tableReady) return true;
        try {
            jdbc.execute("CREATE TABLE IF NOT EXISTS " + TABLE + " ("
                    + "planner_database VARCHAR(64) NOT NULL, plan_id BIGINT NOT NULL, tags_json TEXT NOT NULL, "
                    + "PRIMARY KEY (planner_database, plan_id)) DEFAULT CHARSET=utf8mb4");
            tableReady = true;
        } catch (Exception e) {
            System.out.println("[일정 태그] 보조 DB 표를 만들지 못함: " + e.getClass().getSimpleName());
        }
        return tableReady;
    }
}
