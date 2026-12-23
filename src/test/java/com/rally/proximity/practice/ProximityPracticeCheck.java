package com.rally.proximity.practice;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.proximity.practice.controller.ProximityPracticeController;
import com.rally.proximity.practice.dao.ProximityPracticeDao;
import com.rally.proximity.practice.dto.ProximityPracticeSession;
import com.rally.proximity.practice.service.ProximityPracticeService;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.stream.Collectors;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

/** DB 없이 컨트롤러/서비스 검증 및 JSON 계약을 확인하는 독립 실행 테스트. */
public final class ProximityPracticeCheck {
    private static int checks;

    private static void equal(Object expected, Object actual) {
        if (!Objects.equals(expected, actual))
            throw new AssertionError("Expected " + expected + ", got " + actual);
        checks++;
    }

    private static void invalid(Runnable call) {
        try {
            call.run();
        } catch (ResponseStatusException error) {
            equal(HttpStatus.BAD_REQUEST, error.getStatus());
            return;
        }
        throw new AssertionError("Expected HTTP 400");
    }

    private static ProximityPracticeSession.Input input(Integer observer, Integer participant, Long start, Long end) {
        ProximityPracticeSession.Input input = new ProximityPracticeSession.Input();
        input.observerId = observer;
        input.participantId = participant;
        input.startedAtMs = start;
        input.endedAtMs = end;
        return input;
    }

    private static final class MemoryDao extends ProximityPracticeDao {
        final List<ProximityPracticeSession> data = new ArrayList<>();
        int saveCalls;

        MemoryDao() { super(null); }

        @Override public ProximityPracticeSession save(int observer, int participant, long start, long end) {
            saveCalls++;
            return data.stream().filter(row -> row.observerId == observer
                    && row.participantId == participant && row.startedAtMs == start && row.endedAtMs == end)
                    .findFirst().orElseGet(() -> {
                        ProximityPracticeSession row =
                                new ProximityPracticeSession(data.size() + 1L, observer, participant, start, end);
                        data.add(row);
                        return row;
                    });
        }

        @Override public List<ProximityPracticeSession> findByObserver(int observer) {
            return data.stream().filter(row -> row.observerId == observer).collect(Collectors.toList());
        }
    }

    private static void checkProfile(boolean active) {
        try (AnnotationConfigApplicationContext context = new AnnotationConfigApplicationContext()) {
            if (active) context.getEnvironment().setActiveProfiles("ble-practice");
            // DataSource 생성만 하며 실제 DB 연결은 하지 않는다.
            context.registerBean(JdbcTemplate.class,
                    () -> new JdbcTemplate(new DriverManagerDataSource("jdbc:mysql://127.0.0.1:3306/rally")));
            context.scan("com.rally.proximity.practice");
            context.refresh();
            equal(active ? 1 : 0, context.getBeansOfType(ProximityPracticeController.class).size());
            equal(active ? 1 : 0, context.getBeansOfType(ProximityPracticeService.class).size());
            equal(active ? 1 : 0, context.getBeansOfType(ProximityPracticeDao.class).size());
        }
    }

    public static void main(String[] args) throws Exception {
        checkProfile(false);
        checkProfile(true);
        MemoryDao dao = new MemoryDao();
        ProximityPracticeController controller = new ProximityPracticeController(new ProximityPracticeService(dao));
        long start = 1_800_000_000_000L;
        long end = start + 10_000L;

        equal(List.of("ble-practice"), List.of(ProximityPracticeController.class.getAnnotation(Profile.class).value()));
        equal(0, controller.list(101).size());

        invalid(() -> controller.save(null));
        invalid(() -> controller.save(input(null, 102, start, end)));
        invalid(() -> controller.save(input(101, null, start, end)));
        invalid(() -> controller.save(input(7, 102, start, end)));
        invalid(() -> controller.save(input(101, 101, start, end)));
        invalid(() -> controller.save(input(101, 102, null, end)));
        invalid(() -> controller.save(input(101, 102, start, null)));
        invalid(() -> controller.save(input(101, 102, start, start - 1)));
        invalid(() -> controller.save(input(101, 102, start, start + 9_999)));
        invalid(() -> controller.save(input(101, 102, 0L, end)));
        invalid(() -> controller.save(input(101, 102, start, Long.MAX_VALUE)));
        invalid(() -> controller.list(999));
        equal(0, dao.saveCalls);

        ObjectMapper mapper = new ObjectMapper();
        ProximityPracticeSession.Input request = mapper.readValue(
                "{\"observerId\":101,\"participantId\":102,\"startedAtMs\":" + start
                        + ",\"endedAtMs\":" + end + "}", ProximityPracticeSession.Input.class);
        ProximityPracticeSession first = controller.save(request);
        equal(10_000L, first.getDurationMs());
        equal(101, first.observerId);
        equal(102, first.participantId);

        // Controller/Service가 재요청에 정상 응답한다. 실제 DB 유니크 키는 별도 통합 검증 대상이다.
        equal(first.id, controller.save(request).id);
        equal(1, dao.data.size());

        ProximityPracticeSession second = controller.save(input(102, 101, start, end));
        equal(true, first.id != second.id);
        equal(2, dao.data.size());
        equal(1, controller.list(101).size());
        equal(1, controller.list(102).size());
        equal(second.id, controller.list(102).get(0).id);

        // 서버 응답 JSON 필드 계약을 검증한다.
        var json = mapper.readTree(mapper.writeValueAsString(first));
        equal(first.id, json.get("id").asLong());
        equal(101, json.get("observerId").asInt());
        equal(102, json.get("participantId").asInt());
        equal(start, json.get("startedAtMs").asLong());
        equal(end, json.get("endedAtMs").asLong());
        equal(10_000L, json.get("durationMs").asLong());

        System.out.println("PASS: " + checks + " controller/service/JSON checks");
    }
}

