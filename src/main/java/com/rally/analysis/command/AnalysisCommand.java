package com.rally.analysis.command;

import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class AnalysisCommand {
    private final AnalysisDao dao;

    public AnalysisCommand(AnalysisDao dao) {
        this.dao = dao;
    }

    public List<AnalysisDto> list() {
        return dao.findAll();
    }
}
