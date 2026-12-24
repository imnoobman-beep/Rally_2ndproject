package com.rally.group.dto;

import java.util.List;

public final class ClubFinance {
    public enum Direction { INCOME, EXPENSE }

    public final boolean manager;
    public final String month;
    public final Integer defaultMonthlyFee;
    public final Long balance, monthlyIncome, monthlyExpense;
    public final List<Charge> charges;
    public final List<Entry> entries;

    public ClubFinance(boolean manager, String month, Integer defaultMonthlyFee, Long balance, Long monthlyIncome,
            Long monthlyExpense, List<Charge> charges, List<Entry> entries) {
        this.manager = manager;
        this.month = month;
        this.defaultMonthlyFee = defaultMonthlyFee;
        this.balance = balance;
        this.monthlyIncome = monthlyIncome;
        this.monthlyExpense = monthlyExpense;
        this.charges = charges;
        this.entries = entries;
    }

    public static class Charge {
        public final long id, batchId;
        public final String title, member, dueOn, paidAt;
        public String period;
        public final Long eventId;
        public final int amount;
        public final boolean mine;

        public Charge(long id, long batchId, String title, String member, String dueOn, String paidAt, Long eventId, int amount, boolean mine) {
            this.id = id;
            this.batchId = batchId;
            this.title = title;
            this.member = member;
            this.dueOn = dueOn;
            this.paidAt = paidAt;
            this.eventId = eventId;
            this.amount = amount;
            this.mine = mine;
        }
    }

    public static class Entry {
        public final long id;
        public final Direction direction;
        public final String title, bookedOn;
        public final int amount;

        public Entry(long id, Direction direction, String title, String bookedOn, int amount) {
            this.id = id;
            this.direction = direction;
            this.title = title;
            this.bookedOn = bookedOn;
            this.amount = amount;
        }
    }

    public static class ChargeInput {
        public String month, dueOn;
        public Integer amount;
        public Long eventId;
    }

    public static class EntryInput {
        public Direction direction;
        public String title, bookedOn, requestKey;
        public Integer amount;
    }
}
