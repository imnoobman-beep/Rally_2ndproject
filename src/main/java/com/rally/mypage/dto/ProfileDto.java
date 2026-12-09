package com.rally.mypage.dto;

public class ProfileDto {
    private final long id;
    private final String title;

    public ProfileDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
