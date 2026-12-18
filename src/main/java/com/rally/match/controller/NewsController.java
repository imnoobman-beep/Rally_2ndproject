package com.rally.match.controller;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.time.ZoneId;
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
    private List<Map<String, String>> cache = List.of();
    private long expires;

    @GetMapping("/api/news")
    public synchronized List<Map<String, String>> recent() throws Exception {
        if (System.currentTimeMillis() < expires) return cache;
        HttpURLConnection conn = (HttpURLConnection) new URL(FEED).openConnection();
        conn.setConnectTimeout(4000);
        conn.setReadTimeout(6000);
        try (InputStream stream = conn.getInputStream()) {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            NodeList items = factory.newDocumentBuilder().parse(stream).getElementsByTagName("item");
            List<Map<String, String>> articles = new ArrayList<>();
            for (int i = 0; i < items.getLength(); i++) {
                Element item = (Element) items.item(i);
                String link = text(item, "link");
                String source = text(item, "source");
                String title = text(item, "title");
                if (!link.startsWith("https://news.google.com/") || title.isBlank()) continue;
                if (title.endsWith(" - " + source)) title = title.substring(0, title.length() - source.length() - 3);
                try {
                    ZonedDateTime date = ZonedDateTime.parse(text(item, "pubDate"), DateTimeFormatter.RFC_1123_DATE_TIME)
                            .withZoneSameInstant(ZoneId.of("Asia/Seoul"));
                    articles.add(Map.of("title", title, "source", source, "url", link,
                            "date", date.format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))));
                } catch (java.time.format.DateTimeParseException ignored) {
                    continue;
                }
            }
            articles.sort((a, b) -> b.get("date").compareTo(a.get("date")));
            cache = List.copyOf(articles.subList(0, Math.min(12, articles.size())));
            expires = System.currentTimeMillis() + 300000;
            return cache;
        } finally {
            conn.disconnect();
        }
    }

    private String text(Element item, String name) {
        NodeList values = item.getElementsByTagName(name);
        return values.getLength() == 0 ? "" : values.item(0).getTextContent().trim();
    }
}
