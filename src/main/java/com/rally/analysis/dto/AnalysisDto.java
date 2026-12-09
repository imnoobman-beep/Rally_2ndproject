package com.rally.analysis.dto;

public class AnalysisDto {
    private final long id;
    private final String title;

    public AnalysisDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
