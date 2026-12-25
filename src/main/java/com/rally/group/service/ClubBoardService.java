package com.rally.group.service;

import com.rally.group.dao.ClubBoardDao;
import com.rally.group.dto.ClubBoard.*;
import java.util.List;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;

@Service
public class ClubBoardService {
    private final ClubCommunityService clubs;
    private final ClubBoardDao board;
    private final TransactionTemplate transactions;

    public ClubBoardService(ClubCommunityService clubs, ClubBoardDao board,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.clubs = clubs;
        this.board = board;
        this.transactions = transactions;
    }

    public List<Entry> list(long clubId, String actor, Category category, Long before) {
        return transactions.execute(transaction -> {
            clubs.lockClub(clubId);
            return board.list(clubId, actor, clubs.requireMember(clubId, actor), category, before);
        });
    }

    public Detail detail(long clubId, long postId, String actor) {
        return transactions.execute(transaction -> {
            clubs.lockClub(clubId);
            boolean owner = clubs.requireMember(clubId, actor);
            return new Detail(post(clubId, postId, actor, owner), board.comments(postId, actor, owner));
        });
    }

    public Detail save(long clubId, Long postId, String actor, Input input) {
        return transactions.execute(transaction -> {
            clubs.lockClub(clubId);
            boolean owner = clubs.requireMember(clubId, actor);
            clubs.requireOpen(clubId);
            if (input.category == null) throw invalid("게시판 종류를 선택해 주세요.");
            input.title = text(input.title, "제목", 120, true);
            input.body = text(input.body, "내용", 3000, true);
            if (postId != null && !post(clubId, postId, actor, owner).canEdit) {
                throw forbidden("작성자만 수정할 수 있습니다.");
            }
            byte[] image = BoardImage.decode(input.imageBase64());
            if (postId == null) return detail(clubId, board.create(clubId, actor, input, image), actor);
            board.edit(clubId, postId, input, image);
            return detail(clubId, postId, actor);
        });
    }

    public void delete(long clubId, long postId, String actor) {
        transactions.executeWithoutResult(transaction -> {
            clubs.lockClub(clubId);
            boolean owner = clubs.requireMember(clubId, actor);
            if (!post(clubId, postId, actor, owner).canDelete) throw forbidden("글을 삭제할 권한이 없습니다.");
            board.delete(clubId, postId);
        });
    }

    public Detail comment(long clubId, long postId, String actor, String body) {
        return transactions.execute(transaction -> {
            clubs.lockClub(clubId);
            post(clubId, postId, actor, clubs.requireMember(clubId, actor));
            clubs.requireOpen(clubId);
            board.comment(postId, actor, text(body, "댓글", 500, true));
            return detail(clubId, postId, actor);
        });
    }

    public Detail deleteComment(long clubId, long postId, long commentId, String actor) {
        return transactions.execute(transaction -> {
            clubs.lockClub(clubId);
            boolean owner = clubs.requireMember(clubId, actor);
            post(clubId, postId, actor, owner);
            if (!board.deleteComment(postId, commentId, actor, owner)) {
                throw missing("삭제할 수 있는 댓글을 찾지 못했습니다.");
            }
            return detail(clubId, postId, actor);
        });
    }

    private Entry post(long clubId, long postId, String actor, boolean owner) {
        return board.find(clubId, postId, actor, owner).orElseThrow(() -> missing("게시글을 찾을 수 없습니다."));
    }
}
