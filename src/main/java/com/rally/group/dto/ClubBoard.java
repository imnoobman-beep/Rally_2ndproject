package com.rally.group.dto;

import java.util.List;

public final class ClubBoard {
    public enum Category { GENERAL, REVIEW }

    public static class Input {
        public Category category;
        public String title, body;
        private boolean imageProvided;
        private String imageBase64;
        @com.fasterxml.jackson.annotation.JsonSetter("imageBase64")
        public void setImageBase64(String value) {
            imageProvided = true;
            imageBase64 = value;
        }
        public boolean imageProvided() { return imageProvided; }
        public String imageBase64() { return imageBase64; }
    }

    public static class Entry {
        public final long id;
        public final Category category;
        public final String title, body, author, createdAt, editedAt;
        public final boolean canEdit, canDelete;
        public boolean hasImage;
        public String imageBase64;

        public Entry(long id, Category category, String title, String body, String author,
                String createdAt, String editedAt, boolean canEdit, boolean canDelete) {
            this.id = id;
            this.category = category;
            this.title = title;
            this.body = body;
            this.author = author;
            this.createdAt = createdAt;
            this.editedAt = editedAt;
            this.canEdit = canEdit;
            this.canDelete = canDelete;
        }
    }

    public static class Comment {
        public final long id;
        public final String body, author, createdAt;
        public final boolean canDelete;

        public Comment(long id, String body, String author, String createdAt, boolean canDelete) {
            this.id = id;
            this.body = body;
            this.author = author;
            this.createdAt = createdAt;
            this.canDelete = canDelete;
        }
    }

    public static class Detail {
        public final Entry post;
        public final List<Comment> comments;

        public Detail(Entry post, List<Comment> comments) {
            this.post = post;
            this.comments = comments;
        }
    }
}
