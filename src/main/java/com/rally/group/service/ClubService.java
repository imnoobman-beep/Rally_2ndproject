package com.rally.group.service;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.ClubDto;
import com.rally.group.dto.RecruitmentDto.State;
import java.util.List;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class ClubService {
    private final ClubDao clubs;
    private final RecruitmentDao posts;

    public ClubService(ClubDao clubs, RecruitmentDao posts) {
        this.clubs = clubs;
        this.posts = posts;
    }

    public List<ClubDto> search(String actor, String name, String region, int day, String period,
            Integer maxFee, boolean recruiting, String sort) {
        int weekday = day == 0 ? 0 : 1 << (number(day, 1, 7, "요일") - 1);
        return clubs.search(actor, name.strip(), region.strip(), weekday, period, maxFee, recruiting, sort);
    }

    public ClubDto.Detail detail(long id, String actor) {
        ClubDto club = clubs.find(id, actor).orElseThrow(() -> missing("동호회를 찾을 수 없습니다."));
        boolean manager = actor != null && club.membership == Membership.OWNER;
        return new ClubDto.Detail(club, manager, posts.findForClub(id).stream()
                .filter(post -> manager || post.state == State.OPEN).collect(Collectors.toList()));
    }
}
