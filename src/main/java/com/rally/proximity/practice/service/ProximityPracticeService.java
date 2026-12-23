package com.rally.proximity.practice.service;

import com.rally.proximity.practice.dao.ProximityPracticeDao;
import com.rally.proximity.practice.dto.ProximityPracticeSession;
import java.util.List;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
@Profile("ble-practice")
public class ProximityPracticeService {
    private static final long MIN_DURATION_MS = 10_000L;
    private static final long MAX_TIMESTAMP_MS = 253_402_300_799_999L;

    private final ProximityPracticeDao sessions;

    public ProximityPracticeService(ProximityPracticeDao sessions) {
        this.sessions = sessions;
    }

    public ProximityPracticeSession save(ProximityPracticeSession.Input input) {
        if (input == null) throw invalid("활동 기록이 필요합니다.");
        int observerId = participant(input.observerId);
        int participantId = participant(input.participantId);
        if (observerId == participantId) throw invalid("자기 자신과의 근접 활동은 저장하지 않습니다.");
        if (input.startedAtMs == null || input.endedAtMs == null
                || input.startedAtMs <= 0 || input.endedAtMs > MAX_TIMESTAMP_MS
                || input.endedAtMs < input.startedAtMs
                || input.endedAtMs - input.startedAtMs < MIN_DURATION_MS) {
            throw invalid("시작·종료 시각과 최소 근접 시간 10초를 확인해 주세요.");
        }
        return sessions.save(observerId, participantId, input.startedAtMs, input.endedAtMs);
    }

    public List<ProximityPracticeSession> findByObserver(int observerId) {
        return sessions.findByObserver(participant(observerId));
    }

    private int participant(Integer id) {
        if (id == null || (id != 101 && id != 102)) {
            throw invalid("실습 참가자 101 또는 102만 사용할 수 있습니다.");
        }
        return id;
    }

    private ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, message);
    }
}
