package com.travel.planner.util;

import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.*;

/** 앱이 로그인을 기기에 저장해 두고 쓰므로, 토큰은 30일 동안 유효해야 한다 (int 곱셈으로 넘치면 음수가 된다). */
class JwtLifetimeTest {
    @Test
    void loginTokenLastsThirtyDays() {
        var jwt = new JwtUtil("local-test-signing-key-012345678901234567890123456789", "");
        String token = jwt.generateToken("someone@example.com");
        String payload = new String(Base64.getUrlDecoder().decode(token.split("\\.")[1]), StandardCharsets.UTF_8);
        long iat = number(payload, "iat"), exp = number(payload, "exp");
        assertEquals(30L * 24 * 60 * 60, exp - iat);
        assertTrue(jwt.isTokenValid(token));
    }

    private static long number(String json, String key) {
        var m = Pattern.compile("\"" + key + "\"\\s*:\\s*(\\d+)").matcher(json);
        assertTrue(m.find(), key);
        return Long.parseLong(m.group(1));
    }
}
