package com.rally.admin;

import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

// Never trust a role or member id sent by the Flutter client.
@Component
public class AdminAccess {
    private final JdbcTemplate jdbc;
    public AdminAccess(JdbcTemplate jdbc) { this.jdbc=jdbc; }
    public String requireAdmin(HttpServletRequest request) {
        HttpSession session=request.getSession(false);
        Object id=session==null?null:session.getAttribute("loginId");
        if(!(id instanceof String)) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED,"Login required");
        String actor=(String)id;
        if(jdbc.queryForList("SELECT id FROM member WHERE id=? AND role='ADMIN'",actor).isEmpty())
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Administrator required");
        return actor;
    }
}