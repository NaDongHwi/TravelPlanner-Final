package com.travel.planner.util;

import com.travel.planner.entity.Region;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 장기 투어에서 자동으로 더할 수 있는 주요 관광 도시 (이름은 장소 DB 의 도시 이름과 같은 한국어 표기, 좌표는 도심 대략값).
 * 더할 때는 장소 DB 에 장소가 넉넉한 도시(RICH_PLACES 곳 이상)를 먼저 고른다. 그런 도시가 근처에 없을 때만 DB 에 없는 도시를 더하고, 그 도시는 일정 생성 때 구글에서 장소를 모은다.
 * 섬 구분: M 본토(혼슈·시코쿠·규슈), H 홋카이도, O 오키나와. 바다를 건너는 도시는 같은 섬을 고른 경우에만 더한다.
 */
public final class JapanCities {

    private JapanCities() {}

    public static final class City {
        public final String name;
        public final double lat;
        public final double lng;
        public final char island;

        City(String name, double lat, double lng, char island) {
            this.name = name;
            this.lat = lat;
            this.lng = lng;
            this.island = island;
        }
    }

    public static final Map<String, City> CITIES = new LinkedHashMap<>();

    private static void add(String name, double lat, double lng, char island) {
        CITIES.put(name, new City(name, lat, lng, island));
    }

