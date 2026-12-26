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
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.group.service.MatchLinkService;
import com.rally.match.dao.MatchDao;
import com.rally.match.dto.MatchDto;
import com.rally.match.dto.MatchJournalDto;
import com.rally.match.dto.MatchScoreDto;
import com.rally.match.dto.VenueReviewDto;

@Service
public class MatchService {

    @Autowired
    private MatchDao matchDao;

    // 모임에서 등록하거나 연결한 경기의 공개 여부를 확인합니다.
    @Autowired
    private MatchLinkService matchLinks;

    private final ObjectMapper objectMapper = new ObjectMapper();

    /** 모임에 연결된 경기는 로그인한 참가자에게만 목록에 보여 줍니다. */
    public List<MatchDto> getVisibleMatches(String loginId) {
        Set<Long> hidden = matchLinks.hiddenFrom(loginId);
        List<MatchDto> list = getMatches(loginId);
        list.removeIf(match -> hidden.contains(match.getId()));
        return list;
    }

    public List<MatchDto> getMatches(String memberId) {
        String userId = memberId == null ? "" : memberId; // 비회원은 참가·리뷰 여부가 모두 false입니다.
        List<MatchDto> list = matchDao.findAll(userId);
        Set<Long> reviewedElsewhere = matchLinks.reviewedElsewhere(userId);
        for (MatchDto m : list) {
            boolean timePassed = isMatchTimePassed(m.getMatchDate(), m.getEndTime());
            if ("SCHEDULED".equalsIgnoreCase(m.getStatus()) && timePassed) {
                matchDao.markCompleted(m.getId());
                m.setStatus("COMPLETED");
            }
            boolean isParticipant = m.isJoined() || userId.equals(m.getHostId());
            boolean isDone = "COMPLETED".equalsIgnoreCase(m.getStatus()) || timePassed;
            m.setCanReview(isParticipant && isDone && !m.isReviewed() && !reviewedElsewhere.contains(m.getId()));
        }
        return list;
    }

    public long createMatch(MatchDto dto) {
        if (dto.getVenueType() == null || dto.getVenueType().isEmpty()) {
            dto.setVenueType(classifyVenueType(dto.getLocationName(), ""));
        }
        return matchDao.insert(dto);
    }

