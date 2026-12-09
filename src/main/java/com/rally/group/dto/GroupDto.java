package com.rally.group.dto;

public class GroupDto {
    private final long id;
    private final String title;

    public GroupDto(long id, String title) {
        this.id = id;
        this.title = title;
    }

    public long getId() { return id; }
    public String getTitle() { return title; }
}