    static {
        add("도쿄", 35.681, 139.767, 'M');
        add("요코하마", 35.444, 139.638, 'M');
        add("가마쿠라", 35.319, 139.547, 'M');
        add("하코네", 35.232, 139.107, 'M');
        add("닛코", 36.750, 139.598, 'M');
        add("가와구치코", 35.497, 138.756, 'M');
        add("가루이자와", 36.348, 138.597, 'M');
        add("나고야", 35.170, 136.882, 'M');
        add("시즈오카", 34.972, 138.389, 'M');
        add("하마마쓰", 34.703, 137.735, 'M');
        add("다카야마", 36.146, 137.252, 'M');
        add("가나자와", 36.578, 136.648, 'M');
        add("오사카", 34.702, 135.495, 'M');
        add("교토", 35.011, 135.768, 'M');
        add("나라", 34.685, 135.805, 'M');
        add("고베", 34.690, 135.196, 'M');
        add("히메지", 34.827, 134.690, 'M');
        add("와카야마", 34.226, 135.167, 'M');
        add("오카야마", 34.666, 133.918, 'M');
        add("히로시마", 34.397, 132.475, 'M');
        add("다카마쓰", 34.340, 134.047, 'M');
        add("마쓰야마", 33.839, 132.765, 'M');
        add("후쿠오카", 33.590, 130.420, 'M');
        add("기타큐슈", 33.884, 130.883, 'M');
        add("나가사키", 32.750, 129.878, 'M');
        add("구마모토", 32.803, 130.708, 'M');
        add("벳푸", 33.284, 131.491, 'M');
        add("유후시", 33.267, 131.368, 'M');            // 유후인 (DB 도시 이름이 "유후시")
        add("가고시마", 31.597, 130.557, 'M');
        add("니가타", 37.916, 139.036, 'M');
        // 장소 DB 에 이미 있는 도시 (이름은 DB 의 표기 그대로)
        add("누마즈", 35.082, 138.860, 'M');
        add("아타미", 35.097, 139.077, 'M');
        add("후지노미야", 35.233, 138.608, 'M');
        add("에노시마", 35.300, 139.480, 'M');
        add("돗토리", 35.501, 134.235, 'M');   // 예전 값(133.921)은 구라요시 쪽이었다
        add("마쓰에", 35.474, 133.050, 'M');
        add("센다이", 38.268, 140.870, 'M');
        add("아오모리", 40.822, 140.747, 'M');
        add("삿포로", 43.062, 141.354, 'H');
        add("오타루", 43.190, 140.994, 'H');
        add("하코다테", 41.773, 140.726, 'H');
        add("아사히카와", 43.771, 142.365, 'H');
        add("후라노", 43.342, 142.383, 'H');
        add("비에이조", 43.588, 142.466, 'H');
        add("노보리베쓰", 42.494, 141.143, 'H');
        // 홋카이도는 도시가 7곳뿐이라 석 달 투어에서 한 도시에 날이 몰렸다 → 지역 수집 목록(CollectRegions)의 도시를 더한다
        add("도야코", 42.564, 140.820, 'H');
        add("니세코", 42.805, 140.687, 'H');
        add("지토세", 42.821, 141.652, 'H');
        add("오비히로", 42.924, 143.196, 'H');
        add("구시로", 42.985, 144.381, 'H');
        add("아바시리", 44.020, 144.273, 'H');
        add("오키나와", 26.212, 127.681, 'O');

        // ---- 장기·전국 투어용: 지역 수집 목록(CollectRegions)의 도시 (이름은 장소 DB 의 도시 이름과 같다) ----
        // 섬 구분: 배로만 가는 섬(사도·나오시마·쇼도시마·야쿠시마)은 'S' 로 두어 자동으로는 더하지 않는다
        // 간사이
        add("우지", 34.884, 135.800, 'M');
        add("시라하마", 33.678, 135.348, 'M');
        add("다나베", 33.728, 135.378, 'M');
        add("오쓰", 35.018, 135.855, 'M');
        add("히코네", 35.274, 136.259, 'M');
        add("나가하마", 35.381, 136.270, 'M');
        add("미야즈", 35.536, 135.196, 'M');
        add("도요오카", 35.544, 134.820, 'M');
        add("이세", 34.487, 136.709, 'M');
        add("도바", 34.481, 136.843, 'M');
        add("아스카", 34.471, 135.820, 'M');
        add("요시노", 34.396, 135.858, 'M');
        add("사카이", 34.573, 135.483, 'M');
        add("아와지", 34.437, 134.913, 'M');
        // 간토
        add("가와고에", 35.925, 139.486, 'M');
        add("지치부", 35.992, 139.085, 'M');
        add("사이타마", 35.861, 139.645, 'M');
        add("구사쓰", 36.621, 138.596, 'M');
        add("미나카미", 36.678, 138.999, 'M');
        add("시부카와", 36.489, 139.000, 'M');
        add("다카사키", 36.322, 139.003, 'M');
        add("나리타", 35.776, 140.318, 'M');
        add("지바", 35.607, 140.106, 'M');
        add("가모가와", 35.114, 140.099, 'M');
        add("가와사키", 35.531, 139.703, 'M');
        add("요코스카", 35.281, 139.672, 'M');
        add("오다와라", 35.256, 139.155, 'M');
        add("미토", 36.366, 140.471, 'M');
        add("우쓰노미야", 36.555, 139.883, 'M');
        add("나스", 37.020, 140.121, 'M');
        // 주부
        add("고텐바", 35.309, 138.935, 'M');
        add("슈젠지", 34.977, 138.931, 'M');
        add("이토", 34.966, 139.102, 'M');
        add("시모다", 34.680, 138.945, 'M');
        add("고후", 35.662, 138.568, 'M');
        add("시라카와고", 36.258, 136.906, 'M');
        add("게로", 35.806, 137.244, 'M');
        add("기후", 35.423, 136.761, 'M');
        add("이누야마", 35.379, 136.944, 'M');
        add("마쓰모토", 36.238, 137.972, 'M');
        add("나가노", 36.648, 138.194, 'M');
        add("하쿠바", 36.698, 137.862, 'M');
        add("도야마", 36.696, 137.214, 'M');
        add("다테야마", 36.584, 137.383, 'M');
        add("유자와", 36.935, 138.810, 'M');
        add("사도", 38.018, 138.368, 'S');
        add("후쿠이", 36.065, 136.222, 'M');
        add("가가", 36.302, 136.315, 'M');
        // 주고쿠
        add("구라시키", 34.585, 133.772, 'M');
        add("미야지마", 34.296, 132.320, 'M');
        add("오노미치", 34.409, 133.205, 'M');
        add("구레", 34.249, 132.566, 'M');
        add("이와쿠니", 34.166, 132.219, 'M');
        add("하기", 34.408, 131.399, 'M');
        add("시모노세키", 33.958, 130.941, 'M');
        add("요나고", 35.428, 133.331, 'M');
        add("이즈모", 35.367, 132.755, 'M');
        add("쓰와노", 34.468, 131.772, 'M');
        // 시코쿠
        add("고치", 33.559, 133.531, 'M');
        add("도쿠시마", 34.070, 134.555, 'M');
        add("나루토", 34.172, 134.609, 'M');
        add("고토히라", 34.189, 133.815, 'M');
        add("나오시마", 34.459, 133.995, 'S');
        add("쇼도시마", 34.483, 134.233, 'S');
        add("미요시", 34.026, 133.807, 'M');
        add("우와지마", 33.223, 132.560, 'M');
        add("이마바리", 34.066, 132.998, 'M');
        add("시만토", 32.991, 132.934, 'M');
        // 규슈
        add("다자이후", 33.512, 130.523, 'M');
        add("이토시마", 33.557, 130.195, 'M');
        add("야나가와", 33.163, 130.406, 'M');
        add("사세보", 33.180, 129.715, 'M');
        add("시마바라", 32.788, 130.370, 'M');
        add("운젠", 32.743, 130.264, 'M');
        add("아소", 32.952, 131.121, 'M');
        add("아마쿠사", 32.459, 130.193, 'M');
        add("오이타", 33.239, 131.609, 'M');
        add("미야자키", 31.911, 131.424, 'M');
        add("다카치호", 32.711, 131.308, 'M');
        add("니치난", 31.602, 131.379, 'M');
        add("기리시마", 31.741, 130.763, 'M');
        add("이부스키", 31.253, 130.633, 'M');
        add("야쿠시마", 30.343, 130.513, 'S');
        add("사가", 33.249, 130.299, 'M');
        add("가라쓰", 33.450, 129.968, 'M');
        add("다케오", 33.194, 130.019, 'M');
        add("우레시노", 33.128, 129.995, 'M');
        // 도호쿠
        add("마쓰시마", 38.371, 141.062, 'M');
        add("히로사키", 40.603, 140.464, 'M');
        add("하치노헤", 40.512, 141.488, 'M');
        add("도와다", 40.612, 141.206, 'M');
        add("모리오카", 39.702, 141.154, 'M');
        add("히라이즈미", 38.987, 141.114, 'M');
        add("아키타", 39.720, 140.103, 'M');
        add("가쿠노다테", 39.596, 140.562, 'M');
        add("야마가타", 38.255, 140.340, 'M');
        add("오바나자와", 38.601, 140.406, 'M');
        add("아이즈와카마쓰", 37.495, 139.930, 'M');
        add("후쿠시마", 37.761, 140.474, 'M');
        // 홋카이도
        add("샤리", 43.910, 144.664, 'H');
        add("왓카나이", 45.415, 141.673, 'H');
    }

