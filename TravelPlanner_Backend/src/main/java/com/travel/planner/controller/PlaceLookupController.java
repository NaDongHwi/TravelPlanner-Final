package com.travel.planner.controller;

import com.travel.planner.entity.Place;
import com.travel.planner.service.GoogleMapsService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 숙소·고정 일정에 사용자가 적은 장소가 실제로 있는지 확인한다.
 * GET /api/v1/places/lookup?query=하카타 도큐 REI 호텔
 *  → {"found":true,"name":"...","address":"...","latitude":..,"longitude":..,"placeId":"..."}
 *  → 구글 지도에서 못 찾았거나 일본 밖이면 {"found":false}
 * 구글 장소 검색은 유료라서 같은 글자는 서버가 켜져 있는 동안 한 번만 묻는다. 로그인한 사용자만 부를 수 있다.
 */
@RestController
@RequestMapping("/api/v1/places")
public class PlaceLookupController {

    static final int MAX_CACHE = 2000;
    private final GoogleMapsService maps;
    private final Map<String, Map<String, Object>> cache = new ConcurrentHashMap<>();

    public PlaceLookupController(GoogleMapsService maps) {
        this.maps = maps;
    }

    @GetMapping("/lookup")
    public Map<String, Object> lookup(@RequestParam String query) {
        String key = query == null ? "" : query.trim().replaceAll("\\s+", " ");
        if (key.isEmpty() || key.length() > 100) return Map.of("found", false);
        Map<String, Object> hit = cache.get(key);
        if (hit != null) return hit;
        Map<String, Object> body = describe(maps.findPlaceByText(key, "ko"));
        if (cache.size() >= MAX_CACHE) cache.clear();
        cache.put(key, body);
        return body;
    }

    private final Map<String, Map<String, Object>> listCache = new ConcurrentHashMap<>();
    /** 지도에서 누른 곳 주변을 찾는 반경 (앱의 원 크기와 같다) */
    static final double NEARBY_RADIUS_METERS = 400;

    /**
     * 지도에서 찾기: 검색어에 맞는 장소 후보 (일본 안만, 최대 8곳).
     * GET /api/v1/places/search?query=라멘&lat=34.67&lng=135.50
     *  → {"results":[{"found":true,"name":..,"address":..,"latitude":..,"longitude":..,"placeId":..}, ...]}
     */
    @GetMapping("/search")
    public Map<String, Object> search(@RequestParam String query,
                                      @RequestParam(required = false) Double lat,
                                      @RequestParam(required = false) Double lng) {
        String key = query == null ? "" : query.trim().replaceAll("\\s+", " ");
        if (key.isEmpty() || key.length() > 100) return Map.of("results", List.of());
        // 지도 위치는 약 1km 단위로 묶어서 같은 검색을 다시 하지 않는다
        String cacheKey = "s|" + key + "|" + round(lat, 100) + "|" + round(lng, 100);
        return cached(cacheKey, () -> {
            List<Place> found = maps.searchPlaceCandidates(key, lat, lng, "ko");
            if (!found.isEmpty()) return found;
            // 후보 검색이 비면 숙소 확인에 쓰는 한 곳 검색으로 한 번 더 찾는다
            Place one = maps.findPlaceByText(key, "ko");
            return one == null ? List.of() : List.of(one);
        });
    }

    /**
     * 지도에서 누른 지점 주변의 장소 (반경 400m, 가까운 순 최대 15곳, 일본 안만).
     * GET /api/v1/places/nearby?lat=34.6687&lng=135.5013
     */
    @GetMapping("/nearby")
    public Map<String, Object> nearby(@RequestParam double lat, @RequestParam double lng) {
        if (lat < 20 || lat > 46 || lng < 122 || lng > 154) return Map.of("results", List.of());
        // 약 10m 단위로 묶는다
        String cacheKey = "n|" + round(lat, 10000) + "|" + round(lng, 10000);
        return cached(cacheKey, () -> maps.placesAround(lat, lng, NEARBY_RADIUS_METERS, "ko"));
    }

    private Map<String, Object> cached(String key, java.util.function.Supplier<List<Place>> search) {
        Map<String, Object> hit = listCache.get(key);
        if (hit != null) return hit;
        List<Map<String, Object>> results = new ArrayList<>();
        for (Place place : search.get()) {
            Map<String, Object> body = describe(place);
            if (Boolean.TRUE.equals(body.get("found"))) results.add(body);
        }
        Map<String, Object> body = Map.of("results", results);
        // 결과가 비었으면(검색 실패일 수도 있으니) 저장하지 않는다
        if (!results.isEmpty()) {
            if (listCache.size() >= MAX_CACHE) listCache.clear();
            listCache.put(key, body);
        }
        return body;
    }

    private static String round(Double value, int scale) {
        return value == null ? "-" : String.valueOf(Math.round(value * scale));
    }

    /** 좌표 상자 안에 들어가지만 일본이 아닌 나라. 주소에 이 이름이 있으면 뺀다 */
    private static final java.util.List<String> NEIGHBORS = java.util.List.of(
            "대한민국", "한국", "South Korea", "Korea", "韓国", "大韓民国",
            "북한", "조선민주주의", "North Korea", "北朝鮮",
            "러시아", "Russia", "ロシア", "중국", "China", "中国", "대만", "Taiwan", "台湾");

    /**
     * 일본 안에서 찾은 장소만 "있음"으로 본다.
     * 좌표가 일본 범위 안이면 일본으로 인정한다. 구글은 일본 지역 기준으로 찾으면 주소에서 나라 이름을 빼고 주므로
     * "일본" 글자가 있는지는 보지 않는다. 좌표 범위에 한국·러시아 일부도 들어가서, 주소에 그 나라 이름이 있을 때만 뺀다.
     */
    public static Map<String, Object> describe(Place place) {
        Map<String, Object> body = new LinkedHashMap<>();
        String address = place == null || place.getAddress() == null ? "" : place.getAddress();
        boolean japaneseAddress = address.contains("일본") || address.contains("Japan") || address.contains("日本");
        boolean inJapan = place != null
                && place.getLatitude() != null && place.getLongitude() != null
                && place.getLatitude() >= 20 && place.getLatitude() <= 46
                && place.getLongitude() >= 122 && place.getLongitude() <= 154
                && (japaneseAddress || NEIGHBORS.stream().noneMatch(address::contains));
        body.put("found", inJapan);
        if (!inJapan) return body;
        body.put("name", place.getName());
        body.put("address", place.getAddress());
        body.put("latitude", place.getLatitude());
        body.put("longitude", place.getLongitude());
        body.put("placeId", place.getPlaceId());
        return body;
    }
}
