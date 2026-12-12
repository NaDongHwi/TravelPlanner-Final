package com.travel.planner.service;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.HashMap;
import java.util.Map;

/**
 * 일정을 만들 때 날짜별로 반영한 날씨(비 예보 여부)를 기록한다.
 * 날씨 알림은 "이미 비를 반영해서 짠 날"에는 다시 짜자고 묻지 않는다.
 * 주 DB 구조는 그대로 두고 보조 DB(test_planner_app_metadata)에 표 하나를 둔다. 표가 없으면 처음 쓸 때 만든다.
 */
@Service
public class PlanWeatherSnapshotService {
    private static final String TABLE = "test_planner_app_metadata.plan_weather_snapshot";

    private final JdbcTemplate jdbc;
    private volatile boolean tableReady;

    public PlanWeatherSnapshotService(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** 생성할 때 본 예보를 저장한다. 실패해도 일정 생성은 막지 않는다. */
    public void save(Long planId, Map<LocalDate, Boolean> badWeatherByDate) {
        if (planId == null || badWeatherByDate == null || badWeatherByDate.isEmpty() || !ensureTable()) return;
        try {
            for (var entry : badWeatherByDate.entrySet()) {
                if (entry.getKey() == null || entry.getValue() == null) continue;
                jdbc.update("INSERT INTO " + TABLE + " (planner_database,plan_id,trip_date,bad_weather) VALUES (DATABASE(),?,?,?) "
                        + "ON DUPLICATE KEY UPDATE bad_weather=VALUES(bad_weather)",
                        planId, java.sql.Date.valueOf(entry.getKey()), entry.getValue());
            }
        } catch (Exception e) {
            System.out.println("[날씨 기록] 저장하지 못함: " + e.getClass().getSimpleName());
        }
    }

    /** 일정을 만들 때 반영한 날씨. 기록이 없으면 빈 지도 */
    public Map<LocalDate, Boolean> load(Long planId) {
        Map<LocalDate, Boolean> result = new HashMap<>();
        if (planId == null || !ensureTable()) return result;
        try {
            for (var row : jdbc.queryForList("SELECT trip_date,bad_weather FROM " + TABLE
                    + " WHERE planner_database=DATABASE() AND plan_id=?", planId)) {
                Object date = row.get("trip_date");
                LocalDate day = date instanceof java.sql.Date d ? d.toLocalDate()
                        : date instanceof LocalDate l ? l : LocalDate.parse(String.valueOf(date));
                Object bad = row.get("bad_weather");
                result.put(day, bad instanceof Boolean b ? b : bad instanceof Number n && n.intValue() != 0);
            }
        } catch (Exception e) {
            System.out.println("[날씨 기록] 읽지 못함: " + e.getClass().getSimpleName());
        }
        return result;
    }

    /** 그날 비 예보를 이미 반영해서 일정을 짰는지 */
    public boolean rainReflected(Long planId, LocalDate date) {
        return Boolean.TRUE.equals(load(planId).get(date));
    }

    private boolean ensureTable() {
        if (tableReady) return true;
        try {
            jdbc.execute("CREATE TABLE IF NOT EXISTS " + TABLE + " ("
                    + "planner_database VARCHAR(64) NOT NULL, plan_id BIGINT NOT NULL, trip_date DATE NOT NULL, "
                    + "bad_weather BOOLEAN NOT NULL, PRIMARY KEY (planner_database, plan_id, trip_date)) DEFAULT CHARSET=utf8mb4");
            tableReady = true;
        } catch (Exception e) {
            System.out.println("[날씨 기록] 보조 DB 표를 만들지 못함: " + e.getClass().getSimpleName());
        }
        return tableReady;
    }
}