    /** 이름이 표에 있으면 그 도시 (공백·"시" 붙은 이름도 찾는다) */
    public static City find(String name) {
        if (name == null) return null;
        String n = name.trim();
        City c = CITIES.get(n);
        if (c == null && n.endsWith("시")) c = CITIES.get(n.substring(0, n.length() - 1));
        return c;
    }

    /** 근처 도시를 더할 때 고른 도시에서 이 거리(km) 안의 도시만 본다 */
    public static final double NEARBY_KM = 250;
    /** 투어에서 자동으로 늘릴 수 있는 도시 수의 상한 (고른 도시 포함) */
    public static final int MAX_TOUR_CITIES = 100;

    /**
     * 장기 투어: 일수에 맞게(도시당 약 TripProfile.TOUR_DAYS_PER_CITY 일) 근처 도시를 더하고, 입국 쪽에서 출국 쪽으로 이어지게 순서를 맞춘다.
     * 고른 도시 중 표에 없는 도시가 있으면 순서는 건드리지 않고 그 도시를 그대로 둔다.
     * @return 새 도시 목록 (더할 것이 없으면 원래 목록 그대로)
     */
    public static List<String> expandForTour(List<String> selected, int totalDays, String inCity, String outCity) {
        return expandForTour(selected, totalDays, inCity, outCity, java.util.Collections.emptyMap());
    }

    /** 장소 DB 에 이만큼 이상 장소가 있는 도시를 먼저 더한다 */
    public static final int RICH_PLACES = 30;

    /** @param placeCounts 도시 이름 → 장소 DB 의 장소 수 (모르면 빈 맵: 거리만 본다) */
    public static List<String> expandForTour(List<String> selected, int totalDays, String inCity, String outCity,
                                             Map<String, Long> placeCounts) {
        return expandForTour(selected, totalDays, inCity, outCity, placeCounts, null);
    }

    /** @param start 여행 시작일 (계절에 맞는 방향을 고르는 데 쓴다. 날짜 미정이면 null) */
    public static List<String> expandForTour(List<String> selected, int totalDays, String inCity, String outCity,
                                             Map<String, Long> placeCounts, java.time.LocalDate start) {
        // 도시 수를 "일수 ÷ 4"로 먼저 정하지 않고, 도시마다 머물 만한 일수(대도시 길게·소도시 짧게)를 더해
        // 여행 일수가 찰 때까지만 근처 도시를 더한다 (오사카도 기노사키도 4일씩 나누던 문제)
        List<String> cities = new ArrayList<>(selected);
        if (plannedDays(cities, placeCounts) >= totalDays || cities.size() >= MAX_TOUR_CITIES) return cities;
        List<City> known = new ArrayList<>();
        for (String s : cities) {
            City c = find(s);
            if (c != null) known.add(c);
        }
        if (known.isEmpty()) return cities;

        List<String> added = new ArrayList<>();
        boolean anyCounts = placeCounts != null && !placeCounts.isEmpty();
        // 입국과 출국이 멀리 떨어진 여행(도쿄 → 오사카)은 그 사이 길목의 도시를 먼저 더한다 (양끝 근처만 채우고 가운데를 건너뛰지 않게)
        City from = place(inCity), to = place(outCity);
        if (from == null || to == null || km(from, to) < 150) { from = null; to = null; }
        while (plannedDays(cities, placeCounts) < totalDays && cities.size() < MAX_TOUR_CITIES) {
            // 1차: 장소가 넉넉한 도시 중 가장 가까운 곳, 2차: 그런 곳이 없으면 아무 도시나 가장 가까운 곳
            City best = nearestCandidate(cities, known, anyCounts ? placeCounts : null, from, to);
            if (best == null && anyCounts) best = nearestCandidate(cities, known, null, from, to);
            if (best == null) break;
            cities.add(best.name);
            known.add(best);
            added.add(best.name);
        }
        if (added.isEmpty()) return cities;
        return orderAsRoute(cities, inCity, outCity, start, totalDays, selected);
    }

