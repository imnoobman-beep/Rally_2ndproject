package com.rally.match.controller;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.net.URI;
import java.util.HashSet;
import java.util.Set;
import java.util.logging.Logger;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import javax.xml.parsers.DocumentBuilderFactory;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.util.HtmlUtils;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

@RestController
@CrossOrigin(origins = "*")
public class NewsController {
    private static final String DAILY_HOST = "www.badmintondaily.co.kr";
    private static final String DAILY_FEED = "https://" + DAILY_HOST + "/rss/allArticle.xml";
    private static final DateTimeFormatter DAILY_DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final String SPORTS_FEED = "https://www.yna.co.kr/rss/sports.xml";
    private static final Logger LOG = Logger.getLogger(NewsController.class.getName());
    private static final DateTimeFormatter DISPLAY_DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");
    private List<Map<String, String>> cache = List.of();
    private long expires;

    @GetMapping("/api/news")
    public synchronized List<Map<String, String>> recent() {
        if (System.currentTimeMillis() < expires) return cache;
        List<Map<String, String>> fresh = readFeed(DAILY_FEED, "배드민턴", DAILY_HOST);
        List<Map<String, String>> sports = readFeed(SPORTS_FEED, "스포츠", "www.yna.co.kr");
        List<Map<String, String>> badminton = new ArrayList<>(fresh);
        for (Map<String, String> item : sports) {
            if ("배드민턴".equals(item.get("category"))) {
                badminton.removeIf(other -> other.get("title").equals(item.get("title")));
                badminton.add(item);
            }
        }
        badminton.sort((a, b) -> b.get("date").compareTo(a.get("date")));
        fresh = badminton.isEmpty() ? sports : badminton;
        if (!fresh.isEmpty()) cache = List.copyOf(fresh.subList(0, Math.min(20, fresh.size())));
        expires = System.currentTimeMillis() + (fresh.isEmpty() ? 30000 : 300000);
        return cache;
    }

    private List<Map<String, String>> readFeed(String feed, String category, String host) {
        HttpURLConnection conn = null;
        try {
            conn = (HttpURLConnection) new URL(feed).openConnection();
            conn.setConnectTimeout(2500);
            conn.setReadTimeout(4000);
            try (InputStream stream = conn.getInputStream()) {
                DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
                factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
                NodeList items = factory.newDocumentBuilder().parse(stream).getElementsByTagName("item");
                List<Map<String, String>> articles = new ArrayList<>();
                Set<String> links = new HashSet<>();
                for (int i = 0; i < items.getLength(); i++) {
                    Element item = (Element) items.item(i);
                    String link = text(item, "link");
                    String title = text(item, "title");
                    boolean daily = DAILY_HOST.equals(host);
                    String source = daily ? "배드민턴데일리" : "연합뉴스";
                    String body = excerpt(text(item, "description"));
                    if (body.isBlank() || body.equals(title)) continue;
                    try {
                        URI uri = URI.create(link);
                        if (!"https".equals(uri.getScheme()) || !host.equals(uri.getHost()) || title.isBlank()) continue;
                        String published = text(item, "pubDate");
                        LocalDateTime date = daily ? LocalDateTime.parse(published, DAILY_DATE)
                                : ZonedDateTime.parse(published, DateTimeFormatter.RFC_1123_DATE_TIME)
                                        .withZoneSameInstant(ZoneId.of("Asia/Seoul")).toLocalDateTime();
                        if (!links.add(link)) continue;
                        if (!source.isBlank() && title.endsWith(" - " + source)) {
                            title = title.substring(0, title.length() - source.length() - 3);
                        }
                        boolean isBadminton = title.contains("배드민턴") || title.contains("안세영");
                        articles.add(Map.of("title", title, "source", source, "url", link,
                                "category", isBadminton ? "배드민턴" : category, "date", date.format(DISPLAY_DATE),
                                "imageUrl", thumbnail(item), "body", body, "author", text(item, daily ? "author" : "dc:creator")));
                    } catch (IllegalArgumentException | java.time.format.DateTimeParseException ignored) {
                        // Ignore malformed items without dropping the rest of the feed.
                    }
                }
                articles.sort((a, b) -> b.get("date").compareTo(a.get("date")));
                return articles;
            }
        } catch (Exception error) {
            LOG.warning("News feed unavailable (" + host + "): " + error.getMessage());
            return List.of();
        } finally {
            if (conn != null) conn.disconnect();
        }
    }

    private String excerpt(String description) {
        String plain = HtmlUtils.htmlUnescape(description)
                .replaceAll("<[^>]+>", " ").replace('\u00a0', ' ').replaceAll("\\s+", " ").trim();
        if (plain.isEmpty() || plain.endsWith(".") || plain.endsWith("…")) return plain;
        // The publisher may cut the excerpt in the middle of a Korean word.
        int lastSentence = plain.lastIndexOf("다.");
        return lastSentence >= 80 ? plain.substring(0, lastSentence + 2) : plain + "…";
    }

    private String thumbnail(Element item) {
        NodeList media = item.getElementsByTagName("media:content");
        for (int i = 0; i < media.getLength(); i++) {
            Element image = (Element) media.item(i);
            String url = image.getAttribute("url");
            if (image.getAttribute("type").startsWith("image/") && url.startsWith("https://img.yna.co.kr/")) {
                return url;
            }
        }
        return "";
    }

    private String text(Element item, String name) {
        NodeList values = item.getElementsByTagName(name);
        return values.getLength() == 0 ? "" : values.item(0).getTextContent().trim();
    }
}
