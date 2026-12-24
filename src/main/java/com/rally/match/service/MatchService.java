package com.rally.match.service;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.match.dao.MatchDao;
import com.rally.match.dto.MatchDto;
import com.rally.match.dto.VenueReviewDto;

@Service
public class MatchService {

    @Autowired
    private MatchDao matchDao;

    private final ObjectMapper objectMapper = new ObjectMapper();

    public List<MatchDto> getMatches(String memberId) {
        String userId = (memberId != null && !memberId.isEmpty()) ? memberId : "test";
        List<MatchDto> list = matchDao.findAll(userId);
        for (MatchDto m : list) {
            boolean timePassed = isMatchTimePassed(m.getMatchDate(), m.getEndTime());
            if ("SCHEDULED".equalsIgnoreCase(m.getStatus()) && timePassed) {
                matchDao.markCompleted(m.getId());
                m.setStatus("COMPLETED");
            }
            boolean isParticipant = m.isJoined() || userId.equals(m.getHostId());
            boolean isDone = "COMPLETED".equalsIgnoreCase(m.getStatus()) || timePassed;
            m.setCanReview(isParticipant && isDone && !m.isReviewed());
        }
        return list;
    }

    public long createMatch(MatchDto dto) {
        if (dto.getVenueType() == null || dto.getVenueType().isEmpty()) {
            dto.setVenueType(classifyVenueType(dto.getLocationName(), ""));
        }
        return matchDao.insert(dto);
    }

    public void completeMatch(Long id, int myScore, int opponentScore) {
        matchDao.updateResult(id, myScore, opponentScore);
    }

    public void deleteMatch(Long id) {
        matchDao.delete(id);
    }

    public void joinMatch(Long matchId, String memberId) {
        matchDao.joinMatch(matchId, memberId);
    }

    public void cancelJoin(Long matchId, String memberId) {
        matchDao.cancelJoin(matchId, memberId);
    }

    public Map<String, Object> submitReview(Long matchId, VenueReviewDto review) {
        Map<String, Object> res = new HashMap<>();
        String userId = (review.getMemberId() != null && !review.getMemberId().isEmpty()) ? review.getMemberId() : "test";
        MatchDto match = matchDao.findById(matchId, userId);

        if (match == null) {
            res.put("ok", false);
            res.put("message", "경기를 찾을 수 없습니다.");
            return res;
        }

        boolean timePassed = isMatchTimePassed(match.getMatchDate(), match.getEndTime());
        boolean isDone = "COMPLETED".equalsIgnoreCase(match.getStatus()) || timePassed;
        if (!isDone) {
            res.put("ok", false);
            res.put("message", "지정된 경기 종료 시간이 지난 후에 리뷰를 작성할 수 있습니다.");
            return res;
        }

        if ((!userId.equals(match.getHostId()) && !match.isJoined()) || match.isReviewed()) {
            res.put("ok", false);
            res.put("message", "참여한 경기마다 한 번만 작성할 수 있습니다.");
            return res;
        }

        review.setMatchId(matchId);
        review.setMemberId(userId);
        review.setLocationName(match.getLocationName());
        review.setLocationAddress(match.getLocationAddress());
        review.setVenueType(match.getVenueType());
        if (!matchDao.insertReview(review)) {
            res.put("ok", false);
            res.put("message", "리뷰를 저장하지 못했습니다.");
            return res;
        }

        res.put("ok", true);
        res.put("message", "배드민턴장 리뷰가 등록되었습니다.");
        return res;
    }

    public List<VenueReviewDto> getVenueReviews(String venueType, String keyword) {
        return matchDao.findReviews(venueType, keyword);
    }

    @SuppressWarnings("rawtypes")
    public List searchPlaces(String query, String venueTypeFilter) {
        return searchPlaces(query, venueTypeFilter, false);
    }