    // ---------------------------------------------------------------- 도시마다 머무는 일수

    /** 볼거리가 많아 길게 머무는 대도시 */
    static final java.util.Set<String> MAJOR = java.util.Set.of("도쿄", "오사카", "교토", "삿포로", "후쿠오카", "나고야", "히로시마", "센다이", "오키나와");
    /** 3~6일 머물 만한 도시 (관광 도시·지방 중심 도시) */
    static final java.util.Set<String> NOTABLE = java.util.Set.of("고베", "나라", "가나자와", "하코다테", "나가사키", "가고시마", "구마모토",
            "가마쿠라", "하코네", "닛코", "다카야마", "오타루", "마쓰야마", "히메지", "오카야마", "구라시키", "마쓰모토", "벳푸", "유후시",
            "기타큐슈", "시즈오카", "가와구치코", "이세", "와카야마", "다카마쓰", "도쿠시마", "고치", "마쓰에", "아사히카와", "니가타",
            "아오모리", "모리오카", "나가노", "요코하마", "오쓰");

    /** 도시에서 보내는 일수 {최소, 보통, 최대}: 대도시 4·6·8일, 관광 도시 2·3·5일, 소도시 1·2·3일 (볼거리가 적으면 최소 쪽으로). 당일치기로 다녀오는 날도 그 도시 일수로 센다 */
    public static int[] stayRange(String name) {
        if (MAJOR.contains(name)) return new int[]{4, 6, 8};
        if (NOTABLE.contains(name)) return new int[]{2, 3, 5};
        return new int[]{1, 2, 3};
    }

    /** 도시를 몇 곳 더할지 정할 때 쓰는 그 도시의 예상 일수: 보통 일수에서, DB 장소가 적으면 줄인다 (장소 15곳에 하루쯤) */
    static int plannedStay(String name, Map<String, Long> placeCounts) {
        int[] range = stayRange(name);
        if (placeCounts == null || placeCounts.isEmpty()) return range[1];
        long count = placeCounts.getOrDefault(name, 0L);
        int byData = (int) Math.round(count / 15.0);
        return Math.max(range[0], Math.min(range[1], byData));
    }

    static int plannedDays(List<String> cities, Map<String, Long> placeCounts) {
        int total = 0;
        for (String c : cities) total += plannedStay(c, placeCounts);
        return total;
    }

    /**
     * 철도로 이어진 섬끼리인가. 혼슈·시코쿠·규슈(M)와 홋카이도(H)는 신칸센·터널·다리로 이어져 있다
     * (세이칸 터널 · 간몬 터널 · 세토대교). 오키나와(O)와 배로만 가는 섬(S)은 같은 섬끼리만.
     */
    static boolean linkedByLand(char a, char b) {
        if (a == b) return a != 'S';
        return (a == 'M' || a == 'H') && (b == 'M' || b == 'H');
    }

    private static City nearestCandidate(List<String> chosen, List<City> known, Map<String, Long> richOnly, City from, City to) {
        City best = null;
        double bestKm = Double.MAX_VALUE;
        double direct = from == null ? 0 : km(from, to);
        for (City cand : CITIES.values()) {
            if (chosen.contains(cand.name)) continue;
            if (richOnly != null && richOnly.getOrDefault(cand.name, 0L) < RICH_PLACES) continue;
            for (City k : known) {
                if (!linkedByLand(k.island, cand.island)) continue;   // 배·비행기로만 가는 곳은 자동으로 더하지 않는다
                double km = DistanceUtil.calculateDistance(k.lat, k.lng, cand.lat, cand.lng);
                if (km > NEARBY_KM) continue;
                // 길목 점수: 입국과 출국이 먼 여행은 "입국 → 이 도시 → 출국"이 곧장 가는 것보다 얼마나 돌아가는가를 주로 본다
                // (가까운 도시만 보면 도쿄 → 오사카 30일이 가와사키·요코하마·사카이만 들르고 그 사이를 건너뛰었다)
                double score = from == null ? km : 0.3 * km + (km(from, cand) + km(cand, to) - direct);
                // (가까운 도시는 거점에 묵으며 당일치기로 다녀오므로 뒤로 미루지 않는다: HubPlan)
                if (score < bestKm) {
                    bestKm = score;
                    best = cand;
                }
            }
        }
        return best;
    }

    /**
     * 입국 도시 가까운 곳에서 시작해 가장 가까운 도시로 이어 가고, 출국 도시 가까운 곳을 마지막에 둔다 (표에 없는 도시는 맨 뒤).
     * 가장 가까운 도시로만 이으면 길에서 벗어난 도시(가나자와 등)가 끝까지 남아 마지막에 크게 되돌아가므로,
     * 이은 뒤 구간 뒤집기(2-opt)로 엇갈린 구간을 편다. 첫 도시와 마지막 도시는 그대로 둔다.
     */
    public static List<String> orderAsRoute(List<String> cities, String inCity, String outCity) {
        return orderAsRoute(cities, inCity, outCity, null, 0);
    }

