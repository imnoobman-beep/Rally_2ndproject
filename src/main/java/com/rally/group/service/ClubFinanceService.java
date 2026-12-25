package com.rally.group.service;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.ClubDao;
import com.rally.group.dao.ClubFinanceDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dto.ClubCommunity.Event;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.ClubFinance;
import com.rally.group.dto.ClubFinance.*;
import java.time.Instant;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;

@Service
public class ClubFinanceService {
    private static final ZoneId CLUB_ZONE = ZoneId.of("Asia/Seoul");
    private final ClubCommunityService clubs;
    private final ClubCommunityDao community;
    private final ClubDao directory;
    private final ClubFinanceDao finance;
    private final GroupAlertDao alerts;
    private final TransactionTemplate transactions;

    public ClubFinanceService(ClubCommunityService clubs, ClubCommunityDao community, ClubDao directory,
            ClubFinanceDao finance, GroupAlertDao alerts, @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.clubs = clubs;
        this.community = community;
        this.directory = directory;
        this.finance = finance;
        this.alerts = alerts;
        this.transactions = transactions;
    }

    public ClubFinance view(long clubId, String actor, String month) {
        YearMonth period = month(month);
        return transactions.execute(transaction -> view(clubId, actor, period));
    }

    private ClubFinance view(long clubId, String actor, YearMonth period) {
        var club = directory.find(clubId, actor).orElseThrow(() -> missing("동호회를 찾을 수 없습니다."));
        boolean manager = club.membership == Membership.OWNER;
        // Former members and guests can still see their own issued charges.
        List<Charge> charges = finance.charges(clubId, actor, manager);
        if (!ClubCommunityService.isMember(club.membership) && charges.isEmpty()) {
            throw forbidden("회비 또는 정산 내역을 조회할 권한이 없습니다.");
        }
        if (!manager) {
            return new ClubFinance(false, period.toString(), null, null, null, null, charges, List.of());
        }
        LocalDate from = period.atDay(1);
        LocalDate until = period.plusMonths(1).atDay(1);
        long[] totals = finance.totals(clubId, from, until);
        return new ClubFinance(true, period.toString(), club.monthlyFee, totals[0], totals[1], totals[2],
                charges, finance.entries(clubId, from, until));
    }

    public void issue(long clubId, String actor, ChargeInput input) {
        int amount = number(input.amount, 1, 100_000_000, "청구 금액");
        LocalDate due = date(input.dueOn, "납부기한");
        transactions.executeWithoutResult(transaction -> {
            clubs.lockClub(clubId);
            clubs.requireOwner(clubId, actor);
            // Outstanding charges and the ledger can still be settled after closing.
            clubs.requireOpen(clubId);
            String key;
            String title;
            List<String> recipients;
            if (input.eventId == null) {
                if (input.month == null || input.month.isBlank()) throw invalid("회비 청구 월을 지정해 주세요.");
                YearMonth period = month(input.month);
                key = "MONTH:" + period;
                title = period + " 월 회비";
                recipients = community.memberActors(clubId);
            } else {
                Event event = clubs.event(clubId, input.eventId, actor);
                if (event.cancelled || Instant.parse(event.startsAt).isAfter(Instant.now())) {
                    throw conflict("시작한 일정의 확정 참가자에게 정산을 등록할 수 있습니다.");
                }
                key = "EVENT:" + event.id;
                title = "모임 비용 분담 · " + event.title;
                recipients = community.eventActors(event.id);
            }
            if (finance.batchExists(clubId, key)) {
                if (finance.batchMatches(clubId, key, due, amount, input.eventId != null)) return;
                throw conflict("이미 같은 월 또는 일정에 다른 청구가 등록되어 있습니다.");
            }
            if (due.isBefore(LocalDate.now(CLUB_ZONE))) throw invalid("납부기한은 오늘 이후로 지정해 주세요.");
            if (recipients.isEmpty()) throw conflict("청구할 참가자가 없습니다.");

            Map<String, Integer> amounts = new LinkedHashMap<>();
            if (input.eventId == null) {
                recipients.forEach(recipient -> amounts.put(recipient, amount));
            } else {
                if (amount < recipients.size()) throw invalid("총비용은 참가 인원보다 작을 수 없습니다.");
                int share = amount / recipients.size();
                int remainder = amount % recipients.size();
                for (int index = 0; index < recipients.size(); index++) {
                    amounts.put(recipients.get(index), share + (index < remainder ? 1 : 0));
                }
            }
            finance.addCharges(clubId, key, input.eventId, title, due, amounts);
            alerts.notifyOthers(recipients, actor, "FINANCE", "새 납부 내역 · " + title, clubId, null);
        });
    }

    public void markPaid(long clubId, long line, String actor, Boolean paid) {
        if (paid == null) throw invalid("납부 상태를 선택해 주세요.");
        transactions.executeWithoutResult(transaction -> {
            clubs.lockClub(clubId);
            clubs.requireOwner(clubId, actor);
            if (!finance.markPaid(clubId, line, paid)) throw missing("청구 내역을 찾을 수 없습니다.");
        });
    }

    public void addEntry(long clubId, String actor, EntryInput input) {
        if (input.direction == null) throw invalid("수입 또는 지출을 선택해 주세요.");
        if (input.requestKey == null || !input.requestKey.matches("[0-9a-f]{32}")) throw invalid("기록 요청 번호가 유효하지 않습니다.");
        input.title = text(input.title, "적요", 120, true);
        input.amount = number(input.amount, 1, 100_000_000, "금액");
        LocalDate bookedOn = date(input.bookedOn, "기록일");
        if (bookedOn.isAfter(LocalDate.now(CLUB_ZONE))) throw invalid("지나간 날짜 또는 오늘의 거래를 기록해 주세요.");
        transactions.executeWithoutResult(transaction -> {
            clubs.lockClub(clubId);
            clubs.requireOwner(clubId, actor);
            if (!finance.addEntry(clubId, input, bookedOn)) {
                throw conflict("이미 다른 내용으로 처리된 거래 요청입니다. 거래 내역을 확인해 주세요.");
            }
        });
    }

    private static YearMonth month(String value) {
        try {
            if (value == null || value.isBlank()) return YearMonth.now(CLUB_ZONE);
            if (value.matches("[1-9][0-9]{3}-[0-9]{2}") && !value.startsWith("9999")) return YearMonth.parse(value);
        } catch (DateTimeParseException ignored) {
            // Report invalid input and unsupported month ranges together.
        }
        throw invalid("조회 월을 YYYY-MM 형식으로 입력해 주세요.");
    }

    private static LocalDate date(String value, String label) {
        try {
            if (value != null && value.matches("[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}")) return LocalDate.parse(value);
        } catch (DateTimeParseException ignored) {
            // Invalid dates use the same field error.
        }
        throw invalid(label + " 날짜를 확인해 주세요.");
    }
}
