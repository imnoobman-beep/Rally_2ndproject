package com.rally.group.command;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ClubDto;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

@Service
public class ClubCommand {
    private final ClubDao clubs;
    private final RecruitmentDao posts;

    public ClubCommand(ClubDao clubs, RecruitmentDao posts) {
        this.clubs = clubs;
        this.posts = posts;
    }

    public List<ClubDto> search(String name, String region) {
        return clubs.search(name.strip(), region.strip());
    }

    public ClubDto.Detail detail(long id, String actor) {
        ClubDto club = clubs.find(id)
                .orElseThrow(() -> new GroupActionException(HttpStatus.NOT_FOUND, "동호회를 찾을 수 없습니다."));
        return new ClubDto.Detail(club, clubs.isOwner(id, actor), posts.findForClub(id));
    }
}
