package com.rally.group.service;

import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.RecruitmentApplicationDao;
import com.rally.group.dao.RecruitmentTalkDao;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.Type;
import com.rally.group.dto.RecruitmentTalk;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class RecruitmentTalkService {
    private final RecruitmentService posts;
    private final RecruitmentApplicationDao applications;
    private final RecruitmentTalkDao talks;
    private final GroupAlertDao alerts;

    public RecruitmentTalkService(RecruitmentService posts, RecruitmentApplicationDao applications,
            RecruitmentTalkDao talks, GroupAlertDao alerts) {
        this.posts = posts;
        this.applications = applications;
        this.talks = talks;
        this.alerts = alerts;
    }

    public RecruitmentTalk view(long id, String actor, Long before) {
        RecruitmentDto post = posts.requirePost(id);
        requireParticipant(post, actor);
        if (before == null) alerts.readTalk(actor, id);
        return new RecruitmentTalk(talks.participants(id), talks.messages(id, actor, before), !post.isCancelled());
    }

    public RecruitmentTalk write(long id, String actor, String body) {
        return posts.change(id, post -> {
            requireParticipant(post, actor);
            if (post.isCancelled()) throw conflict("취소되거나 삭제된 모집에서는 대화할 수 없습니다.");
            talks.add(id, actor, text(body, "메시지", 500, true));
            for (String recipient : talks.participantActors(id)) {
                if (!recipient.equals(actor)) alerts.sendTalk(recipient, "새 대화 · " + post.title, post.clubId, id);
            }
            return view(id, actor, null);
        });
    }

    public RecruitmentTalk delete(long id, long messageId, String actor) {
        return posts.change(id, post -> {
            requireParticipant(post, actor);
            if (!talks.delete(id, messageId, actor)) throw missing("삭제할 수 있는 메시지를 찾지 못했습니다.");
            return view(id, actor, null);
        });
    }

    private void requireParticipant(RecruitmentDto post, String actor) {
        if (!canTalk(post, posts.owns(post, actor), applications.status(post.id, actor).orElse(null))) {
            throw forbidden("모집 작성자와 확정된 참가자만 대화할 수 있습니다.");
        }
    }

    /** Club members already share the club board, so member recruitment has no conversation. */
    static boolean canTalk(RecruitmentDto post, boolean owner, Status status) {
        return post.type != Type.MEMBER && (owner ? post.approved > 0 : status == Status.APPROVED);
    }
}
