package com.rally.group.service;

import com.rally.group.dao.ActivityHistoryDao;
import com.rally.group.dto.ActivityHistory;
import com.rally.group.proximity.dao.ClubProximityDao;
import java.util.ArrayList;
import org.springframework.stereotype.Service;

@Service
public class ActivityHistoryService {
    private final ActivityHistoryDao history;
    private final ActivityLinkService links;
    private final ClubProximityDao proximity;

    public ActivityHistoryService(ActivityHistoryDao history, ActivityLinkService links, ClubProximityDao proximity) {
        this.history = history;
        this.links = links;
        this.proximity = proximity;
    }

    public ActivityHistory view(String actor) {
        ActivityHistory view = new ActivityHistory();
        view.clubs = history.clubs(actor);
        view.events = history.events(actor);
        view.recruitments = history.recruitments(actor);
        view.companions = new ArrayList<>(proximity.companions(actor).values());
        view.matches = links.myMatches(actor);
        view.analyses = links.myAnalyses(actor);
        return view;
    }
}
