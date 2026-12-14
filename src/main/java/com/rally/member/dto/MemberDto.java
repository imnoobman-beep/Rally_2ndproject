package com.rally.member.dto;

public class MemberDto {
    private String id;
    private String pw;
    private String name;
    private String email;
    private String role;        // USER, ADMIN
    private String patternCode; // 3x3 패턴 문자열 (예: "0-1-2-5-8")
    private String provider;    // LOCAL, KAKAO, NAVER, GOOGLE
    private String joinDate;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getPw() { return pw; }
    public void setPw(String pw) { this.pw = pw; }
    public String getName() { return name; }
    public void setName(String name) { this.name = name; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public String getRole() { return role; }
    public void setRole(String role) { this.role = role; }
    public String getPatternCode() { return patternCode; }
    public void setPatternCode(String patternCode) { this.patternCode = patternCode; }
    public String getProvider() { return provider; }
    public void setProvider(String provider) { this.provider = provider; }
    public String getJoinDate() { return joinDate; }
    public void setJoinDate(String joinDate) { this.joinDate = joinDate; }
}