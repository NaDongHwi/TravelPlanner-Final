package com.travel.planner.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** 지오코딩 결과가 일본인지: 현 이름 표기와 상관없이 나라 코드(JP)로 본다 */
class GeocodeJapanCheckTest {
    private final ObjectMapper json = new ObjectMapper();

    @Test void japaneseResultWithUnknownPrefectureSpellingIsJapan() throws Exception {
        var r = json.readTree("{\"formatted_address\":\"일본 니가타현 니가타시\",\"address_components\":[{\"short_name\":\"JP\",\"types\":[\"country\",\"political\"]}]}");
        assertTrue(GoogleMapsService.isJapan(r));
    }
    @Test void koreanResultIsNotJapan() throws Exception {
        var r = json.readTree("{\"address_components\":[{\"short_name\":\"KR\",\"types\":[\"country\"]}]}");
        assertFalse(GoogleMapsService.isJapan(r));
    }
    @Test void withoutCountryUsesCoordinates() throws Exception {
        assertTrue(GoogleMapsService.isJapan(json.readTree("{\"geometry\":{\"location\":{\"lat\":37.9,\"lng\":139.0}}}")));
        assertFalse(GoogleMapsService.isJapan(json.readTree("{\"geometry\":{\"location\":{\"lat\":13.7,\"lng\":100.5}}}")));
    }
}
