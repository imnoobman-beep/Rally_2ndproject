package com.rally.match.dto;

public class MatchDto {
    private Long id;
    private String title;
    private String matchDate;
    private String endTime;
    private String matchType;
    private String locationName;
    private String locationAddress;
    private String venueType; // 체육관, 학교, 운동장
    private Double latitude;
    private Double longitude;
    private String status;    // SCHEDULED, COMPLETED
    private int myScore;
    private int opponentScore;
    private String hostId;
    private int participantCount;
    private boolean joined;
    private boolean canReview;
    private boolean reviewed;
    private String setScores = "";   // 끝난 세트 점수, 예: "21:15,18:21"
    private int scoreVersion;        // 동시에 저장할 때 서로 덮어쓰지 않도록 확인하는 번호
    private boolean activityWritten;
    private boolean selfReviewed;

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }

    public String getMatchDate() { return matchDate; }
    public void setMatchDate(String matchDate) { this.matchDate = matchDate; }

    public String getEndTime() { return endTime; }
    public void setEndTime(String endTime) { this.endTime = endTime; }

    public String getMatchType() { return matchType; }
    public void setMatchType(String matchType) { this.matchType = matchType; }

    public String getLocationName() { return locationName; }
    public void setLocationName(String locationName) { this.locationName = locationName; }

    public String getLocationAddress() { return locationAddress; }
    public void setLocationAddress(String locationAddress) { this.locationAddress = locationAddress; }

    public String getVenueType() { return venueType; }
    public void setVenueType(String venueType) { this.venueType = venueType; }

    public Double getLatitude() { return latitude; }
    public void setLatitude(Double latitude) { this.latitude = latitude; }

    public Double getLongitude() { return longitude; }
    public void setLongitude(Double longitude) { this.longitude = longitude; }

    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }

    public int getMyScore() { return myScore; }
    public void setMyScore(int myScore) { this.myScore = myScore; }

    public int getOpponentScore() { return opponentScore; }
    public void setOpponentScore(int opponentScore) { this.opponentScore = opponentScore; }

    public String getHostId() { return hostId; }
    public void setHostId(String hostId) { this.hostId = hostId; }

    public int getParticipantCount() { return participantCount; }
    public void setParticipantCount(int participantCount) { this.participantCount = participantCount; }

    public boolean isJoined() { return joined; }
    public void setJoined(boolean joined) { this.joined = joined; }

    public boolean isCanReview() { return canReview; }
    public void setCanReview(boolean canReview) { this.canReview = canReview; }

    public boolean isReviewed() { return reviewed; }
    public void setReviewed(boolean reviewed) { this.reviewed = reviewed; }

    public String getSetScores() { return setScores; }
    public void setSetScores(String setScores) { this.setScores = setScores; }

    public int getScoreVersion() { return scoreVersion; }
    public void setScoreVersion(int scoreVersion) { this.scoreVersion = scoreVersion; }

    public boolean isActivityWritten() { return activityWritten; }
    public void setActivityWritten(boolean activityWritten) { this.activityWritten = activityWritten; }

    public boolean isSelfReviewed() { return selfReviewed; }
    public void setSelfReviewed(boolean selfReviewed) { this.selfReviewed = selfReviewed; }
}