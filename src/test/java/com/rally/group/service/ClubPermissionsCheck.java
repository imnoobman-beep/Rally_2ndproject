package com.rally.group.service;

import com.rally.group.dao.ClubBoardDao;
import com.rally.group.dto.ClubBoard.*;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.exception.GroupActionException;
import com.rally.group.security.GroupActor;
import java.lang.reflect.Proxy;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.support.SimpleTransactionStatus;
import org.springframework.transaction.support.TransactionCallback;
import org.springframework.transaction.support.TransactionTemplate;

/** Standalone authorization regression checks, without a database or test provider. */
public final class ClubPermissionsCheck {
    private static int checks;

    private static void equal(Object expected, Object actual) {
        if (!java.util.Objects.equals(expected, actual)) {
            throw new AssertionError("Expected " + expected + ", got " + actual);
        }
        checks++;
    }

    private static void denied(HttpStatus expected, Runnable action) {
        try {
            action.run();
        } catch (GroupActionException error) {
            equal(expected, error.status);
            return;
        }
        throw new AssertionError("Expected authorization failure: " + expected);
    }

    private static HttpServletRequest request(String login, String legacyHeader) {
        HttpSession session = login == null ? null : (HttpSession) Proxy.newProxyInstance(
                HttpSession.class.getClassLoader(), new Class<?>[]{HttpSession.class},
                (proxy, method, args) -> "getAttribute".equals(method.getName()) && "loginId".equals(args[0]) ? login : null);
        return (HttpServletRequest) Proxy.newProxyInstance(HttpServletRequest.class.getClassLoader(),
                new Class<?>[]{HttpServletRequest.class}, (proxy, method, args) -> {
                    switch (method.getName()) {
                        case "getSession": return session;
                        case "getHeader":
                            return "X-Rally-Demo-Actor".equals(args[0]) ? legacyHeader : null;
                        default: return null;
                    }
                });
    }

    private static final class Memberships extends ClubCommunityService {
        final Map<String, Membership> roles = new java.util.HashMap<>();
        Memberships() { super(null, null, null, null, null, null, null); }
        @Override void lockClub(long id) { }
        @Override void requireOpen(long id) { }
        @Override boolean manages(long id, String actor) { return status(id, actor) == Membership.OWNER; }
        @Override Membership status(long id, String actor) {
            return id == 1 ? roles.getOrDefault(actor, Membership.NONE) : Membership.NONE;
        }
    }

    private static final class Board extends ClubBoardDao {
        int writes;
        Board() { super(null); }
        private Entry post(String actor, boolean owner) {
            boolean author = "user:author".equals(actor);
            return new Entry(7, Category.GENERAL, "title", "body", "author", "", null, author, author || owner);
        }
        @Override public List<Entry> list(long club, String actor, boolean owner, Category category, Long before) {
            return List.of(post(actor, owner));
        }
        @Override public Optional<Entry> find(long club, long id, String actor, boolean owner) {
            return club == 1 && id == 7 ? Optional.of(post(actor, owner)) : Optional.empty();
        }
        @Override public List<Comment> comments(long id, String actor, boolean owner) { return List.of(); }
        @Override public long create(long club, String actor, Input input, byte[] image) { writes++; return 7; }
        @Override public void edit(long club, long post, Input input, byte[] image) { writes++; }
        @Override public void delete(long club, long post) { writes++; }
        @Override public void comment(long post, String actor, String body) { writes++; }
        @Override public boolean deleteComment(long post, long comment, String actor, boolean owner) {
            if (!owner && !"user:author".equals(actor)) return false;
            writes++;
            return true;
        }
    }

    public static void main(String[] args) {
        GroupActor actors = new GroupActor();
        equal("user:gimmeknow", actors.require(request("gimmeknow", null)));
        equal("user:alice", actors.require(request("alice", "host")));
        equal(null, actors.optional(request(null, null)));
        denied(HttpStatus.UNAUTHORIZED, () -> actors.require(request(null, null)));
        for (String header : List.of("host", "guest", "user:alice")) {
            equal(null, actors.optional(request(null, header)));
            denied(HttpStatus.UNAUTHORIZED, () -> actors.require(request(null, header)));
        }
        denied(HttpStatus.UNAUTHORIZED, () -> actors.require(request(" ", null)));
        denied(HttpStatus.UNAUTHORIZED, () -> actors.require(request("a".repeat(181), null)));

        Memberships memberships = new Memberships();
        memberships.roles.put("user:author", Membership.MEMBER);
        memberships.roles.put("user:member", Membership.MEMBER);
        memberships.roles.put("user:owner", Membership.OWNER);
        memberships.roles.put("user:pending", Membership.PENDING);
        memberships.roles.put("user:former", Membership.CANCELLED);
        memberships.roles.put("user:rejected", Membership.REJECTED);
        Board board = new Board();
        TransactionTemplate transactions = new TransactionTemplate() {
            @Override public <T> T execute(TransactionCallback<T> action) {
                return action.doInTransaction(new SimpleTransactionStatus());
            }
        };
        ClubBoardService service = new ClubBoardService(memberships, board, transactions);
        Input input = new Input();
        input.category = Category.GENERAL;
        input.title = "title";
        input.body = "body";
        for (String actor : List.of("user:outsider", "user:pending", "user:former", "user:rejected")) {
            denied(HttpStatus.FORBIDDEN, () -> service.list(1, actor, null, null));
            denied(HttpStatus.FORBIDDEN, () -> service.detail(1, 7, actor));
            denied(HttpStatus.FORBIDDEN, () -> service.save(1, null, actor, input));
            denied(HttpStatus.FORBIDDEN, () -> service.comment(1, 7, actor, "comment"));
            denied(HttpStatus.FORBIDDEN, () -> service.delete(1, 7, actor));
        }
        equal(0, board.writes);
        denied(HttpStatus.FORBIDDEN, () -> service.detail(2, 7, "user:owner"));
        denied(HttpStatus.NOT_FOUND, () -> service.detail(1, 99, "user:member"));
        equal(false, service.detail(1, 7, "user:member").post.canEdit);
        equal(false, service.detail(1, 7, "user:member").post.canDelete);
        equal(true, service.detail(1, 7, "user:owner").post.canDelete);
        equal(false, service.detail(1, 7, "user:owner").post.canEdit);
        equal(true, service.detail(1, 7, "user:author").post.canEdit);
        denied(HttpStatus.FORBIDDEN, () -> service.save(1, 7L, "user:owner", input));
        denied(HttpStatus.FORBIDDEN, () -> service.delete(1, 7, "user:member"));
        denied(HttpStatus.NOT_FOUND, () -> service.deleteComment(1, 7, 1, "user:member"));
        service.save(1, null, "user:member", input);
        service.comment(1, 7, "user:member", "comment");
        service.save(1, 7L, "user:author", input);
        service.deleteComment(1, 7, 1, "user:owner");
        service.delete(1, 7, "user:owner");
        equal(5, board.writes);
        memberships.roles.put("user:author", Membership.CANCELLED);
        denied(HttpStatus.FORBIDDEN, () -> service.save(1, 7L, "user:author", input));
        System.out.println("Club authorization checks passed: " + checks);
    }
}
