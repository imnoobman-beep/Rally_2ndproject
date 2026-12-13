package com.rally.analysis.command;

import org.springframework.stereotype.Service;

import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;

@Service
public class AnalysisWriteCommand implements AnalysisCommand<AnalysisDto, Integer> {
	
	private final AnalysisDao dao;
	public AnalysisWriteCommand(AnalysisDao dao) {
		this.dao=dao;
	}
	
	@Override
	public Integer execute(AnalysisDto dto) {
		String title = dto.getTitle();
		String originalName=dto.getOriginalName();
		String videoPath = dto.getVideoPath();
		 //dto에 담긴 데이터를 가져오는 방식
		return dao.write(title, originalName, videoPath);
	}
	
}