    /**
     * @param start     여행 시작일 (모르면 null: 계절을 보지 않는다)
     * @param totalDays 여행 일수
     * 도시가 여러 권역(홋카이도·도호쿠·간토…)에 걸치면 권역 단위로 먼저 순서를 정하고 권역 안에서 도시 순서를 정한다
     * (전국을 도는 긴 여행에서 권역을 오가며 지그재그로 움직이지 않게).
     * 한 달 넘는 여행은 계절도 본다: 같은 공항으로 돌아오는 여행이면 계절에 더 맞는 방향으로 돈다.
     */
    public static List<String> orderAsRoute(List<String> cities, String inCity, String outCity,
                                            java.time.LocalDate start, int totalDays) {
        return orderAsRoute(cities, inCity, outCity, start, totalDays, List.of());
    }

    /**
     * @param preferred 사용자가 직접 고른 도시. 공항에서 100km 안에 있으면 그 도시에서 시작·끝낸다
     *                  (신치토세 공항 → 바로 옆 지토세가 아니라 고른 삿포로에서 시작)
     */
    public static List<String> orderAsRoute(List<String> cities, String inCity, String outCity,
                                            java.time.LocalDate start, int totalDays, List<String> preferred) {
        List<City> known = new ArrayList<>();
        List<String> unknown = new ArrayList<>();
        for (String s : cities) {
            City c = find(s);
            if (c != null) known.add(c);
            else unknown.add(s);
        }
        if (known.size() < 2) return cities;
        City in = anchor(known, place(inCity), preferred);
        City out = anchor(known, place(outCity), preferred);
        if (in == null) in = known.get(0);
        // 출국 공항을 비워 두면 돌아오는 길로 짜지 않는다 (마지막 도시 근처 공항에서 나가면 된다).
        // 돌아오는 길로 짜면 삿포로 투어가 아오모리 → 도야마(518km) · 모리오카 → 구시로(454km)처럼 크게 건너뛰었다
        boolean loop = out != null && out == in;
        List<String> route = regionCount(known) >= 3 && known.size() >= 8
                ? regionRoute(known, in, loop ? null : out)
                : flatRoute(known, in, loop ? null : out);
        // 권역별로 이은 뒤에도 남는 되돌아가는 구간(예: 오쓰 → 이세 → 도요오카)을 도시 단위로 한 번 더 편다
        route = refine(route, loop);
        route = seasonDirection(route, loop, start, totalDays);
        route.addAll(unknown);
        return route;
    }

    /**
     * 입국·출국 칸에 적힌 곳의 위치: 도시 표에 있으면 그 도시, 공항 이름(간사이국제공항·KIX 등)이면 그 공항.
     * 예전에는 공항 이름을 몰라 출국 공항이 간사이여도 첫 도시로 돌아오는 길로 짰다.
     */
    static City place(String name) {
        City c = find(name);
        if (c != null || name == null || name.isBlank()) return c;
        try {
            AirportDirectory.Resolution r = AirportDirectory.resolve(name, null);
            if (r != null && r.airport != null) return new City(r.airport.name, r.airport.latitude, r.airport.longitude, 'M');
        } catch (RuntimeException ignored) {
            // 공항도 못 찾으면 위치를 모르는 것으로 둔다
        }
        return null;
    }

    /** 입·출국 위치에서 시작·끝낼 도시: 고른 도시가 100km 안에 있으면 그중 가장 가까운 곳, 아니면 전체에서 가장 가까운 곳 */
    private static City anchor(List<City> known, City point, List<String> preferred) {
        if (point == null) return null;
        List<City> mine = new ArrayList<>();
        for (City c : known) if (preferred != null && preferred.contains(c.name)) mine.add(c);
        City near = nearestTo(mine, point);
        if (near != null && km(near, point) <= 100) return near;
        return nearestTo(known, point);
    }

    /** 권역을 나누지 않고 가까운 도시로 이은 뒤 2-opt 로 편다 (예전 방식) */
    private static List<String> flatRoute(List<City> known, City in, City out) {
        List<City> rest = new ArrayList<>(known);
        rest.remove(in);
        if (out != null) rest.remove(out);
        List<String> route = new ArrayList<>();
        route.add(in.name);
        City cur = in;
        while (!rest.isEmpty()) {
            City next = nearestTo(rest, cur);
            route.add(next.name);
            rest.remove(next);
            cur = next;
        }
        if (out != null) route.add(out.name);
        // 입국·출국 도시가 같으면 마지막에 다시 입국 도시로 돌아오는 길이므로, 돌아오는 구간까지 넣어 편다
        return untangle(route, out == null);
    }

    static Region regionOf(City c) {
        return JapanRegionDirectory.find(c.name);
    }

    private static int regionCount(List<City> cities) {
        java.util.Set<Region> set = new java.util.HashSet<>();
        for (City c : cities) set.add(regionOf(c));
        return set.size();
    }

