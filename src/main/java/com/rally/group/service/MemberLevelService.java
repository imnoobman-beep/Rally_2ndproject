package com.rally.group.service;

import com.rally.group.dao.MemberLevelDao;
import com.rally.group.dto.MemberLevel;
import java.time.Year;
import java.time.ZoneId;
import java.util.Set;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class MemberLevelService {
    private static final Set<String> GRADES = Set.of("왕초심", "초심", "D", "C", "B", "A", "준자강", "자강");
    private final MemberLevelDao levels;

    public MemberLevelService(MemberLevelDao levels) {
        this.levels = levels;
    }

    public MemberLevel view(String actor) {
        return levels.find(memberId(actor)).orElseThrow(() -> missing("회원 정보를 찾을 수 없습니다."));
    }

    public MemberLevel save(String actor, MemberLevel input) {
        view(actor);
        input.localGrade = grade(input.localGrade);
        input.nationalGrade = grade(input.nationalGrade);
        if (input.playingSince != null) {
            number(input.playingSince, 1950, Year.now(ZoneId.of("Asia/Seoul")).getValue(), "배드민턴 시작 연도");
        }
        levels.save(memberId(actor), input);
        return view(actor);
    }

    private static String memberId(String actor) {
        return actor.substring("user:".length());
    }

    private static String grade(String value) {
        if (value == null || value.isBlank()) return null;
        if (!GRADES.contains(value)) throw invalid("급수를 목록에서 선택해 주세요.");
        return value;
    }
}