    @SuppressWarnings("rawtypes")
    public List searchPlaces(String query, String venueTypeFilter, boolean strict) {
        List results = new ArrayList<>();
        String apiKey = System.getenv("KAKAO_REST_API_KEY");
        if (apiKey == null || apiKey.trim().isEmpty()) {
            if (strict) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Place search is not configured");
            return results;
        }

        String raw = query == null ? "" : query.trim();
        String type = venueTypeFilter == null ? "전체" : venueTypeFilter.trim();
        boolean filtered = List.of("학교", "운동장", "체육관").contains(type);
        String baseQuery = raw;
        if (filtered && !matchesType(raw, type)) {
            baseQuery = (raw + " " + type).trim();
        }
        if (baseQuery.isEmpty()) baseQuery = "체육시설";

        try {
            String encoded = URLEncoder.encode(baseQuery, StandardCharsets.UTF_8.name());
            URL url = new URL("https://dapi.kakao.com/v2/local/search/keyword.json?size=15&query=" + encoded);
            HttpURLConnection conn = (HttpURLConnection) url.openConnection();
            conn.setConnectTimeout(4000);
            conn.setReadTimeout(5000);
            conn.setRequestMethod("GET");
            conn.setRequestProperty("Authorization", "KakaoAK " + apiKey.trim());

            if (conn.getResponseCode() == 200) {
                try (BufferedReader br = new BufferedReader(new InputStreamReader(conn.getInputStream(), StandardCharsets.UTF_8))) {
                    JsonNode root = objectMapper.readTree(br);
                    JsonNode docs = root.path("documents");
                    for (JsonNode doc : docs) {
                        String placeName = doc.path("place_name").asText("");
                        String categoryName = doc.path("category_name").asText("");
                        String address = doc.path("road_address_name").asText("");
                        if (address.isEmpty()) {
                            address = doc.path("address_name").asText("");
                        }
                        String detectedType = classifyVenueType(placeName, categoryName);

                        if ("기타".equals(type) && !"기타".equals(detectedType)) continue;
                        if (filtered) {
                            if (!matchesType(placeName + " " + categoryName, type)) continue;
                            detectedType = type;
                        }

                        Map<String, Object> item = new LinkedHashMap<>();
                        item.put("id", doc.path("id").asText(""));
                        item.put("place_name", placeName);
                        item.put("address_name", address);
                        item.put("category_name", categoryName);
                        item.put("venue_type", detectedType);
                        item.put("y", doc.path("y").asText("0"));
                        item.put("x", doc.path("x").asText("0"));
                        item.put("place_url", doc.path("place_url").asText(""));
                        results.add(item);
                    }
                }
            } else if (strict) {
                throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Place provider unavailable");
            }
        } catch (ResponseStatusException error) {
            throw error;
        } catch (Exception e) {
            if (strict) throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Place provider unavailable");
            e.printStackTrace();
        }
        return results;
    }

    private boolean matchesType(String text, String type) {
        switch (type) {
            case "학교": return text.matches(".*(학교|초등|중등|고등|대학|캠퍼스|분교).*");
            case "운동장": return text.matches(".*(운동장|경기장|종합운동|공원|야외|축구장|구장|트랙).*");
            case "체육관": return text.matches(".*(체육관|체육센터|스포츠센터|실내체육|체육문화|다목적홀|배드민턴장|체육시설).*");
            default: return false;
        }
    }

    private String classifyVenueType(String placeName, String categoryName) {
        String text = placeName + " " + categoryName;
        for (String type : List.of("운동장", "체육관", "학교")) {
            if (matchesType(text, type)) return type;
        }
        return "기타";
    }

    private boolean isMatchTimePassed(String matchDate, String endTime) {
        if (matchDate == null || matchDate.trim().isEmpty()) return false;
        try {
            String datePart = matchDate.trim().substring(0, 10);
            String timePart = "23:59";
            if (endTime != null && endTime.trim().length() >= 5) {
                timePart = endTime.trim().substring(0, 5);
            } else if (matchDate.contains("~")) {
                String afterTilde = matchDate.substring(matchDate.indexOf("~") + 1).trim();
                if (afterTilde.length() >= 5) {
                    timePart = afterTilde.substring(0, 5);
                }
            }
            LocalDateTime endDt = LocalDateTime.parse(datePart + " " + timePart, DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"));
            return LocalDateTime.now().isAfter(endDt);
        } catch (Exception e) {
            return false;
        }
    }
}