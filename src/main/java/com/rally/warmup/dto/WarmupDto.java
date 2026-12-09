package com.rally.warmup.dto;

public class WarmupDto {
    private final long id;
    private final String title;

    public WarmupDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
