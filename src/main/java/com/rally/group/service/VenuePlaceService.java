package com.rally.group.service;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dao.VenueReviewDao;
import com.rally.group.dto.ActivityLinks.Venue;
import com.rally.group.dto.RecruitmentDto.State;
import com.rally.group.dto.VenueInfo;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

/** Finds what is recorded for one place. The same name alone never makes two places equal. */
@Service
public class VenuePlaceService {
    private static final double SAME_PLACE_METERS = 200;
    private final VenueReviewDao reviews;
    private final ClubDao clubs;
    private final RecruitmentDao posts;

    public VenuePlaceService(VenueReviewDao reviews, ClubDao clubs, RecruitmentDao posts) {
        this.reviews = reviews;
        this.clubs = clubs;
        this.posts = posts;
    }

    public Venue find(VenueInfo place, String actor) {
        place.name = text(place.name, "장소명", 120, true);
        place.address = text(place.address, "주소", 300, false);
        place.placeId = text(place.placeId, "장소 ID", 100, false);
        if (place.address.isEmpty() && place.placeId.isEmpty() && !located(place)) {
            throw invalid("주소나 위치가 있는 장소를 선택해 주세요.");
        }
        Venue venue = new Venue();
        venue.reviews = reviews.find(actor).stream().filter(row -> same(place, row.place))
                .map(row -> row.review).collect(Collectors.toList());
        venue.clubs = clubs.search(actor, "", "", 0, "", null, false, "").stream()
                .filter(club -> same(place, club.venueInfo)).collect(Collectors.toList());
        venue.recruitments = posts.upcoming().stream()
                .filter(post -> (post.state == State.OPEN || post.state == State.FULL) && same(place, post.venueInfo))
                .collect(Collectors.toList());
        return venue;
    }

    /** Kakao place IDs decide when both are known. Otherwise the name must agree, and so must the address or position. */
    static boolean same(VenueInfo first, VenueInfo second) {
        if (first == null || second == null) return false;
        if (filled(first.placeId) && filled(second.placeId)) return first.placeId.equals(second.placeId);
        if (!filled(first.name) || !plain(first.name).equals(plain(second.name))) return false;
        if (filled(first.address) && filled(second.address) && plain(first.address).equals(plain(second.address))) return true;
        return located(first) && located(second) && meters(first, second) <= SAME_PLACE_METERS;
    }

    private static boolean filled(String value) {
        return value != null && !value.isBlank();
    }

    private static String plain(String value) {
        return value == null ? "" : value.replaceAll("\\s+", "").toLowerCase(java.util.Locale.ROOT);
    }

    private static boolean located(VenueInfo place) {
        return place.latitude != null && place.longitude != null && (place.latitude != 0 || place.longitude != 0);
    }

    private static double meters(VenueInfo first, VenueInfo second) {
        double lat = Math.toRadians(second.latitude - first.latitude), lng = Math.toRadians(second.longitude - first.longitude);
        double a = Math.pow(Math.sin(lat / 2), 2) + Math.cos(Math.toRadians(first.latitude))
                * Math.cos(Math.toRadians(second.latitude)) * Math.pow(Math.sin(lng / 2), 2);
        return 2 * 6_371_000 * Math.asin(Math.min(1, Math.sqrt(a)));
    }
}
