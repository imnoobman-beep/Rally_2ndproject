package com.rally.group.security;

import com.rally.group.exception.GroupActionException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
public class GroupActor {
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
                // A concurrent logout invalidated the session.
                return null;
            }
            if (loginId instanceof String) {
                String id = (String) loginId;
                if (!id.isBlank() && id.length() <= 180) return "user:" + id;
                throw new GroupActionException(HttpStatus.UNAUTHORIZED, "사용자 정보를 확인할 수 없습니다.");
            }
        }
        return null;
    }

    public String require(HttpServletRequest request) {
        String actor = optional(request);
        if (actor == null) {
            throw new GroupActionException(HttpStatus.UNAUTHORIZED, "로그인 후 이용할 수 있습니다.");
        }
        return actor;
    }

    public static String label(String actor) {
        return actor.startsWith("user:") ? actor.substring(5) : "이전 사용자";
    }

    public static String publicLabel(String actor) {
        return "랠리 회원";
    }
}
