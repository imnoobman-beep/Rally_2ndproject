package com.rally.group.security;

import com.rally.group.command.GroupActionException;
import javax.servlet.http.HttpServletRequest;
import java.security.Principal;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
public class GroupActor {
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
        String demo = demoEnabled ? request.getHeader("X-Rally-Demo-Actor") : null;
        if ("host".equals(demo) || "guest".equals(demo)) return "demo:" + demo;
        return null;
    }

    public String require(HttpServletRequest request) {
        String actor = optional(request);
        if (actor == null) {
            throw new GroupActionException(HttpStatus.UNAUTHORIZED, "로그인 또는 개발용 사용자 설정이 필요합니다.");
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
