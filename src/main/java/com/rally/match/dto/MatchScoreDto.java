package com.rally.match.dto;

/** 점수판 저장 요청. 점수는 항상 "등록자 팀 : 상대 팀" 순서입니다. */
public class MatchScoreDto {
    private Integer myScore;
    private Integer opponentScore;
    private String setScores;  // 끝난 세트, 예: "21:15,18:21"
    private Integer version;   // 화면을 열 때 받은 scoreVersion
    private boolean finish;    // true면 경기를 완료 처리

    public Integer getMyScore() { return myScore; }
    public void setMyScore(Integer myScore) { this.myScore = myScore; }

    public Integer getOpponentScore() { return opponentScore; }
    public void setOpponentScore(Integer opponentScore) { this.opponentScore = opponentScore; }

    public String getSetScores() { return setScores; }
    public void setSetScores(String setScores) { this.setScores = setScores; }

    public Integer getVersion() { return version; }
    public void setVersion(Integer version) { this.version = version; }

    public boolean isFinish() { return finish; }
    public void setFinish(boolean finish) { this.finish = finish; }
}
