package com.rally.group.dto;

import java.util.List;

public final class GroupPersonal {
    public static class Favorites {
        public final List<ClubDto> clubs;
        public final List<RecruitmentDto> recruitments;

        public Favorites(List<ClubDto> clubs, List<RecruitmentDto> recruitments) {
            this.clubs = clubs;
            this.recruitments = recruitments;
        }
    }

    public static class Alert {
        public final long id;
        public final String kind, title, createdAt;
        public final Long clubId, recruitmentId;
        public final boolean read;

        public Alert(long id, String kind, String title, String createdAt, Long clubId, Long recruitmentId, boolean read) {
            this.id = id;
            this.kind = kind;
            this.title = title;
            this.createdAt = createdAt;
            this.clubId = clubId;
            this.recruitmentId = recruitmentId;
            this.read = read;
        }
    }
}
