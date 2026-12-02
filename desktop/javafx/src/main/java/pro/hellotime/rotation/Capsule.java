package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;

import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

record Capsule(String id, String code, String title, String author, String avatar, Instant openAt,
               Instant createdAt, boolean inPlaza, boolean opened, boolean favorite, int favorites,
               String preview, String content) {
    static final ZoneId LOCAL = ZoneId.systemDefault();
    private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("yyyy.MM.dd").withZone(LOCAL);
    private static final DateTimeFormatter FULL = DateTimeFormatter.ofPattern("yyyy年M月d日 EEEE HH:mm", Locale.SIMPLIFIED_CHINESE).withZone(LOCAL);

    static Capsule read(JsonNode data) {
        return new Capsule(data.path("id").asText(), data.path("code").asText(), data.path("title").asText(),
                data.path("creator").path("nickname").asText(), data.path("creator").path("avatarId").asText(),
                Instant.parse(data.path("openAt").asText()), Instant.parse(data.path("createdAt").asText()),
                data.path("inPlaza").asBoolean(), data.path("isOpened").asBoolean(), data.path("favoritedByMe").asBoolean(),
                data.path("favoriteCount").asInt(), data.path("contentPreview").asText(""), data.path("content").asText(null));
    }

    record Page(List<Capsule> items, int total, int pages) {
        static Page read(JsonNode data) {
            List<Capsule> rows = new ArrayList<>();
            data.path("items").forEach(row -> rows.add(Capsule.read(row)));
            var pagination = data.path("pagination");
            return new Page(List.copyOf(rows), pagination.path("total").asInt(), pagination.path("totalPages").asInt());
        }
    }

    Capsule withFavorite(boolean value, int count) {
        return new Capsule(id, code, title, author, avatar, openAt, createdAt, inPlaza, opened, value, count, preview, content);
    }

    long remaining() { return Math.max(0, Duration.between(Instant.now(), openAt).toSeconds()); }
    boolean near() { return !opened && remaining() < 3 * 3600; }
    double progress() {
        if (opened) return 1;
        double walked = Duration.between(createdAt, Instant.now()).toMillis();
        double total = Math.max(1, Duration.between(createdAt, openAt).toMillis());
        return Math.min(1, Math.max(0, walked / total));
    }

    static Instant upperBound(Instant now) { return now.atZone(ZoneOffset.UTC).plusYears(10).toInstant(); }

    static String date(Instant at) { return DATE.format(at); }
    static String full(Instant at) { return FULL.format(at); }
    static String span(long seconds) {
        if (seconds < 60) return "不到 1 分钟";
        if (seconds < 3600) return seconds / 60 + " 分钟";
        if (seconds < 86400) return seconds / 3600 + " 小时 " + seconds % 3600 / 60 + " 分钟";
        long days = seconds / 86400;
        if (days < 365) return days + " 天 " + seconds % 86400 / 3600 + " 小时";
        return days / 365 + " 年" + (days % 365 == 0 ? "" : " " + days % 365 + " 天");
    }

    String sleepSpan() { return span(Duration.between(createdAt, openAt).toSeconds()); }

    static String code(String text) {
        String normalized = text.replaceAll("[^A-Za-z0-9]", "").toUpperCase(Locale.ROOT);
        return normalized.substring(0, Math.min(8, normalized.length()));
    }
}
