package com.rally.warmup.command;

import com.rally.warmup.dao.WarmupDao;
import com.rally.warmup.dto.WarmupDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class WarmupCommand {
    private final WarmupDao dao;

    public WarmupCommand(WarmupDao dao) {
        this.dao = dao;
    }

    public List<WarmupDto> list() {
        return dao.findAll();
    }
}
