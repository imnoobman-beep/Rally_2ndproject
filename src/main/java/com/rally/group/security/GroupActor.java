package com.rally.group.security;

import com.rally.group.exception.GroupActionException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import java.security.Principal;
import java.util.Set;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
public class GroupActor {
    private static final Set<String> LOOPBACK_ADDRESSES = Set.of("127.0.0.1", "::1", "0:0:0:0:0:0:0:1");
    private final boolean demoEnabled;

    public GroupActor(@Value("${RALLY_GROUP_DEMO_ENABLED:false}") boolean demoEnabled) {
        this.demoEnabled = demoEnabled;
    }

    public String optional(HttpServletRequest request) {
        Principal principal = request.getUserPrincipal();
        if (principal != null) {
            String name = principal.getName();
            if (name != null && !name.isBlank() && name.length() <= 180) return "user:" + name;
            throw new GroupActionException(HttpStatus.UNAUTHORIZED, "사용자 정보를 확인할 수 없습니다.");
        }
        HttpSession session = request.getSession(false);
        if (session != null) {
            Object loginId;
            try {
                loginId = session.getAttribute("loginId");
            } catch (IllegalStateException invalidated) {
                // A concurrent logout invalidated the session. Do not fall back to demo privileges.
                return null;
            }
            if (loginId instanceof String) {
                String id = (String) loginId;
                if (!id.isBlank() && id.length() <= 180) return "user:" + id;
                throw new GroupActionException(HttpStatus.UNAUTHORIZED, "사용자 정보를 확인할 수 없습니다.");
            }
        }
        if (!demoEnabled || !isLocalRequest(request)) return null;
        String demo = request.getHeader("X-Rally-Demo-Actor");
        if ("host".equals(demo)) return "demo:host";
        return "guest".equals(demo) ? "demo:guest" : null;
    }

    private boolean isLocalRequest(HttpServletRequest request) {
        String host = request.getServerName();
        return LOOPBACK_ADDRESSES.contains(request.getRemoteAddr())
                && LOOPBACK_ADDRESSES.contains(request.getLocalAddr())
                && ("localhost".equalsIgnoreCase(host) || LOOPBACK_ADDRESSES.contains(host) || "[::1]".equals(host))
                && request.getHeader("Forwarded") == null
                && request.getHeader("X-Forwarded-For") == null
                && request.getHeader("X-Forwarded-Host") == null;
    }

    public String require(HttpServletRequest request) {
        String actor = optional(request);
        if (actor == null) {
            throw new GroupActionException(HttpStatus.UNAUTHORIZED, "로그인 후 이용할 수 있습니다.");
        }
        return actor;
    }

    public static String label(String actor) {
        if ("demo:host".equals(actor)) return "테스트 주최자";
        if ("demo:guest".equals(actor)) return "테스트 참가자";
        return actor.substring(actor.indexOf(':') + 1);
    }

    public static String publicLabel(String actor) {
        return actor.startsWith("demo:") ? label(actor) : "랠리 회원";
    }
}
