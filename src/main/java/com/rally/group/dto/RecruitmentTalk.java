package com.rally.group.dto;

import java.util.List;

/** Conversation between the author and the confirmed participants of one recruitment post. */
public final class RecruitmentTalk {
    public final List<String> participants;
    public final List<Message> messages;
    public final boolean canWrite;

    public RecruitmentTalk(List<String> participants, List<Message> messages, boolean canWrite) {
        this.participants = participants;
        this.messages = messages;
        this.canWrite = canWrite;
    }

    public static final class Message {
        public final long id;
        public final String author, body, createdAt;
        public final boolean mine;

        public Message(long id, String author, String body, String createdAt, boolean mine) {
            this.id = id;
            this.author = author;
            this.body = body;
            this.createdAt = createdAt;
            this.mine = mine;
        }
    }
}
