package com.rally.analysis.command;

import java.util.List;

import com.rally.analysis.dto.AnalysisDto;

public interface AnalysisCommand<T,R> {
    R execute(T data);
}