package com.rally.match.controller;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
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
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

@RestController
@CrossOrigin(origins = "*")
public class NewsController {
    private static final String FEED = "https://news.google.com/rss/search?q=%EB%B0%B0%EB%93%9C%EB%AF%BC%ED%84%B4&hl=ko&gl=KR&ceid=KR:ko";
    private static final String SPORTS_FEED = "https://www.yna.co.kr/rss/sports.xml";
    private static final Logger LOG = Logger.getLogger(NewsController.class.getName());
    private static final DateTimeFormatter DISPLAY_DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");
    private List<Map<String, String>> cache = List.of();
    private long expires;

    @GetMapping("/api/news")
    public synchronized List<Map<String, String>> recent() {
        if (System.currentTimeMillis() < expires) return cache;
        List<Map<String, String>> fresh = readFeed(FEED, "배드민턴", "news.google.com");
        if (fresh.isEmpty()) fresh = readFeed(SPORTS_FEED, "스포츠", "www.yna.co.kr");
        if (!fresh.isEmpty()) cache = fresh;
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
                    String source = text(item, "source");
                    if (source.isBlank() && host.equals("www.yna.co.kr")) source = "연합뉴스";
                    try {
                        URI uri = URI.create(link);
                        if (!"https".equals(uri.getScheme()) || !host.equals(uri.getHost()) || title.isBlank()) continue;
                        ZonedDateTime date = ZonedDateTime.parse(text(item, "pubDate"), DateTimeFormatter.RFC_1123_DATE_TIME)
                                .withZoneSameInstant(ZoneId.of("Asia/Seoul"));
                        if (!links.add(link)) continue;
                        if (!source.isBlank() && title.endsWith(" - " + source)) {
                            title = title.substring(0, title.length() - source.length() - 3);
                        }
                        articles.add(Map.of("title", title, "source", source, "url", link,
                                "category", category, "date", date.format(DISPLAY_DATE)));
                    } catch (IllegalArgumentException | java.time.format.DateTimeParseException ignored) {
                        // Ignore malformed items without dropping the rest of the feed.
                    }
                }
                articles.sort((a, b) -> b.get("date").compareTo(a.get("date")));
                return List.copyOf(articles.subList(0, Math.min(20, articles.size())));
            }
        } catch (Exception error) {
            LOG.warning("News feed unavailable (" + host + "): " + error.getMessage());
            return List.of();
        } finally {
            if (conn != null) conn.disconnect();
        }
    }

    private String text(Element item, String name) {
        NodeList values = item.getElementsByTagName(name);
        return values.getLength() == 0 ? "" : values.item(0).getTextContent().trim();
    }
}
