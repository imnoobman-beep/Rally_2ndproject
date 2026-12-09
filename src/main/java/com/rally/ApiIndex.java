package com.rally;

import com.rally.group.command.GroupCommand;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

@Controller
public class ApiIndex {
    private final GroupCommand groups;

    public ApiIndex(GroupCommand groups) {
        this.groups = groups;
    }

    @GetMapping("/")
    public String home(Model model) {
        model.addAttribute("groups", groups.list());
        return "forward:/WEB-INF/views/home.jsp";
    }
}
