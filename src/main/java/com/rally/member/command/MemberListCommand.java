package com.rally.member.command;

import java.util.Map;
import com.rally.member.dao.MemberDao;

public class MemberListCommand implements MemberCommand {
    @Override
    public void execute(Map<String, Object> model) {
        MemberDao dao = new MemberDao();
        model.put("members", dao.getMemberList());
    }
}