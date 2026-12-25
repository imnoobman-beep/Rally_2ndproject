package com.rally.group.dto;

import java.util.List;

public final class RecruitmentActivity {
    public enum Status { PENDING, APPROVED, REJECTED, CANCELLED }

    public final RecruitmentDto post;
    public final boolean owner;
    public final boolean open;
    public final int remaining;
    public final Status myStatus;
    public final boolean canApply;
    public final boolean canCancel;
    public final List<Applicant> applicants;
    public boolean canTalk;

    public RecruitmentActivity(RecruitmentDto post, boolean owner, boolean open, int remaining,
            Status myStatus, boolean canApply, boolean canCancel, List<Applicant> applicants) {
        this.post = post;
        this.owner = owner;
        this.open = open;
        this.remaining = remaining;
        this.myStatus = myStatus;
        this.canApply = canApply;
        this.canCancel = canCancel;
        this.applicants = applicants;
    }

    public static final class Input {
        public String message;
    }

    public static final class Applicant {
        public final long id;
        public final String name;
        public final Status status;
        public final String message;
        public String level;

        public Applicant(long id, String name, Status status, String message) {
            this.message = message;
            this.id = id;
            this.name = name;
            this.status = status;
        }
    }
}
