package com.travel.planner.transit;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/** 경로 기록을 다른 날과 같이 쓰는 열쇠: 요일 종류와 계절 노선 운행 기간이 같을 때만 같아야 한다 */
class TimetableKeyTest {
    private static final double LAT = GtfsTestFeed.LAT, LNG = GtfsTestFeed.LNG;

    private RailGraph graph() throws Exception {
        List<RailGraph.Station> stations = new ArrayList<>();
        stations.add(new RailGraph.Station(0, "西駅", "西日本旅客鉄道", "本線", "G1", RailCategory.JR, LAT, LNG - 0.1));
        stations.add(new RailGraph.Station(1, "中央駅", "西日本旅客鉄道", "本線", "G2", RailCategory.JR, LAT + 0.0005, LNG - 0.001));
        List<double[]> links = new ArrayList<>();
        links.add(new double[]{0, 1, 9.0});
        GtfsNetwork network = new GtfsNetwork().add("mogi", GtfsReader.read(GtfsTestFeed.zip(), LocalDate.of(2026, 10, 11)));
        return new RailGraph(stations, links, network.stops, network.patterns);
    }

    @Test
    void sameKeyOnlyWhenTimetableIsTheSame() throws Exception {
        RailGraph g = graph();
        // 평일끼리 같고, 토요일·일요일과는 다르다
        assertEquals(g.dateKey(LocalDate.of(2026, 10, 13)), g.dateKey(LocalDate.of(2026, 10, 14)));
        assertNotEquals(g.dateKey(LocalDate.of(2026, 10, 14)), g.dateKey(LocalDate.of(2026, 10, 17)));
        assertNotEquals(g.dateKey(LocalDate.of(2026, 10, 17)), g.dateKey(LocalDate.of(2026, 10, 18)));
        // 여름에만 다니는 산정선(7/1~8/31): 운행 기간 안과 밖은 다르고, 기간 안끼리는 같다
        assertNotEquals(g.dateKey(LocalDate.of(2027, 6, 30)), g.dateKey(LocalDate.of(2027, 7, 1)));
        assertEquals(g.dateKey(LocalDate.of(2027, 7, 1)), g.dateKey(LocalDate.of(2027, 8, 31)));
        assertNotEquals(g.dateKey(LocalDate.of(2027, 8, 31)), g.dateKey(LocalDate.of(2027, 9, 1)));
        assertEquals("-", g.dateKey(null));
    }

    @Test
    void sameKeyMeansSameRoute() throws Exception {
        RailGraph g = graph();
        LocalDate[] days = {LocalDate.of(2027, 7, 5), LocalDate.of(2027, 8, 10), LocalDate.of(2026, 11, 4), LocalDate.of(2027, 2, 3)};
        for (LocalDate a : days) for (LocalDate b : days) {
            if (!g.dateKey(a).equals(g.dateKey(b))) continue;
            RailGraph.Route ra = g.route(LAT, LNG - 0.1, LAT, LNG + 0.04, a, null);
            RailGraph.Route rb = g.route(LAT, LNG - 0.1, LAT, LNG + 0.04, b, null);
            assertEquals(ra == null, rb == null);
            if (ra != null) assertEquals(ra.minutes, rb.minutes, a + " / " + b);
        }
    }
}
