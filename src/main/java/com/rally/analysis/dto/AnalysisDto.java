package com.rally.analysis.dto;

import java.nio.file.Paths;
import java.sql.Timestamp;

import com.fasterxml.jackson.annotation.JsonIgnore;
public class AnalysisDto {
    private long id;
    private String memberId;
    private String title;
    private String originalName;
    private String videoPath;
    private String resultPath;
    private String status;
    private Timestamp createdAt;
    private Timestamp completedAt;
    private String errorMessage;
    
    public AnalysisDto() {
    	
    }
    
    public String getMemberId() {
		return memberId;
	}

	public void setMemberId(String memberId) {
		this.memberId = memberId;
	}

	public AnalysisDto(long id, String title) {
    	this.id=id;
    	this.title=title;
    }
	public long getId() {
		return id;
	}
	public void setId(long id) {
		this.id = id;
	}
	public String getTitle() {
		return title;
	}
	public void setTitle(String title) {
		this.title = title;
	}
	public String getOriginalName() {
		return originalName;
	}
	public void setOriginalName(String originalName) {
		this.originalName = originalName;
	}

	public void setVideoPath(String videoPath) {
		this.videoPath = videoPath;
	}
	
	public void setResultPath(String resultPath) {
		this.resultPath = resultPath;
	}
	public String getStatus() {
		return status;
	}
	public void setStatus(String status) {
		this.status = status;
	}
	public Timestamp getCreatedAt() {
		return createdAt;
	}
	public void setCreatedAt(Timestamp createdAt) {
		this.createdAt = createdAt;
	}
	public Timestamp getCompletedAt() {
		return completedAt;
	}
	public void setCompletedAt(Timestamp completedAt) {
		this.completedAt = completedAt;
	}
	public String getErrorMessage() {
		return errorMessage;
	}
	public void setErrorMessage(String errorMessage) {
		this.errorMessage = errorMessage;
	}
	public AnalysisDto(long id, String title, String originalName, String videoPath, String resultPath, String status,
			Timestamp createdAt, Timestamp completedAt, String errorMessage) {
		super();
		this.id = id;
		this.title = title;
		this.originalName = originalName;
		this.videoPath = videoPath;
		this.resultPath = resultPath;
		this.status = status;
		this.createdAt = createdAt;
		this.completedAt = completedAt;
		this.errorMessage = errorMessage;
	}
	// 영상 경로에서 영상 UUID 추출
	public String getVideoId() {

	    if (videoPath == null || videoPath.isBlank()) {
	        return null;
	    }

	    // 파일명 추출
	    String fileName =
	            Paths.get(videoPath).getFileName().toString();

	    // 확장자 위치 확인
	    int index = fileName.lastIndexOf(".");

	    // 확장자 제거
	    if (index > 0) {
	        return fileName.substring(0, index);
	    }

	    return fileName;
	}
	@JsonIgnore
	public String getVideoPath() {
	    return videoPath;
	}

	@JsonIgnore
	public String getResultPath() {
	    return resultPath;
	}
}