    /**
     * 권역 순서 → 권역 안 도시 순서.
     * 입국 권역에서 시작해, 권역 중심끼리 가까운 순으로 잇고(2-opt 로 편다), 출국 권역(다르면)을 마지막에 둔다.
     * 권역 안에서는 앞 권역의 마지막 도시에서 가까운 도시부터 잇는다.
     */
    static List<String> regionRoute(List<City> known, City in, City out) {
        Map<Region, List<City>> groups = new LinkedHashMap<>();
        for (City c : known) {
            Region r = regionOf(c);
            if (r == null) {   // 권역을 모르는 도시는 가장 가까운 도시의 권역으로
                City near = null;
                double best = Double.MAX_VALUE;
                for (City o : known) {
                    if (o == c || regionOf(o) == null) continue;
                    double km = km(o, c);
                    if (km < best) { best = km; near = o; }
                }
                r = near == null ? Region.KANTO : regionOf(near);
            }
            groups.computeIfAbsent(r, k -> new ArrayList<>()).add(c);
        }
        Region first = regionOf(in) != null ? regionOf(in) : groups.keySet().iterator().next();
        Region last = out == null ? null : regionOf(out);
        if (last == first) last = null;   // 같은 권역에서 끝나면 한 바퀴 돌아오는 길로 본다
        Map<Region, double[]> center = new LinkedHashMap<>();
        for (var e : groups.entrySet()) {
            double lat = 0, lng = 0;
            for (City c : e.getValue()) { lat += c.lat; lng += c.lng; }
            center.put(e.getKey(), new double[]{lat / e.getValue().size(), lng / e.getValue().size()});
        }
        // 권역 순서: 가까운 권역으로 잇고 2-opt
        List<Region> order = new ArrayList<>();
        order.add(first);
        List<Region> rest = new ArrayList<>(groups.keySet());
        rest.remove(first);
        if (last != null) rest.remove(last);
        Region cur = first;
        while (!rest.isEmpty()) {
            Region next = null;
            double best = Double.MAX_VALUE;
            for (Region r : rest) {
                double d = dist(center.get(cur), center.get(r)) + seaPenalty(cur, r);
                if (d < best) { best = d; next = r; }
            }
            order.add(next);
            rest.remove(next);
            cur = next;
        }
        if (last != null) order.add(last);
        order = untangleRegions(order, center, last == null);

        // 권역 안 도시 순서
        List<String> route = new ArrayList<>();
        City prev = in;
        for (int i = 0; i < order.size(); i++) {
            List<City> left = new ArrayList<>(groups.get(order.get(i)));
            List<String> part = new ArrayList<>();
            if (i == 0) { part.add(in.name); left.remove(in); }
            City end = i == order.size() - 1 && out != null && left.contains(out) ? out : null;
            if (end != null) left.remove(end);
            while (!left.isEmpty()) {
                City next = nearestTo(left, prev);
                part.add(next.name);
                left.remove(next);
                prev = next;
            }
            if (end != null) { part.add(end.name); prev = end; }
            route.addAll(part);
        }
        return route;
    }

    /** 권역 순서 2-opt (첫 권역 고정, 돌아오는 길이 아니면 마지막 권역도 고정) */
    private static List<Region> untangleRegions(List<Region> order, Map<Region, double[]> center, boolean returnsToStart) {
        int size = order.size();
        if (size < (returnsToStart ? 3 : 4)) return order;
        List<Region> c = new ArrayList<>(order);
        if (returnsToStart) c.add(order.get(0));
        int n = c.size();
        boolean improved = true;
        for (int pass = 0; improved && pass < 50; pass++) {
            improved = false;
            for (int i = 0; i < n - 3; i++) {
                for (int j = i + 2; j < n - 1; j++) {
                    double before = dist(center.get(c.get(i)), center.get(c.get(i + 1))) + seaPenalty(c.get(i), c.get(i + 1))
                            + dist(center.get(c.get(j)), center.get(c.get(j + 1))) + seaPenalty(c.get(j), c.get(j + 1));
                    double after = dist(center.get(c.get(i)), center.get(c.get(j))) + seaPenalty(c.get(i), c.get(j))
                            + dist(center.get(c.get(i + 1)), center.get(c.get(j + 1))) + seaPenalty(c.get(i + 1), c.get(j + 1));
                    if (after + 1e-6 < before) {
                        java.util.Collections.reverse(c.subList(i + 1, j + 1));
                        improved = true;
                    }
                }
            }
        }
        return new ArrayList<>(c.subList(0, size));
    }

    private static double dist(double[] a, double[] b) {
        return DistanceUtil.calculateDistance(a[0], a[1], b[0], b[1]);
    }

    // ---------------------------------------------------------------- 계절

