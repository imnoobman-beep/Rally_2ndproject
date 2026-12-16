package com.rally.group.service;

import com.rally.group.dao.GroupDao;
import com.rally.group.dto.GroupDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class GroupService {
    private final GroupDao dao;

    public GroupService(GroupDao dao) {
        this.dao = dao;
    }

    public List<GroupDto> list() {
        return dao.findAll();
    }

    public void create(String title) {
        if (title == null || title.isBlank() || title.strip().length() > 120) {
            throw new IllegalArgumentException("제목은 1~120자여야 합니다.");
        }
        dao.insert(title.strip());
    }
}
