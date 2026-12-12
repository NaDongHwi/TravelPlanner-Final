package com.travel.planner.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.travel.planner.entity.Itinerary;
import com.travel.planner.entity.Place;
import com.travel.planner.entity.Plan;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.time.LocalDate;
import java.util.*;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

/** 앱 날씨 알림이 묻는 /api/v1/weather/alerts 의 계산부 */
class WeatherAlertServiceTest {
    static final LocalDate TODAY = LocalDate.of(2026, 10, 29);
    static final Instant NOW = Instant.parse("2026-10-29T00:00:00Z");

    static Place place(String city, String category, double lat, double lon) {
        Place p = new Place();
        p.setName(city + " 장소");
        p.setCity(city);
        p.setCategory(category);
        p.setLatitude(lat);
        p.setLongitude(lon);
        return p;
    }

    static Plan plan(long id, LocalDate start, LocalDate end, Object... dayPlaces) {
        Plan plan = new Plan();
        plan.setId(id);
        plan.setTitle("후쿠오카 여행");
        plan.setStartDate(start);
        plan.setEndDate(end);
        List<Itinerary> items = new ArrayList<>();
        for (int i = 0; i < dayPlaces.length; i += 2) {
            Itinerary it = new Itinerary();
            it.setDayNumber((Integer) dayPlaces[i]);
            it.setSequence(i);
            it.setPlace((Place) dayPlaces[i + 1]);
            items.add(it);
        }
        plan.setItineraries(items);
        return plan;
    }

    static Map<LocalDate, WeatherService.DayOutlook> rainOn(LocalDate... dates) {
        Map<LocalDate, WeatherService.DayOutlook> m = new HashMap<>();
        for (int i = 0; i < 6; i++) m.put(TODAY.plusDays(i), new WeatherService.DayOutlook(10, 0, 4, "맑음"));
        for (LocalDate d : dates) m.put(d, new WeatherService.DayOutlook(80, 3, 4, "보통 비"));
        return m;
    }

    @Test
    void onlyRainyTripDaysWithinFiveDaysAreReturnedWithTheCityOfThatDay() {
        var fukuoka = place("후쿠오카", "관광지", 33.59, 130.40);
        var beppu = place("벳푸", "관광지", 33.28, 131.49);
        var p = plan(7, TODAY, TODAY.plusDays(2), 1, fukuoka, 2, beppu, 3, beppu);
        var result = WeatherAlertService.alerts(List.of(p), TODAY, NOW, (lat, lon) -> rainOn(TODAY.plusDays(1)));
        assertEquals(1, result.size());
        var a = result.getFirst();
        assertEquals(7L, a.get("planId"));
        assertEquals("2026-10-30", a.get("date"));
        assertEquals("벳푸", a.get("city"));
        assertEquals(80, a.get("precipitationProbability"));
        assertEquals("보통 비", a.get("description"));
        assertEquals(NOW.toString(), a.get("fetchedAt"));
        assertTrue(Instant.parse((String) a.get("validUntil")).isAfter(NOW));
    }

    @Test
    void pastFarAndUndatedTripsAreIgnoredAndAirportsAreSkipped() {
        var airport = place("후쿠오카", "교통", 33.58, 130.45);
        airport.setName("후쿠오카 공항");
        var city = place("후쿠오카", "관광지", 33.59, 130.40);
        var past = plan(1, TODAY.minusDays(5), TODAY.minusDays(1), 1, city);
        var far = plan(2, TODAY.plusDays(10), TODAY.plusDays(12), 1, city);
        var undated = plan(3, Plan.UNDATED_BASE, Plan.UNDATED_BASE, 1, city);
        undated.setTripDays(1);
        var onlyAirport = plan(4, TODAY, TODAY, 1, airport);
        var result = WeatherAlertService.alerts(List.of(past, far, undated, onlyAirport), TODAY, NOW,
                (lat, lon) -> rainOn(TODAY, TODAY.plusDays(10)));
        assertTrue(result.isEmpty());
    }

    @Test
    void daysWhoseRainWasAlreadyReflectedAtGenerationAreNotAskedAgain() {
        var city = place("후쿠오카", "관광지", 33.59, 130.40);
        var p = plan(11, TODAY, TODAY.plusDays(1), 1, city, 2, city);
        var result = WeatherAlertService.alerts(List.of(p), TODAY, NOW, (lat, lon) -> rainOn(TODAY, TODAY.plusDays(1)),
                (planId, date) -> planId == 11L && date.equals(TODAY));
        assertEquals(1, result.size());
        assertEquals(TODAY.plusDays(1).toString(), result.getFirst().get("date"));
    }

    @Test
    void theSameAreaIsForecastOnlyOnce() {
        var a = place("후쿠오카", "관광지", 33.590, 130.400);
        var b = place("후쿠오카", "관광지", 33.591, 130.401);
        var p = plan(9, TODAY, TODAY.plusDays(1), 1, a, 2, b);
        AtomicInteger calls = new AtomicInteger();
        WeatherAlertService.alerts(List.of(p), TODAY, NOW, (lat, lon) -> { calls.incrementAndGet(); return rainOn(); });
        assertEquals(1, calls.get());
    }

    @Test
    void forecastListBecomesDaytimeRainSummaryInJapanTime() throws Exception {
        String json = """
            {"list":[
             {"dt_txt":"2026-10-29 00:00:00","pop":0.2,"weather":[{"main":"Clouds","description":"구름 조금"}]},
             {"dt_txt":"2026-10-29 03:00:00","pop":0.85,"weather":[{"main":"Rain","description":"보통 비"}]},
             {"dt_txt":"2026-10-29 06:00:00","pop":0.6,"weather":[{"main":"Rain","description":"약한 비"}]},
             {"dt_txt":"2026-10-29 15:00:00","pop":0.99,"weather":[{"main":"Rain","description":"폭우"}]},
             {"dt_txt":"2026-10-30 03:00:00","pop":0.1,"weather":[{"main":"Clear","description":"맑음"}]}
            ]}""";
        var days = WeatherService.outlookFrom(new ObjectMapper().readTree(json).path("list"));
        var d29 = days.get(LocalDate.of(2026, 10, 29));
        assertEquals(85, d29.precipitationProbability());   // 일본 시각 자정(15:00 UTC) 슬롯은 낮이 아니라 뺀다
        assertEquals(2, d29.wetSlots());
        assertEquals("보통 비", d29.description());
        assertTrue(d29.rainy());
        assertFalse(days.get(LocalDate.of(2026, 10, 30)).rainy());
    }
}
