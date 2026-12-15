package com.rally.match.command;

import com.rally.match.dao.MatchDao;
import com.rally.match.dto.MatchDto;
import org.springframework.stereotype.Service;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.util.List;

@Service
public class MatchCommand {
    private final MatchDao dao;

    public MatchCommand(MatchDao dao) {
        this.dao = dao;
    }

    // 1. 경기 목록 조회
    public List<MatchDto> list() {
        return dao.findAll();
    }

    // 2. 새 경기 등록
    public boolean create(MatchDto dto) {
        if (dto.getTitle() == null || dto.getTitle().trim().isEmpty()) {
            return false;
        }
        return dao.insert(dto) > 0;
    }

    // 2-1. 예정된 경기 수정
    public boolean update(MatchDto dto) {
        if (dto.getId() == null || dto.getTitle() == null || dto.getTitle().trim().isEmpty()) {
            return false;
        }
        return dao.update(dto) > 0;
    }

    // 3. 경기 결과(스코어) 입력 및 완료 처리
    public boolean finish(Long id, int myScore, int opponentScore) {
        return dao.updateResult(id, myScore, opponentScore) > 0;
    }

    // 4. 경기 삭제
    public boolean delete(Long id) {
        return dao.delete(id) > 0;
    }

    // 5. 카카오 로컬 API로 체육관/장소 검색
    public String searchPlaces(String keyword) {
        try {
            String apiKey = System.getenv("KAKAO_REST_API_KEY");
            String encodedQuery = URLEncoder.encode(keyword, StandardCharsets.UTF_8);
            String apiUrl = "https://dapi.kakao.com/v2/local/search/keyword.json?query=" + encodedQuery;

            HttpClient client = HttpClient.newHttpClient();
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(apiUrl))
                    .header("Authorization", "KakaoAK " + apiKey)
                    .GET()
                    .build();

            HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
            return response.body();
        } catch (Exception e) {
            e.printStackTrace();
            return "{\"documents\":[]}";
        }
    }
}