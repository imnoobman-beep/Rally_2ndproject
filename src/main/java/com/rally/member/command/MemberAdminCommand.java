package com.rally.member.command;

import java.util.Map;
import com.rally.member.dao.MemberDao;

public class MemberAdminCommand implements MemberCommand {
    @Override
    public void execute(Map<String, Object> model) {
        String action = (String) model.get("action");
        String targetId = (String) model.get("targetId");
        MemberDao dao = new MemberDao();

        if ("ROLE".equals(action)) {
            String role = (String) model.get("role");
            model.put("success", dao.updateRole(targetId, role));
        } else if ("DELETE".equals(action)) {
            model.put("success", dao.deleteMember(targetId));
        }
    }
}