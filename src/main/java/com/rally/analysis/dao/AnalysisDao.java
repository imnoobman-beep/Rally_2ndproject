package com.rally.analysis.dao;

import java.util.List;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import com.rally.analysis.dto.AnalysisDto;

@Repository
public class AnalysisDao {
    private final JdbcTemplate jdbc;

    public AnalysisDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

 // 로그인 회원의 영상 목록 조회
    public List<AnalysisDto> findByMemberId(String memberId) {

        String sql =
                "SELECT * FROM analysis_job "
              + "WHERE member_id = ? "
              + "ORDER BY id DESC";

        return jdbc.query(sql, (rs, rowNum) -> {

            AnalysisDto dto = new AnalysisDto();

            dto.setId(rs.getLong("id"));
            dto.setMemberId(rs.getString("member_id"));
            dto.setTitle(rs.getString("title"));
            dto.setOriginalName(rs.getString("original_name"));
            dto.setVideoPath(rs.getString("video_path"));
            dto.setResultPath(rs.getString("result_path"));
            dto.setStatus(rs.getString("status"));
            dto.setCreatedAt(rs.getTimestamp("created_at"));
            dto.setCompletedAt(rs.getTimestamp("completed_at"));
            dto.setErrorMessage(rs.getString("error_message"));

            return dto;

        }, memberId);
    }
 // 영상 정보 등록
    public int write(
            String memberId,
            String title,
            String originalName,
            String videoPath) {

        String sql =
                "INSERT INTO analysis_job "
              + "(member_id, title, original_name, video_path) "
              + "VALUES (?, ?, ?, ?)";

        return jdbc.update(
                sql,
                memberId,
                title,
                originalName,
                videoPath
        );
    }
 // 영상 분석 상태 업데이트
    public int updateStatus(String videoId, String status) {

        String sql =
                "UPDATE analysis_job "
              + "SET status = ?, "
              + "completed_at = CASE "
              + "WHEN ? = 'COMPLETED' THEN NOW() "
              + "ELSE NULL END "
              + "WHERE SUBSTRING_INDEX("
              + "SUBSTRING_INDEX(REPLACE(video_path, CHAR(92), '/'), '/', -1), "
              + "'.', 1) = ? "
              + "AND status IN ('PENDING', 'PROCESSING') "
              + "AND status <> ? "
              + "AND NOT (status = 'PROCESSING' AND ? = 'PENDING')";

        return jdbc.update(
                sql,
                status,
                status,
                videoId,
                status,
                status
        );
    }
 // 로그인 회원의 특정 영상 조회
    public AnalysisDto findMyVideo(
            String videoId,
            String memberId) {

        String sql =
                "SELECT * FROM analysis_job "
              + "WHERE member_id = ? "
              + "AND SUBSTRING_INDEX("
              + "SUBSTRING_INDEX(REPLACE(video_path, CHAR(92), '/'), '/', -1), "
              + "'.', 1) = ?";

        List<AnalysisDto> list = jdbc.query(
                sql,
                (rs, rowNum) -> {

                    AnalysisDto dto = new AnalysisDto();

                    dto.setId(rs.getLong("id"));
                    dto.setMemberId(rs.getString("member_id"));
                    dto.setTitle(rs.getString("title"));
                    dto.setVideoPath(rs.getString("video_path"));
                    dto.setResultPath(rs.getString("result_path"));
                    dto.setStatus(rs.getString("status"));

                    return dto;

                },
                memberId,
                videoId
        );

        // 영상이 없는 경우
        if (list.isEmpty()) {
            return null;
        }

        return list.get(0);
    }
 // 본인 영상 분석 기록 삭제
    public int delete(long id, String memberId) {

        String sql =
                "DELETE FROM analysis_job "
              + "WHERE id = ? "
              + "AND member_id = ? "
              + "AND status IN ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED')";

        return jdbc.update(
                sql,
                id,
                memberId
        );
    }
}
