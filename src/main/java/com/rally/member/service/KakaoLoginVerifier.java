package com.rally.member.service;

import com.fasterxml.jackson.databind.JsonNode;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestTemplate;

/** Verify tokens directly with Kakao. No client-supplied member ID is trusted. */
@Component
public class KakaoLoginVerifier {
    // Public Kakao Developers app number for Rally; no secret or API key is stored.
    private static final long RALLY_APP_ID = 1689785L;
    private static final String KAKAO_API = "https://kapi.kakao.com";
    private final RestTemplate rest;

    public KakaoLoginVerifier() {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(4000);
        factory.setReadTimeout(5000);
        rest = new RestTemplate(factory);
    }

    public Identity verify(String token) {
        if (token == null || token.isBlank() || token.length() > 4096) {
            throw new IllegalArgumentException("Invalid token");
        }
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        HttpEntity<Void> request = new HttpEntity<>(headers);

        JsonNode info = rest.exchange(KAKAO_API + "/v1/user/access_token_info",
                HttpMethod.GET, request, JsonNode.class).getBody();
        if (info == null || info.path("app_id").asLong(-1) != RALLY_APP_ID
                || info.path("expires_in").asLong(0) <= 0
                || !info.path("id").isIntegralNumber()
                || info.path("id").asLong(0) <= 0) {
            throw new IllegalArgumentException("Token is not valid for Rally");
        }

        JsonNode profile = rest.exchange(KAKAO_API + "/v2/user/me",
                HttpMethod.GET, request, JsonNode.class).getBody();
        if (profile == null || !profile.path("id").isIntegralNumber()
                || profile.path("id").asLong(0) != info.path("id").asLong()) {
            throw new IllegalArgumentException("Kakao identity mismatch");
        }
        String name = profile.path("kakao_account").path("profile")
                .path("nickname").asText("");
        if (name.isBlank()) name = "카카오회원";
        name = name.strip();
        int count = name.codePointCount(0, name.length());
        if (count > 50) name = name.substring(0, name.offsetByCodePoints(0, 50));

        return new Identity("kakao_" + info.path("id").asLong(), name);
    }

    public static final class Identity {
        public final String memberId;
        public final String name;

        public Identity(String memberId, String name) {
            this.memberId = memberId;
            this.name = name;
        }
    }
}
