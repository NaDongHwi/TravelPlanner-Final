package com.travel.planner.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.travel.planner.controller.PlaceLookupController;
import com.travel.planner.dto.AiRouteResponse;
import com.travel.planner.dto.PlanRequest;
import com.travel.planner.entity.Place;
import com.travel.planner.util.OpeningHours;
import com.travel.planner.util.PlaceDescriber;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 사용자가 넣은 고정 일정을 실제 장소와 잇는다.
 * - 일정을 짜기 전에 위치를 채워서 앞뒤 이동 시간·수단·교통비가 계산되게 한다.
 * - 일정 화면에는 다른 장소처럼 사진(placeId)·주소·영업시간·소개를 붙인다.
 * 고정 일정 항목 자체(시간 고정, 바꾸기·삭제 금지, "고정일정" 분류)는 그대로 둔다.
 * 장소 정보는 보조 DB(test_planner_app_metadata.fixed_place)에 place_id 로 저장해 두고 화면에 보여 줄 때는 구글을 부르지 않는다.
 */
@Service
public class FixedPlaceService {
    private static final String TABLE = "test_planner_app_metadata.fixed_place";
    private static final ObjectMapper JSON = new ObjectMapper();

    private final JdbcTemplate jdbc;
    private final GoogleMapsService maps;
    private final Map<String, Place> cache = new ConcurrentHashMap<>();
    private volatile boolean tableReady;

    public FixedPlaceService(JdbcTemplate jdbc, GoogleMapsService maps) {
        this.jdbc = jdbc;
        this.maps = maps;
    }

    /** 일정 생성 전: 고정 일정마다 실제 장소를 찾아 좌표·placeId·주소를 채운다 (이미 있으면 그대로). */
    public void resolve(PlanRequest request) {
        if (request == null || request.getFixedSchedules() == null) return;
        Map<String, Place> byName = new HashMap<>();
        for (PlanRequest.FixedScheduleInput f : request.getFixedSchedules()) {
            if (f == null || f.getName() == null || f.getName().isBlank()) continue;
            try {
                Place p = f.getPlaceId() != null ? stored(f.getPlaceId()) : null;
                if (p == null) p = byName.computeIfAbsent(f.getName().trim(), this::search);
                if (p == null) continue;
                if (f.getLatitude() == null || f.getLongitude() == null) {
                    f.setLatitude(p.getLatitude());
                    f.setLongitude(p.getLongitude());
                }
                if (f.getPlaceId() == null) f.setPlaceId(p.getPlaceId());
                if (f.getAddress() == null) f.setAddress(p.getAddress());
            } catch (Exception e) {
                System.out.println("[고정 일정] 장소를 잇지 못함: " + e.getClass().getSimpleName());
            }
        }
    }

    /** 이름으로 찾아 일본 안의 장소면 저장하고 돌려준다 */
    private Place search(String name) {
        Place p = maps.findPlaceWithDetails(name, "ko");
        if (p == null || !Boolean.TRUE.equals(PlaceLookupController.describe(p).get("found"))) return null;
        save(p);
        return p;
    }

    /** 저장해 둔 장소 정보 (구글을 부르지 않는다). 없으면 null */
    public Place stored(String placeId) {
        if (placeId == null || placeId.isBlank()) return null;
        Place hit = cache.get(placeId);
        if (hit != null) return hit;
        if (!ensureTable()) return null;
        try {
            List<String> rows = jdbc.queryForList("SELECT place_json FROM " + TABLE + " WHERE place_id=?", String.class, placeId);
            if (rows.isEmpty()) return null;
            Place p = fromMap(JSON.readValue(rows.getFirst(), Map.class));
            cache.put(placeId, p);
            return p;
        } catch (Exception e) {
            return null;
        }
    }

    private void save(Place p) {
        cache.put(p.getPlaceId(), p);
        if (!ensureTable()) return;
        try {
            jdbc.update("INSERT INTO " + TABLE + " (place_id,place_json) VALUES (?,?) ON DUPLICATE KEY UPDATE place_json=VALUES(place_json)",
                    p.getPlaceId(), JSON.writeValueAsString(toMap(p)));
        } catch (Exception e) {
            System.out.println("[고정 일정] 장소 저장 실패: " + e.getClass().getSimpleName());
        }
    }

