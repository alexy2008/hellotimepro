package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

class CoreTest {
    private final AtomicInteger refreshes = new AtomicInteger();
    private final List<String> stored = new java.util.concurrent.CopyOnWriteArrayList<>();
    private final CountDownLatch allow401 = new CountDownLatch(4);
    private final AtomicInteger lost = new AtomicInteger();
    private final java.util.concurrent.ExecutorService workers = Executors.newVirtualThreadPerTaskExecutor();
    private HttpServer server;
    private Api api;

    @BeforeEach
    void server() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.setExecutor(workers);
        server.createContext("/api/v1", this::respond);
        server.start();
        api = new Api(URI.create("http://127.0.0.1:" + server.getAddress().getPort()),
                token -> stored.add(token == null ? "cleared" : token), lost::incrementAndGet);
    }

    @AfterEach
    void clean() {
        server.stop(0);
        workers.close();
    }

    @Test
    void concurrentExpiredRequestsRefreshAndReplayOnce() throws Exception {
        api.authenticate(false, Map.of("email", "test@example.com", "password", "fixture1")).get(4, TimeUnit.SECONDS);
        var queries = new ArrayList<CompletableFuture<JsonNode>>();
        for (int i = 0; i < 4; i++) queries.add(api.get("/me"));
        CompletableFuture.allOf(queries.toArray(CompletableFuture[]::new)).get(6, TimeUnit.SECONDS);
        assertTrue(queries.stream().allMatch(result -> result.join().path("nickname").asText().equals("测试者")));
        assertEquals(1, refreshes.get());
        assertEquals(List.of("refresh-1", "refresh-2"), stored);
    }

    @Test
    void restoreClearsRevokedCredentials() {
        assertThrows(java.util.concurrent.CompletionException.class, () -> api.restore("revoked").join());
        assertEquals(1, lost.get());
        assertEquals(List.of("cleared"), stored);
    }

    @Test
    void logoutRevokesRotatedTokenAndClearsCredentials() throws Exception {
        var restored = api.restore("refresh-1").get(4, TimeUnit.SECONDS);
        assertEquals("测试者", restored.nickname());
        assertTrue(api.logout().get(4, TimeUnit.SECONDS).isNull());
        assertEquals(List.of("refresh-2", "cleared"), stored);
    }

    @Test
    void lookupPreservesPrivateAndLockedFields() throws Exception {
        var data = api.get("/capsules/ABCD1234").get(4, TimeUnit.SECONDS);
        var c = Capsule.read(data);
        assertFalse(c.inPlaza());
        assertFalse(c.opened());
        assertNull(c.content());
        assertEquals("ABCD1234", c.code());
    }

    @Test
    void notFoundHasItsOwnState() {
        var error = assertThrows(java.util.concurrent.CompletionException.class, () -> api.get("/capsules/00000000").join());
        assertTrue(Api.notFound(error));
    }

    @Test
    void deletesFromLoadedPageThenFillsBoundary() {
        var list = new PageWindow(3);
        var a = sample("A");
        var b = sample("B");
        var c = sample("C");
        var d = sample("D");
        list.merge(1, new Capsule.Page(List.of(a, b, c), 4, 2));
        assertEquals(2, list.page());
        list.remove(b.id());
        assertEquals(1, list.page());
        list.merge(1, new Capsule.Page(List.of(a, c, d), 3, 1));
        assertEquals(List.of(a, c, d), list.rows());
        assertFalse(list.hasMore());
    }

    @Test
    void nextPageDeduplicatesAcrossChangingBoundaries() {
        var list = new PageWindow(2);
        var a = sample("A");
        var b = sample("B");
        var c = sample("C");
        list.merge(1, new Capsule.Page(List.of(a, b), 4, 2));
        list.merge(2, new Capsule.Page(List.of(b, c), 4, 2));
        assertEquals(List.of(a, b, c), list.rows());
        assertTrue(list.hasMore());
    }

    @Test
    void leapDayUsesCalendarYearsAndDialAllowsTransit() {
        var base = Instant.parse("2028-02-29T08:00:00Z");
        assertEquals(Instant.parse("2038-02-28T08:00:00Z"), Capsule.upperBound(base));
        assertEquals(base.plusSeconds(68), TimeDial.clamp(base, base));
        assertEquals(Capsule.upperBound(base).minusSeconds(90), TimeDial.clamp(base, base.plusSeconds(500_000_000)));
    }

    @Test
    void clipboardAcceptsValidCodesAndLinks() {
        assertEquals("A123BCDE", ExportData.clipboardCode(" a123bcde "));
        assertEquals("A123BCDE", ExportData.clipboardCode("https://example.com/capsules/a123bcde?share=1"));
        assertEquals("", ExportData.clipboardCode("https://example.com/capsules/A123BCDEF"));
        assertEquals("", ExportData.clipboardCode("A1-23BCDE"));
        assertEquals("A123BCDE", Capsule.code("a1-23bcde！"));
    }

    @Test
    void jsonExportPreservesEnvelopeDataAndNulls() throws Exception {
        var data = Api.JSON.readTree(FIXTURE);
        var result = ExportData.json(data, Instant.EPOCH);
        assertTrue(result.endsWith("\n"));
        assertTrue(result.contains("\n  \"exportedBy\": \"JavaFX\""));
        assertEquals(data, Api.JSON.readTree(result).path("capsule"));
    }

    @Test
    void markdownExportExplainsMissingContent() throws Exception {
        var data = Api.JSON.readTree(FIXTURE);
        var report = ExportData.markdown(Capsule.read(data), Instant.EPOCH);
        assertTrue(report.contains("`ABCD1234`"));
        assertTrue(report.contains("（未到开启时间，正文尚未解封。）"));
        assertTrue(report.contains("公开到广场：否"));
    }

    private Capsule sample(String key) {
        return new Capsule(key, key, key, "测试", "neo", Instant.EPOCH, Instant.EPOCH,
                false, true, false, 0, "", "");
    }

    private static final String USER = """
            {"id":"stub","email":"test@example.com","nickname":"测试者","avatarId":"neo"}
            """;

    private static final String FIXTURE = """
            {"id":"fixture-id","code":"ABCD1234","title":"测试胶囊","creator":{"nickname":"测试者","avatarId":"neo"},
             "createdAt":"2026-12-01T00:00:00Z","openAt":"2028-12-01T00:00:00Z","inPlaza":false,
             "favoriteCount":0,"isOpened":false,"favoritedByMe":false,"content":null}
            """;

    private void respond(HttpExchange exchange) throws IOException {
        try (exchange) {
            String target = exchange.getRequestURI().getPath().substring("/api/v1".length());
            String token = exchange.getRequestHeaders().getFirst("Authorization");
            String body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            switch (target) {
                case "/auth/login" -> tokens(exchange, 1);
                case "/auth/refresh" -> {
                    refreshes.incrementAndGet();
                    if (body.contains("revoked")) send(exchange, 401, "{\"success\":false,\"errorCode\":\"UNAUTHORIZED\"}");
                    else tokens(exchange, 2);
                }
                case "/auth/logout" -> {
                    assertTrue(body.contains("refresh-2"));
                    exchange.sendResponseHeaders(204, -1);
                }
                case "/me" -> {
                    if ("Bearer access-1".equals(token)) {
                        allow401.countDown();
                        try { assertTrue(allow401.await(4, TimeUnit.SECONDS)); }
                        catch (InterruptedException error) { throw new IOException(error); }
                        send(exchange, 401, "{\"success\":false,\"errorCode\":\"UNAUTHORIZED\"}");
                    } else if ("Bearer access-2".equals(token)) {
                        send(exchange, 200, "{\"success\":true,\"data\":" + USER + "}");
                    } else send(exchange, 401, "{\"success\":false,\"errorCode\":\"UNAUTHORIZED\"}");
                }
                case "/capsules/ABCD1234" -> send(exchange, 200, "{\"success\":true,\"data\":" + FIXTURE + "}");
                default -> send(exchange, 404, "{\"success\":false,\"errorCode\":\"NOT_FOUND\"}");
            }
        }
    }

    private void tokens(HttpExchange exchange, int version) throws IOException {
        send(exchange, 200, """
                {"success":true,"data":{"accessToken":"access-%d","refreshToken":"refresh-%d","user":%s}}
                """.formatted(version, version, USER));
    }

    private void send(HttpExchange exchange, int status, String response) throws IOException {
        byte[] bytes = response.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "application/json");
        exchange.sendResponseHeaders(status, bytes.length);
        exchange.getResponseBody().write(bytes);
    }
}
