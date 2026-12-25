package com.rally.group.service;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.GroupFavoriteDao;
import com.rally.group.dao.GroupFavoriteDao.Target;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.GroupPersonal.*;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import java.util.List;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class GroupPersonalService {
    private final ClubDao clubs;
    private final RecruitmentDao posts;
    private final GroupFavoriteDao favorites;
    private final GroupAlertDao alerts;

    public GroupPersonalService(ClubDao clubs, RecruitmentDao posts, GroupFavoriteDao favorites, GroupAlertDao alerts) {
        this.clubs = clubs;
        this.posts = posts;
        this.favorites = favorites;
        this.alerts = alerts;
    }

    public Favorites favorites(String actor) {
        return new Favorites(clubs.saved(actor), posts.saved(actor));
    }

    public boolean favorite(String actor, Target target, long id) {
        return favorites.contains(actor, target, id);
    }

    public boolean save(String actor, Target target, long id, Boolean saved) {
        if (saved == null) throw invalid("관심 등록 여부를 선택해 주세요.");
        if (saved) {
            if (target == Target.CLUB) {
                clubs.owner(id).orElseThrow(() -> missing("동호회를 찾을 수 없습니다."));
            } else {
                posts.findById(id).filter(post -> post.lifecycle != Lifecycle.DELETED)
                        .orElseThrow(() -> missing("모집 글을 찾을 수 없습니다."));
            }
        }
        favorites.save(actor, target, id, saved);
        return saved;
    }

    public List<Alert> inbox(String actor, Long before) {
        if (before == null) alerts.addReminders(actor);
        return alerts.inbox(actor, before);
    }

    public int unread(String actor) {
        alerts.addReminders(actor);
        return alerts.unread(actor);
    }

    public void read(String actor, Long id) {
        if (!alerts.read(actor, id)) throw missing("알림을 찾을 수 없습니다.");
    }
}