    static Map<String, Object> toMap(Place p) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("placeId", p.getPlaceId()); m.put("name", p.getName()); m.put("category", p.getCategory());
        m.put("latitude", p.getLatitude()); m.put("longitude", p.getLongitude());
        m.put("address", p.getAddress()); m.put("phone", p.getPhone()); m.put("summary", p.getSummary());
        m.put("openingHours", p.getOpeningHours()); m.put("openingPeriods", p.getOpeningPeriods());
        m.put("rating", p.getRating()); m.put("userRatingCount", p.getUserRatingCount());
        return m;
    }

    static Place fromMap(Map<?, ?> m) {
        Place p = new Place();
        p.setPlaceId((String) m.get("placeId")); p.setName((String) m.get("name")); p.setCategory((String) m.get("category"));
        if (m.get("latitude") instanceof Number n) p.setLatitude(n.doubleValue());
        if (m.get("longitude") instanceof Number n) p.setLongitude(n.doubleValue());
        p.setAddress((String) m.get("address")); p.setPhone((String) m.get("phone")); p.setSummary((String) m.get("summary"));
        p.setOpeningHours((String) m.get("openingHours")); p.setOpeningPeriods((String) m.get("openingPeriods"));
        if (m.get("rating") instanceof Number n) p.setRating(n.doubleValue());
        if (m.get("userRatingCount") instanceof Number n) p.setUserRatingCount(n.intValue());
        return p;
    }

    /** 그 일차·시작 시각의 고정 일정 (날짜 또는 일차가 맞거나, 날짜를 정하지 않은 매일 일정) */
    static PlanRequest.FixedScheduleInput match(List<PlanRequest.FixedScheduleInput> list, int day, LocalDate tripStart, String time) {
        if (list == null || time == null) return null;
        PlanRequest.FixedScheduleInput everyDay = null;
        for (PlanRequest.FixedScheduleInput f : list) {
            if (f == null || f.getStartTime() == null) continue;
            String start = String.format("%02d:%02d", f.getStartTime().getHour(), f.getStartTime().getMinute());
            if (!start.equals(time)) continue;
            if (f.getDayNumber() != null) { if (f.getDayNumber() == day) return f; continue; }
            if (f.getDate() != null) {
                if (tripStart != null && ChronoUnit.DAYS.between(tripStart, f.getDate()) + 1 == day) return f;
                continue;
            }
            everyDay = f;
        }
        return everyDay;
    }

    /** 생성 직후 응답의 고정 일정 줄에 장소 정보를 붙인다 */
    public void decorate(List<AiRouteResponse.TimelineItem> timeline, PlanRequest request, LocalDate tripStart) {
        if (timeline == null || request == null || request.getFixedSchedules() == null) return;
        for (AiRouteResponse.TimelineItem item : timeline) {
            if (!PlanService.CATEGORY_FIXED.equals(item.getCategory())) continue;
            var f = match(request.getFixedSchedules(), item.getDay(), tripStart, item.getTime());
            Place p = f == null ? null : stored(f.getPlaceId());
            if (p == null) continue;
            LocalDate date = tripStart == null ? null : tripStart.plusDays(item.getDay() - 1L);
            item.setPlaceId(p.getPlaceId());
            item.setLatitude(p.getLatitude()); item.setLongitude(p.getLongitude());
            if (p.getAddress() != null) item.setFormattedAddress(p.getAddress());
            if (p.getPhone() != null) item.setPhoneNumber(p.getPhone());
            item.setWeeklyOpeningHours(p.getOpeningHours());
            item.setOpeningHours(OpeningHours.describe(p, date));
            item.setSubType(PlaceDescriber.subTypeOf(p));
            item.setSummary(summary(p));
            item.setRating(p.getRating()); item.setUserRatingCount(p.getUserRatingCount());
        }
    }

    /** 저장된 일정 조회: 고정 일정 줄에 보여 줄 실제 장소 (없으면 null) */
    public Place placeFor(List<PlanRequest.FixedScheduleInput> list, int day, LocalDate tripStart, String time) {
        var f = match(list, day, tripStart, time);
        return f == null ? null : stored(f.getPlaceId());
    }

    static String summary(Place p) {
        if (p.getSummary() != null && !p.getSummary().isBlank()) return p.getSummary();
        return PlaceDescriber.summaryOf(p);
    }

    private boolean ensureTable() {
        if (tableReady) return true;
        try {
            jdbc.execute("CREATE TABLE IF NOT EXISTS " + TABLE + " (place_id VARCHAR(255) NOT NULL PRIMARY KEY, "
                    + "place_json TEXT NOT NULL) DEFAULT CHARSET=utf8mb4");
            tableReady = true;
        } catch (Exception e) {
            System.out.println("[고정 일정] 보조 DB 표를 만들지 못함: " + e.getClass().getSimpleName());
        }
        return tableReady;
    }
}
