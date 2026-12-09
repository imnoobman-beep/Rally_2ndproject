package com.rally.match.command;

import com.rally.match.dao.MatchDao;
import com.rally.match.dto.MatchDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class MatchCommand {
    private final MatchDao dao;

    public MatchCommand(MatchDao dao) {
        this.dao = dao;
    }

    public List<MatchDto> list() {
        return dao.findAll();
    }
}
