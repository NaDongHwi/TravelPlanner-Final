package com.travel.planner.util;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * 화면·문서에 보여 줄 도시 이름.
 * 장소 DB 는 일부 도시를 행정 구역 이름으로 저장한다(비에이 → "비에이조", 유후인 → "유후시").
 * 일정 계산에는 DB 이름을 그대로 쓰고, 사람이 읽는 곳(일자별 제목·코멘트·목록·PDF)에서만 흔히 쓰는 이름으로 바꾼다.
 */
public final class CityNames {
    private CityNames() {}

    static final Map<String, String> DISPLAY = Map.of(
            "비에이조", "비에이",
            "유후시", "유후인");

    public static String display(String city) {
        if (city == null) return null;
        String shown = DISPLAY.get(city.trim());
        return shown == null ? city : shown;
    }

    public static List<String> display(List<String> cities) {
        List<String> out = new ArrayList<>();
        if (cities != null) for (String c : cities) out.add(display(c));
        return out;
    }

    /** "삿포로, 비에이조" 처럼 쉼표로 이은 글자 */
    public static String displayJoined(String joined) {
        if (joined == null || joined.isBlank()) return joined;
        String[] parts = joined.split(",");
        List<String> out = new ArrayList<>();
        for (String p : parts) out.add(display(p.trim()));
        return String.join(", ", out);
    }
}