    /**
     * 그 달에 여행하기 좋은 위도(대략). 7~8월은 시원한 북쪽(약 43도, 홋카이도), 1~2월은 따뜻한 남쪽(약 31도, 규슈 남부·가고시마).
     * 봄·가을은 그 사이 (벚꽃이 남쪽에서 북쪽으로 올라가는 것과 비슷한 흐름).
     */
    static double idealLatitude(double month) {
        return 37 + 6 * Math.cos(2 * Math.PI * (month - 7.5) / 12);
    }

    /** 도시마다 머무는 때(날짜를 고르게 나눴다고 보고)의 계절 점수. 높을수록 계절에 맞다 */
    static double seasonScore(List<String> route, java.time.LocalDate start, int totalDays) {
        double score = 0;
        int n = route.size();
        for (int i = 0; i < n; i++) {
            City c = find(route.get(i));
            if (c == null) continue;
            java.time.LocalDate at = start.plusDays((long) Math.floor(totalDays * (i + 0.5) / n));
            double month = at.getMonthValue() + (at.getDayOfMonth() - 1) / 31.0;
            score -= Math.abs(c.lat - idealLatitude(month));
        }
        return score;
    }

    private static double routeKm(List<String> route, boolean loop) {
        double total = 0;
        for (int i = 1; i < route.size(); i++) total += km(find(route.get(i - 1)), find(route.get(i)));
        if (loop && route.size() > 1) total += km(find(route.get(route.size() - 1)), find(route.get(0)));
        return total;
    }

    /**
     * 한 달 이상인 여행: 가운데 순서를 거꾸로 돈 경로가 계절에 확실히 더 맞으면(도시당 1도 이상) 그쪽을 쓴다.
     * 같은 공항으로 돌아오는 여행은 거꾸로 돌아도 거리가 같고, 아니면 거리가 15% 넘게 늘지 않을 때만 바꾼다.
     */
    static List<String> seasonDirection(List<String> route, boolean loop, java.time.LocalDate start, int totalDays) {
        if (start == null || totalDays < 30 || route.size() < 3) return route;
        List<String> alt = new ArrayList<>(route);
        int to = loop ? alt.size() : alt.size() - 1;
        if (to - 1 < 2) return route;
        java.util.Collections.reverse(alt.subList(1, to));
        double gain = seasonScore(alt, start, totalDays) - seasonScore(route, start, totalDays);
        if (gain < route.size()) return route;
        if (routeKm(alt, loop) > routeKm(route, loop) * 1.15) return route;
        return alt;
    }

    /**
     * 2-opt: 두 구간을 바꿔 이으면 전체 거리가 줄어드는 동안 가운데를 뒤집는다.
     * @param returnsToStart true 면 마지막 도시 뒤에 첫 도시로 돌아오는 구간이 있다고 보고(첫 도시만 고정), false 면 양 끝 고정
     */
    /**
     * 도시 순서 다듬기: 2-opt(구간 뒤집기)와 Or-opt(도시 1~3곳을 떼어 더 가까운 자리로 옮기기)를 더 줄지 않을 때까지 번갈아 한다.
     * 첫 도시는 그대로 두고, 돌아오는 길이 아니면 마지막 도시(출국 쪽)도 그대로 둔다.
     * 예: 오쓰 → 이세 → 도요오카 … 도쿠시마 → 나고야 를 오쓰 → 도요오카 … 도쿠시마 → 이세 → 나고야 로.
     */
    static List<String> refine(List<String> route, boolean returnsToStart) {
        List<String> cur = new ArrayList<>(route);
        for (String name : cur) if (find(name) == null) return cur;
        double best = routeKm(cur, returnsToStart);
        // 권역을 지그재그로 오가지 않게: 권역이 바뀌는 횟수가 (권역 수 + 1) 과 원래 횟수 중 큰 값을 넘는 순서는 받지 않는다
        // (권역마다 한 번씩 들르고, 경계의 도시 하나 정도는 옆 권역 사이에 끼어도 된다: 이세를 나고야 앞에 두는 것처럼)
        int limit = Math.max(regionChanges(cur), distinctRegions(cur) + 1);
        for (int round = 0; round < 20; round++) {
            List<String> flat = untangle(cur, returnsToStart);
            if (regionChanges(flat) > limit) flat = cur;
            List<String> next = orOpt(flat, returnsToStart, limit);
            double km = routeKm(next, returnsToStart);
            if (km + 1e-6 >= best) break;
            cur = next;
            best = km;
        }
        return cur;
    }

    /** 도시 1~3곳 묶음을 다른 자리로 옮겨(뒤집어서도) 거리가 줄면 옮긴다 (거리 차이만 계산해 1년 일정의 100곳도 빠르게) */
    static int regionChanges(List<String> route) {
        int changes = 0;
        for (int i = 1; i < route.size(); i++) if (!java.util.Objects.equals(regionKey(route.get(i - 1)), regionKey(route.get(i)))) changes++;
        return changes;
    }
    private static int distinctRegions(List<String> route) {
        java.util.Set<Object> set = new java.util.HashSet<>();
        for (String r : route) set.add(regionKey(r));
        return set.size();
    }
    private static Object regionKey(String name) {
        City c = find(name);
        Region r = c == null ? null : regionOf(c);
        return r == null ? "?" : r;
    }

