package com.travel.planner.service;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class WeatherOneCallPauseTest {
    @Test
    void oneFailureSkipsOneCallForTenMinutes() {
        long now = 1_000_000_000L;
        WeatherService.pauseOneCall(now);
        assertTrue(WeatherService.oneCallPaused(now + 1));
        assertTrue(WeatherService.oneCallPaused(now + WeatherService.ONE_CALL_PAUSE_MS - 1));
        assertFalse(WeatherService.oneCallPaused(now + WeatherService.ONE_CALL_PAUSE_MS));   // 10분 뒤에는 다시 4.0 을 시도한다
    }
}