    /** 경기 전·중·후 언제든 참여자가 점수를 저장합니다. 이미 완료된 경기는 완료 상태를 유지합니다. */
    public int saveScore(Long id, String memberId, MatchScoreDto score) {
        requireParticipant(id, memberId);
        if (score.getSetScores() == null) score.setSetScores("");
        if (score.getVersion() == null || !validPoint(score.getMyScore()) || !validPoint(score.getOpponentScore())
                || !score.getSetScores().matches("(\\d{1,2}:\\d{1,2}(,\\d{1,2}:\\d{1,2}){0,4})?")) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid score");
        }
        if (!matchDao.updateScore(id, score)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Score was changed by another participant");
        }
        return score.getVersion() + 1;
    }

    private boolean validPoint(Integer point) {
        return point != null && point >= 0 && point <= 99;
    }

    public List<MatchJournalDto> getActivities(Long matchId, String memberId) {
        requireParticipant(matchId, memberId);
        return matchDao.findActivities(matchId, memberId);
    }

    public List<MatchJournalDto> getSelfReviews(String memberId) {
        return matchDao.findSelfReviews(memberId);
    }

    public void saveActivity(Long matchId, String memberId, MatchJournalDto entry) {
        requireFinished(requireParticipant(matchId, memberId));
        matchDao.saveJournal(matchId, memberId, "ACTIVITY", null, journalText(entry));
    }

    public void saveSelfReview(Long matchId, String memberId, MatchJournalDto entry) {
        requireFinished(requireParticipant(matchId, memberId));
        Integer rating = entry.getRating();
        if (rating == null || rating < 1 || rating > 5) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid rating");
        }
        matchDao.saveJournal(matchId, memberId, "SELF", rating, journalText(entry));
    }

    private String journalText(MatchJournalDto entry) {
        String text = entry.getContent() == null ? "" : entry.getContent().trim();
        if (text.isEmpty() || text.length() > 1000) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid content");
        }
        return text;
    }

    /** 등록자와 참가 신청한 회원만 통과합니다. 단식은 두 사람, 복식은 네 사람이 모두 해당됩니다. */
    private MatchDto requireParticipant(Long matchId, String memberId) {
        MatchDto match = matchDao.findById(matchId, memberId);
        if (match == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Match not found");
        if (!match.isJoined() && !memberId.equals(match.getHostId())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Participants only");
        }
        return match;
    }

    private boolean isFinished(MatchDto match) {
        return "COMPLETED".equalsIgnoreCase(match.getStatus())
                || isMatchTimePassed(match.getMatchDate(), match.getEndTime());
    }

    private void requireFinished(MatchDto match) {
        if (!isFinished(match)) throw new ResponseStatusException(HttpStatus.CONFLICT, "Match is not finished");
    }

    // 끝난 경기의 참여자가 바뀌면 점수·리뷰 권한도 바뀌므로 참가 신청과 취소를 막습니다.
    private MatchDto requireOpen(Long matchId, String memberId) {
        MatchDto match = matchDao.findById(matchId, memberId);
        if (match == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Match not found");
        if (isFinished(match)) throw new ResponseStatusException(HttpStatus.CONFLICT, "Match is finished");
        return match;
    }

    /** 등록자만 삭제합니다. 다른 참가자와 함께한 기록이 남은 경기는 모두의 이력이므로 삭제하지 않습니다. */
    public void deleteMatch(Long id, String loginId) {
        MatchDto match = matchDao.findById(id, loginId);
        if (match == null) return;
        if (!loginId.equals(match.getHostId())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Only the host can delete a match");
        }
        boolean alone = match.getParticipantCount() <= (match.isJoined() ? 1 : 0);
        if ((!alone && hasRecords(id)) || !matchDao.delete(id, match.getScoreVersion())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Match has records");
        }
    }

    /** 점수, 활동, 리뷰, 연결된 영상 분석 중 하나라도 남은 경기. */
    public boolean hasRecords(long matchId) {
        return matchDao.hasRecords(matchId) || matchLinks.hasAnalysis(matchId);
    }

    public void joinMatch(Long matchId, String memberId) {
        if (matchLinks.isLinked(matchId)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Club match: participants are chosen in the club");
        }
        int capacity = capacity(requireOpen(matchId, memberId).getMatchType());
        if (!matchDao.joinMatch(matchId, memberId, capacity, () -> matchLinks.isLinked(matchId))) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Match is full");
        }
    }

    private static int capacity(String matchType) {
        return "단식".equals(matchType) ? 2 : "복식".equals(matchType) ? 4 : Integer.MAX_VALUE;
    }

    public void cancelJoin(Long matchId, String memberId) {
        MatchDto match = requireOpen(matchId, memberId);
        if (!matchDao.cancelJoin(matchId, memberId) && match.isJoined()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Match has a score");
        }
    }

    public Map<String, Object> submitReview(Long matchId, String userId, VenueReviewDto review) {
        Map<String, Object> res = new HashMap<>();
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

        if (matchLinks.reviewedElsewhere(userId).contains(matchId)) {
            res.put("ok", false);
            res.put("message", "같은 모임에서 이미 구장 리뷰를 작성했습니다.");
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
        List<VenueReviewDto> list = matchDao.findReviews(venueType, keyword);
        Set<Long> repeated = matchLinks.repeatedReviews();
        list.removeIf(review -> repeated.contains(review.getId()));
        // 모임 참가자가 쓴 리뷰도 같은 조건으로 함께 보여 줍니다.
        String word = keyword == null ? "" : keyword.trim().toLowerCase(Locale.ROOT);
        for (VenueReviewDto review : matchLinks.eventReviews()) {
            boolean typed = venueType == null || venueType.isEmpty() || "전체".equals(venueType)
                    || venueType.equals(review.getVenueType());
            String place = review.getLocationName() + "\n" + review.getLocationAddress();
            if (typed && place.toLowerCase(Locale.ROOT).contains(word)) list.add(review);
        }
        list.sort(Comparator.comparing(VenueReviewDto::getCreatedAt).reversed());
        return list;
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