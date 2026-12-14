package com.rally.member.command;

import java.util.Map;
import com.rally.member.dao.MemberDao;
import com.rally.member.dto.MemberDto;

public class MemberLoginCommand implements MemberCommand {
    @Override
    public void execute(Map<String, Object> model) {
        String mode = (String) model.getOrDefault("mode", "PASSWORD");
        String id = (String) model.get("id");
        MemberDao dao = new MemberDao();

        MemberDto user = "PATTERN".equals(mode)
                ? dao.loginByPattern(id, (String) model.get("patternCode"))
                : dao.login(id, (String) model.get("pw"));

        model.put("user", user);
    }
}