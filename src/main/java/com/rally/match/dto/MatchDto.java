package com.rally.match.dto;

public class MatchDto {
    private final long id;
    private final String title;

    public MatchDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
