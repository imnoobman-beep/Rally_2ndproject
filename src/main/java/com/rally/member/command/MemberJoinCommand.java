package com.rally.member.command;

import java.util.Map;
import com.rally.member.dao.MemberDao;
import com.rally.member.dto.MemberDto;

public class MemberJoinCommand implements MemberCommand {
    @Override
    public void execute(Map<String, Object> model) {
        MemberDto dto = new MemberDto();
        dto.setId((String) model.get("id"));
        dto.setPw((String) model.get("pw"));
        dto.setName((String) model.get("name"));
        dto.setEmail((String) model.get("email"));
        dto.setPatternCode((String) model.get("patternCode"));

        MemberDao dao = new MemberDao();
        model.put("success", dao.joinMember(dto));
    }
}