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

    public List<AnalysisDto> findAll() {
    	//DB에 등록된 모든 영상정보를 번호내림차순으로 조회
    	String sql = "SELECT * FROM analysis_job ORDER BY id DESC";
    	
    	return jdbc.query(sql, (rs,rowNum) ->{
    		//기본생성자를 이용해서 객체 생성
    		AnalysisDto dto=new AnalysisDto();
    		
    		//DB의 값을 가져와 DTO에 저장
    		dto.setId(rs.getLong("id"));
    		dto.setTitle(rs.getString("title"));
    		dto.setOriginalName(rs.getString("original_name"));
    		dto.setVideoPath(rs.getString("video_path"));
    	    dto.setResultPath(rs.getString("result_path"));
    	    dto.setStatus(rs.getString("status"));
    	    dto.setCreatedAt(rs.getTimestamp("created_at"));
    	    dto.setCompletedAt(rs.getTimestamp("completed_at"));
    	    dto.setErrorMessage(rs.getString("error_message"));
    	    
    	    return dto;
    	});
    	
    }
    public int write(String title, String originalName, String videoPath) {
    	String sql="INSERT INTO analysis_job "
    			+"(title, original_name, video_path)"
    			+"values(?, ?, ?)";
    	return jdbc.update(sql, title, originalName, videoPath);
    }
}
