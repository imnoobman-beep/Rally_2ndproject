package com.rally.group.command;

import com.rally.group.dao.PartnerPreferenceDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.PartnerHome;
import com.rally.group.dto.PartnerHome.Preference;
import com.rally.group.dto.PartnerHome.Suggestion;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.State;
import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import static com.rally.group.command.GroupInput.*;

@Service
public class PartnerCommand {
    private static final ZoneId CLUB_ZONE = ZoneId.of("Asia/Seoul");
    private final PartnerPreferenceDao preferences;
    private final RecruitmentDao posts;

    public PartnerCommand(PartnerPreferenceDao preferences, RecruitmentDao posts) {
        this.preferences = preferences;
        this.posts = posts;
    }

    public PartnerHome view(String actor) {
        Preference preference = preferences.load(actor);
        List<Suggestion> suggestions = posts.availablePartners(actor).stream()
                .filter(post -> post.state == State.OPEN)
                .map(post -> new Suggestion(post, reasons(preference, post)))
                .sorted(Comparator.<Suggestion>comparingInt(suggestion -> suggestion.reasons.size()).reversed()
                        .thenComparing(suggestion -> Instant.parse(suggestion.post.startsAt))
                        .thenComparingLong(suggestion -> suggestion.post.id))
                .limit(30).collect(Collectors.toList());
        return new PartnerHome(preference, suggestions, posts.partnerMatches(actor));
    }

    public PartnerHome save(String actor, Preference input) {
        String location = text(input.location, "장소 키워드", 120, false);
        String format = text(input.format, "경기 방식", 24, false);
        String period = text(input.period, "활동 시간대", 16, false);
        if (!Set.of("", "SINGLES", "DOUBLES", "MIXED_DOUBLES").contains(format)) throw invalid("경기 방식을 선택해 주세요.");
        if (!Set.of("", "MORNING", "AFTERNOON", "EVENING").contains(period)) throw invalid("활동 시간대를 선택해 주세요.");
        preferences.save(actor, new Preference(location, format, period));
        return view(actor);
    }

    private List<String> reasons(Preference preference, RecruitmentDto post) {
        List<String> reasons = new ArrayList<>();
        if (!preference.location.isEmpty()
                && post.location.toLowerCase(Locale.ROOT).contains(preference.location.toLowerCase(Locale.ROOT))) {
            reasons.add("장소 일치");
        }
        if (!preference.format.isEmpty() && preference.format.equals(post.format)) reasons.add("경기 방식 일치");
        int hour = Instant.parse(post.startsAt).atZone(CLUB_ZONE).getHour();
        String period = hour < 12 ? "MORNING" : hour < 18 ? "AFTERNOON" : "EVENING";
        if (period.equals(preference.period)) reasons.add("시간대 일치");
        return reasons;
    }
}