    static List<String> orOpt(List<String> route, boolean returnsToStart) { return orOpt(route, returnsToStart, Integer.MAX_VALUE); }

    static List<String> orOpt(List<String> route, boolean returnsToStart, int regionChangeLimit) {
        List<City> cur = new ArrayList<>();
        for (String name : route) cur.add(find(name));
        boolean improved = true;
        for (int pass = 0; improved && pass < 200; pass++) {
            improved = false;
            int size = cur.size();
            int lastMovable = returnsToStart ? size - 1 : size - 2;   // 출국 쪽 마지막 도시는 고정
            search:
            for (int len = 1; len <= 3; len++) {
                for (int i = 1; i + len - 1 <= lastMovable; i++) {
                    City p = cur.get(i - 1), s0 = cur.get(i), sl = cur.get(i + len - 1);
                    City n = i + len < size ? cur.get(i + len) : (returnsToStart ? cur.get(0) : null);
                    double gain = km(p, s0) + (n == null ? 0 : km(sl, n) - km(p, n));
                    List<City> rest = new ArrayList<>(cur);
                    rest.subList(i, i + len).clear();
                    int maxPos = returnsToStart ? rest.size() : rest.size() - 1;
                    for (int pos = 1; pos <= maxPos; pos++) {
                        if (pos == i) continue;
                        City a = rest.get(pos - 1);
                        City b = pos < rest.size() ? rest.get(pos) : rest.get(0);
                        for (int rev = 0; rev < (len == 1 ? 1 : 2); rev++) {
                            City x = rev == 0 ? s0 : sl, y = rev == 0 ? sl : s0;
                            double cost = km(a, x) + km(y, b) - km(a, b);
                            if (cost + 1e-6 < gain) {
                                List<City> piece = new ArrayList<>(cur.subList(i, i + len));
                                if (rev == 1) java.util.Collections.reverse(piece);
                                List<City> cand = new ArrayList<>(rest);
                                cand.addAll(pos, piece);
                                if (regionChangeLimit != Integer.MAX_VALUE) {
                                    List<String> names = new ArrayList<>();
                                    for (City c : cand) names.add(c.name);
                                    if (regionChanges(names) > regionChangeLimit) continue;
                                }
                                cur = cand;
                                improved = true;
                                break search;
                            }
                        }
                    }
                }
            }
        }
        List<String> out = new ArrayList<>();
        for (City c : cur) out.add(c.name);
        return out;
    }

    static List<String> untangle(List<String> route, boolean returnsToStart) {
        int size = route.size();
        if (size < (returnsToStart ? 3 : 4)) return route;
        int n = returnsToStart ? size + 1 : size;
        City[] c = new City[n];
        for (int i = 0; i < size; i++) c[i] = find(route.get(i));
        if (returnsToStart) c[size] = c[0];   // 돌아오는 자리 (계산용)
        boolean improved = true;
        for (int pass = 0; improved && pass < 50; pass++) {
            improved = false;
            for (int i = 0; i < n - 3; i++) {
                for (int j = i + 2; j < n - 1; j++) {
                    double before = km(c[i], c[i + 1]) + km(c[j], c[j + 1]);
                    double after = km(c[i], c[j]) + km(c[i + 1], c[j + 1]);
                    if (after + 1e-6 < before) {
                        for (int a = i + 1, b = j; a < b; a++, b--) {
                            City t = c[a]; c[a] = c[b]; c[b] = t;
                        }
                        improved = true;
                    }
                }
            }
        }
        List<String> out = new ArrayList<>(size);
        for (int i = 0; i < size; i++) out.add(c[i].name);
        return out;
    }

    private static double km(City a, City b) {
        return DistanceUtil.calculateDistance(a.lat, a.lng, b.lat, b.lng) + seaPenalty(regionOf(a), regionOf(b));
    }

    /**
     * 규슈 ↔ 시코쿠는 바로 잇는 다리·터널이 없어 철도로는 혼슈를 돌아간다 (벳푸 → 마쓰야마 약 10시간 47분).
     * 순서를 정할 때 그 사이를 곧장 잇지 않도록 돌아가는 만큼(약 300km)을 더한다.
     */
    static double seaPenalty(Region a, Region b) {
        if (a == null || b == null) return 0;
        boolean ks = (a == Region.KYUSHU && b == Region.SHIKOKU) || (a == Region.SHIKOKU && b == Region.KYUSHU);
        return ks ? 300 : 0;
    }

    private static City nearestTo(List<City> cities, City point) {
        if (point == null) return null;
        City best = null;
        double bestKm = Double.MAX_VALUE;
        for (City c : cities) {
            double km = DistanceUtil.calculateDistance(point.lat, point.lng, c.lat, c.lng);
            if (km < bestKm) {
                bestKm = km;
                best = c;
            }
        }
        return best;
    }
}
