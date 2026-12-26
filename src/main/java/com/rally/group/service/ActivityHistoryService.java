package com.rally.group.service;

import com.rally.group.dao.ActivityHistoryDao;
import com.rally.group.dto.ActivityHistory;
import com.rally.group.proximity.dao.ClubProximityDao;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Supplier;
import java.util.logging.Level;
import java.util.logging.Logger;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;

@Service
public class ActivityHistoryService {
    private static final Logger LOG = Logger.getLogger(ActivityHistoryService.class.getName());
    private final ActivityHistoryDao history;
    private final ActivityLinkService links;
    private final ClubProximityDao proximity;
    private final JointActivityService joint;

    public ActivityHistoryService(ActivityHistoryDao history, ActivityLinkService links, ClubProximityDao proximity,
            JointActivityService joint) {
        this.history = history;
        this.links = links;
        this.proximity = proximity;
        this.joint = joint;
    }

    public ActivityHistory view(String actor) {
        ActivityHistory view = new ActivityHistory();
        view.clubs = read(view, "clubs", () -> history.clubs(actor));
        view.events = read(view, "events", () -> history.events(actor));
        view.recruitments = read(view, "recruitments", () -> history.recruitments(actor));
        view.companions = read(view, "companions", () -> {
            var companions = proximity.companions(actor);
            joint.addResults(actor, companions);
            return new ArrayList<>(companions.values());
        });
        view.matches = read(view, "matches", () -> links.myMatches(actor));
        view.analyses = read(view, "analyses", () -> links.myAnalyses(actor));
        return view;
    }

    /** One unreadable list must not hide the others. The app is told which one failed, and the cause is logged. */
    private static <T> List<T> read(ActivityHistory view, String name, Supplier<List<T>> query) {
        try {
            return query.get();
        } catch (DataAccessException error) {
            LOG.log(Level.SEVERE, "Failed to read activity history: " + name, error);
            view.unavailable.add(name);
            return List.of();
        }
    }
}
