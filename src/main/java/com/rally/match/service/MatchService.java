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

    public void createMatch(MatchDto dto) {
        if (dto.getVenueType() == null || dto.getVenueType().isEmpty()) {
            dto.setVenueType(classifyVenueType(dto.getLocationName(), ""));
        }
        matchDao.insert(dto);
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

        review.setMatchId(matchId);
        review.setMemberId(userId);
        review.setLocationName(match.getLocationName());
        review.setLocationAddress(match.getLocationAddress());
        review.setVenueType(match.getVenueType());
        matchDao.insertReview(review);

        res.put("ok", true);
        res.put("message", "배드민턴장 리뷰가 등록되었습니다.");
        return res;
    }

    public List<VenueReviewDto> getVenueReviews(String venueType, String keyword) {
        return matchDao.findReviews(venueType, keyword);
    }

    @SuppressWarnings("rawtypes")
    public List searchPlaces(String query, String venueTypeFilter) {
        List results = new ArrayList<>();
        String apiKey = System.getenv("KAKAO_REST_API_KEY");
        if (apiKey == null || apiKey.trim().isEmpty()) {
            return results;
        }

        String baseQuery = (query == null || query.trim().isEmpty()) ? "배드민턴" : query.trim();
        if (!baseQuery.contains("배드민턴") && !"전체".equals(venueTypeFilter) && venueTypeFilter != null && !venueTypeFilter.isEmpty()) {
            baseQuery = baseQuery + " " + venueTypeFilter;
        } else if (!baseQuery.contains("배드민턴")) {
            baseQuery = baseQuery + " 배드민턴";
        }

        try {
            String encoded = URLEncoder.encode(baseQuery, StandardCharsets.UTF_8.name());
            URL url = new URL("https://dapi.kakao.com/v2/local/search/keyword.json?size=15&query=" + encoded);
            HttpURLConnection conn = (HttpURLConnection) url.openConnection();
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

                        if (venueTypeFilter != null && !venueTypeFilter.isEmpty() && !"전체".equals(venueTypeFilter)) {
                            if (!venueTypeFilter.equals(detectedType)) {
                                continue;
                            }
                        }

                        Map<String, Object> item = new LinkedHashMap<>();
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
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return results;
    }

    private String classifyVenueType(String placeName, String categoryName) {
        String text = (placeName + " " + categoryName);
        if (text.contains("학교") || text.contains("초등") || text.contains("중학교") || text.contains("고등학교") || text.contains("대학교")) {
            return "학교";
        }
        if (text.contains("운동장") || text.contains("공원") || text.contains("야외") || text.contains("공설")) {
            return "운동장";
        }
        return "체육관";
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