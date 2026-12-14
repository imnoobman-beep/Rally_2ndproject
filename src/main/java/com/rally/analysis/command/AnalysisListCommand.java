package com.rally.analysis.command;

import java.util.List;

import org.springframework.stereotype.Service;

import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;

@Service
public class AnalysisListCommand
        implements AnalysisCommand<Void, List<AnalysisDto>> {
	//전달받을 데이터가 없으므로 void 사용 결과는 list<analysisdto>로 반환
    private final AnalysisDao dao;

    public AnalysisListCommand(AnalysisDao dao) {
        this.dao = dao;
    }

    @Override
    public List<AnalysisDto> execute(Void data) {
        return dao.findAll();
    }
}