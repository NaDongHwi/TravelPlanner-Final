package com.travel.planner.util;

import java.util.*;

/**
 * 장기 투어를 "거점 + 당일치기"로 바꾼다.
 * 도시마다 따로 묵지 않고, 거점 도시(대도시·관광 도시)에 숙소를 잡은 채 근처 소도시는 당일치기로 다녀온다.
 *  - 당일치기 대상: 거점에서 60km(대중교통 편도 약 1시간~1시간 반) 안의 소도시, 대도시에서 45km 안의 관광 도시(오사카 → 나라·고베)
 *  - 온천 마을·배로 가는 섬은 가까워도 하룻밤 묵는다 (료칸·아침 풍경이 그곳의 핵심이라)
 *  - 일수는 그대로 두고, 거점 도착 → 당일치기 → 거점 → 당일치기 … 순서로 섞어 같은 방향만 며칠씩 다니지 않게 한다
 * 입력: 이동 순서대로 도시별 날짜가 이어 붙은 일차별 도시(dayCities). 출력: 일차별 "그날 보는 도시"와 "그날 밤 묵는 도시".
 */
public final class HubPlan {
    public final List<String> dayCities;
    public final List<String> nightCities;
    /** 거점 → 당일치기로 다녀오는 도시 (안내 문구용, 순서 유지) */
    public final Map<String, List<String>> satellites;

    private HubPlan(List<String> dayCities, List<String> nightCities, Map<String, List<String>> satellites) {
        this.dayCities = dayCities;
        this.nightCities = nightCities;
        this.satellites = satellites;
    }

    static final double DAY_TRIP_KM = 60;
    /** 한 도시를 당일치기로 다녀오는 최대 횟수 */
    static final int MAX_DAY_TRIPS = 2;
    static final double NOTABLE_DAY_TRIP_KM = 45;
    /** 관광 도시끼리 한쪽을 거점, 한쪽을 당일치기로 묶는 거리 */
    static final double NOTABLE_PAIR_KM = 30;
    /** 가까워도 하룻밤 묵는 온천 마을 */
    static final Set<String> OVERNIGHT = Set.of("하코네", "도요오카", "유후시", "벳푸", "노보리베쓰", "구사쓰", "아타미", "게로",
            "도야코", "시라하마", "슈젠지", "이토", "니세코");

    /** 같은 도시로 쓸 수 있는 좌표: DB 장소의 중심이 있으면 그것, 없으면 도시 표 */
    private static double[] at(String city, Map<String, double[]> centers) {
        double[] c = centers == null ? null : centers.get(city);
        if (c != null) return c;
        JapanCities.City known = JapanCities.find(city);
        return known == null ? null : new double[]{known.lat, known.lng};
    }

    private static boolean hubType(String city) {
        return (JapanCities.MAJOR.contains(city) || JapanCities.NOTABLE.contains(city)) && !OVERNIGHT.contains(city);
    }

    public static HubPlan build(List<String> blocks, Map<String, double[]> centers) {
        // 이동 순서와 도시별 일수
        List<String> order = new ArrayList<>();
        Map<String, Integer> days = new LinkedHashMap<>();
        for (String c : blocks) {
            if (c == null) return identity(blocks);
            if (!days.containsKey(c)) order.add(c);
            days.merge(c, 1, Integer::sum);
        }
        // 도시마다 거점 정하기. 1차: 관광 도시 → 45km 안의 대도시, 2차: 소도시 → 60km 안의 (남은) 거점
        Map<String, String> hubOf = new LinkedHashMap<>();
        for (String c : order) hubOf.put(c, c);
        for (int pass = 0; pass < 2; pass++) {
            for (String c : order) {
                boolean notable = JapanCities.NOTABLE.contains(c);
                if (JapanCities.MAJOR.contains(c) || OVERNIGHT.contains(c) || island(c) == 'S') continue;
                if (pass == 0 ? !notable : notable) continue;
                double[] p = at(c, centers);
                if (p == null) continue;
                String best = null;
                double bestKm = Double.MAX_VALUE;
                for (String h : order) {
                    if (h.equals(c) || !hubType(h) || !hubOf.get(h).equals(h)) continue;   // 이미 당일치기가 된 곳은 거점이 아니다
                    double[] q = at(h, centers);
                    if (q == null) continue;
                    double km = DistanceUtil.calculateDistance(p[0], p[1], q[0], q[1]);
                    double limit = pass == 1 ? DAY_TRIP_KM : NOTABLE_DAY_TRIP_KM;
                    if (pass == 0 && !JapanCities.MAJOR.contains(h)) {
                        // 관광 도시끼리는 아주 가까울 때만(오카야마 ↔ 구라시키 20km), 더 오래 머무는 쪽을 거점으로
                        if (km > NOTABLE_PAIR_KM || days.get(h) < days.get(c) || (days.get(h).equals(days.get(c)) && order.indexOf(h) > order.indexOf(c))) continue;
                        limit = NOTABLE_PAIR_KM;
                    }
                    if (km <= limit && km < bestKm) { bestKm = km; best = h; }
                }
                if (best != null) hubOf.put(c, best);
            }
        }

        // 거점 순서: 거점이 이동 순서에서 처음 나오는 자리 (당일치기 도시가 먼저 나오면 그 자리)
        List<String> hubs = new ArrayList<>();
        for (String c : order) { String h = hubOf.get(c); if (!hubs.contains(h)) hubs.add(h); }
        Map<String, List<String>> sats = new LinkedHashMap<>();
        for (String c : order) if (!hubOf.get(c).equals(c)) sats.computeIfAbsent(hubOf.get(c), k -> new ArrayList<>()).add(c);

        List<String> day = new ArrayList<>(), night = new ArrayList<>();
        for (String h : hubs) {
            int hubDays = days.getOrDefault(h, 0);
            List<String> trips = new ArrayList<>();
            // 같은 곳을 세 번 넘게 당일치기하지 않는다: 2번까지만, 남는 날은 거점에서 보낸다 (고베 당일치기 3번 → 2번 + 오사카 하루)
            for (String s : sats.getOrDefault(h, List.of())) {
                int n = days.get(s);
                for (int k = 0; k < Math.min(n, MAX_DAY_TRIPS); k++) trips.add(s);
                hubDays += Math.max(0, n - MAX_DAY_TRIPS);
            }
            // 거점 첫날 → 당일치기 → 거점 → 당일치기 … (거점 일수가 남으면 뒤에, 당일치기가 남으면 이어서)
            List<String> seq = new ArrayList<>();
            int hLeft = hubDays, t = 0;
            if (hLeft > 0) { seq.add(h); hLeft--; }
            while (t < trips.size() || hLeft > 0) {
                if (t < trips.size()) seq.add(trips.get(t++));
                if (hLeft > 0) { seq.add(h); hLeft--; }
            }
            for (String s : seq) { day.add(s); night.add(h); }
        }
        if (day.size() != blocks.size()) return identity(blocks);
        return new HubPlan(day, night, sats);
    }

    private static char island(String city) {
        JapanCities.City c = JapanCities.find(city);
        return c == null ? 'M' : c.island;
    }

    private static HubPlan identity(List<String> blocks) {
        return new HubPlan(new ArrayList<>(blocks), new ArrayList<>(blocks), Map.of());
    }
}
