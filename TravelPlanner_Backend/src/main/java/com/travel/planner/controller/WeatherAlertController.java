package com.travel.planner.controller;

import com.travel.planner.service.WeatherAlertService;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/** 앱 날씨 알림이 정해진 시각에 묻는 곳: 5일 안 여행 날짜 중 비·눈 예보가 있는 날 목록 */
@RestController
@RequiredArgsConstructor
@RequestMapping("/api/v1/weather/alerts")
public class WeatherAlertController {
    private final WeatherAlertService alerts;

    @GetMapping
    public List<Map<String, Object>> list(Authentication user) {
        return alerts.alertsFor(user.getName());
    }
}
