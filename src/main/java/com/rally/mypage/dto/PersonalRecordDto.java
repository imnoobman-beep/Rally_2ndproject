package com.rally.mypage.dto;

public class PersonalRecordDto {
    private final long id;
    private final String title;

    public PersonalRecordDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
