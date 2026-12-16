package com.rally;

import com.rally.group.service.GroupService;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

@Controller
public class ApiIndex {
    private final GroupService groups;

    public ApiIndex(GroupService groups) {
        this.groups = groups;
    }

    @GetMapping("/")
    public String home(Model model) {
        model.addAttribute("groups", groups.list());
        return "forward:/WEB-INF/views/home.jsp";
    }
}
