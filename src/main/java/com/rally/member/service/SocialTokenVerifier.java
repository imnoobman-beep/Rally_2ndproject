package com.rally.member.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.jwk.JWK;
import com.nimbusds.jose.jwk.JWKSet;
import com.nimbusds.jose.jwk.RSAKey;
import com.nimbusds.jose.crypto.RSASSAVerifier;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.time.Instant;
import java.util.Date;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.util.UriComponentsBuilder;

/** Authenticates Android ID tokens against provider signing keys and configured client IDs. */
@Component
public class SocialTokenVerifier {
    private final RestTemplate rest;

    public SocialTokenVerifier() {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(4000);
        factory.setReadTimeout(5000);
        rest = new RestTemplate(factory);
    }

    public KakaoLoginVerifier.Identity verifyGoogle(String token, String clientId) {
        JWTClaimsSet claims = verifyIdToken(token, clientId, true);
        return identity("google_", claims.getSubject(), stringClaim(claims, "name"), "구글회원");
    }

    public KakaoLoginVerifier.Identity verifyNaver(String idToken, String accessToken, String clientId) {
        JWTClaimsSet claims = verifyIdToken(idToken, clientId, false);
        JsonNode profile = naverProfile(accessToken);
        if (!claims.getSubject().equals(profile.path("id").asText())) {
            throw new IllegalArgumentException("Naver identity mismatch");
        }
        return identity("naver_", claims.getSubject(), profileName(profile), "네이버회원");
    }

    // Legacy browser SDK returns a Naver access token, not an ID token.
    // Naver profile IDs are app-scoped; obtain the ID from Naver, never from the caller.
    public KakaoLoginVerifier.Identity verifyNaverWeb(String accessToken) {
        JsonNode profile = naverProfile(accessToken);
        return identity("naver_", profile.path("id").asText(), profileName(profile), "네이버회원");
    }

    public KakaoLoginVerifier.Identity verifyGoogleWeb(String accessToken, String clientId) {
        requireToken(accessToken);
        if (clientId == null || clientId.isBlank()) throw new IllegalArgumentException("Missing client");
        JsonNode info = rest.getForObject(UriComponentsBuilder
                .fromHttpUrl("https://oauth2.googleapis.com/tokeninfo")
                .queryParam("access_token", "{token}").buildAndExpand(accessToken).encode().toUri(), JsonNode.class);
        if (info == null || !clientId.equals(info.path("aud").asText(info.path("audience").asText()))
                || info.path("expires_in").asLong(0) <= 0) {
            throw new IllegalArgumentException("Wrong Google client");
        }
        JsonNode profile = profile("https://openidconnect.googleapis.com/v1/userinfo", accessToken);
        if (profile == null) throw new IllegalArgumentException("Missing Google profile");
        return identity("google_", profile.path("sub").asText(), profile.path("name").asText(), "구글회원");
    }

    private JWTClaimsSet verifyIdToken(String token, String clientId, boolean google) {
        requireToken(token);
        if (clientId == null || clientId.isBlank()) throw new IllegalArgumentException("Missing client");
        try {
            SignedJWT jwt = SignedJWT.parse(token);
            String kid = jwt.getHeader().getKeyID();
            if (!JWSAlgorithm.RS256.equals(jwt.getHeader().getAlgorithm()) || kid == null
                    || kid.isBlank() || kid.length() > 200) {
                throw new IllegalArgumentException("Invalid JWT header");
            }
            // Only fixed provider endpoints are trusted; never a token-supplied key URL.
            String keys = rest.getForObject(google
                    ? "https://www.googleapis.com/oauth2/v3/certs"
                    : "https://nid.naver.com/oauth2/jwks", String.class);
            JWK key = JWKSet.parse(keys).getKeyByKeyId(kid);
            if (!(key instanceof RSAKey) || !jwt.verify(new RSASSAVerifier(((RSAKey) key).toRSAPublicKey()))) {
                throw new IllegalArgumentException("Invalid signature");
            }
            JWTClaimsSet claims = jwt.getJWTClaimsSet();
            String issuer = claims.getIssuer();
            boolean issuerMatches = google
                    ? "https://accounts.google.com".equals(issuer) || "accounts.google.com".equals(issuer)
                    : "https://nid.naver.com".equals(issuer);
            Date now = Date.from(Instant.now());
            Date future = Date.from(Instant.now().plusSeconds(60));
            if (!issuerMatches || claims.getAudience() == null
                    || claims.getAudience().size() != 1 || !claims.getAudience().contains(clientId)
                    || claims.getExpirationTime() == null || !claims.getExpirationTime().after(now)
                    || claims.getIssueTime() == null || claims.getIssueTime().after(future)
                    || claims.getSubject() == null || claims.getSubject().isBlank()) {
                throw new IllegalArgumentException("Invalid ID token claims");
            }
            return claims;
        } catch (Exception ex) {
            // Do not echo provider output or credentials.
            throw new IllegalArgumentException("ID token verification failed");
        }
    }

    private JsonNode naverProfile(String accessToken) {
        JsonNode body = profile("https://openapi.naver.com/v1/nid/me", accessToken);
        if (body == null || !"00".equals(body.path("resultcode").asText())) {
            throw new IllegalArgumentException("Naver profile failure");
        }
        return body.path("response");
    }

    private JsonNode profile(String url, String token) {
        requireToken(token);
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        return rest.exchange(url, HttpMethod.GET, new HttpEntity<Void>(headers), JsonNode.class).getBody();
    }

    private static void requireToken(String token) {
        if (token == null || token.isBlank() || token.length() > 8192
                || token.chars().anyMatch(Character::isWhitespace)) {
            throw new IllegalArgumentException("Invalid token");
        }
    }

    private static String stringClaim(JWTClaimsSet claims, String key) {
        Object value = claims.getClaim(key);
        return value instanceof String ? (String) value : "";
    }

    private static String profileName(JsonNode profile) {
        String name = profile.path("name").asText("");
        return name.isBlank() ? profile.path("nickname").asText("") : name;
    }

    private static KakaoLoginVerifier.Identity identity(String prefix, String sub, String name, String fallback) {
        if (sub == null || !sub.matches("[A-Za-z0-9_-]+") || prefix.length() + sub.length() > 50) {
            throw new IllegalArgumentException("Invalid member ID");
        }
        name = name == null || name.isBlank() ? fallback : name.strip();
        int count = name.codePointCount(0, name.length());
        if (count > 50) name = name.substring(0, name.offsetByCodePoints(0, 50));
        return new KakaoLoginVerifier.Identity(prefix + sub, name);
    }
}
