package com.rally.member.command;

import java.util.Map;

public interface MemberCommand {
    void execute(Map<String, Object> model);
}