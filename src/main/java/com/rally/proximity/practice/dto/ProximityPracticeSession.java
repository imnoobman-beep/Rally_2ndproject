package com.rally.proximity.practice.dto;

/** BLE 실습용 요청/응답 데이터 모델. 실제 회원 계정과는 무관하다. */
public class ProximityPracticeSession {
    public static class Input {
        public Integer observerId;
        public Integer participantId;
        public Long startedAtMs;
        public Long endedAtMs;
    }

    public final long id;
    public final int observerId;
    public final int participantId;
    public final long startedAtMs;
    public final long endedAtMs;

    public ProximityPracticeSession(long id, int observerId, int participantId,
            long startedAtMs, long endedAtMs) {
        this.id = id;
        this.observerId = observerId;
        this.participantId = participantId;
        this.startedAtMs = startedAtMs;
        this.endedAtMs = endedAtMs;
    }

    /** 활동 시간은 클라이언트가 보내는 값이 아니라 서버에서 계산한다. */
    public long getDurationMs() {
        return endedAtMs - startedAtMs;
    }
}
