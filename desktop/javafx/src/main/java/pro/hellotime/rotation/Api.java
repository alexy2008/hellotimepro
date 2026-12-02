package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.NullNode;

import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.function.Consumer;

final class Api {
    static final ObjectMapper JSON = new ObjectMapper();
    static final Duration REQUEST_LIMIT = Duration.ofSeconds(18);

    record User(String id, String email, String nickname, String avatarId) {
        static User read(JsonNode data) {
            return new User(data.path("id").asText(), data.path("email").asText(),
                    data.path("nickname").asText(), data.path("avatarId").asText());
        }
    }

    private record Session(String access, String refresh, User user) {
        static Session read(JsonNode data) {
            return new Session(data.path("accessToken").asText(), data.path("refreshToken").asText(),
                    User.read(data.path("user")));
        }
    }

    static final class Failure extends RuntimeException {
        final int status;
        final String code;

        Failure(int status, String code, String message) {
            super(message);
            this.status = status;
            this.code = code;
        }
    }

    private final URI origin;
    private final HttpClient http = HttpClient.newBuilder().version(HttpClient.Version.HTTP_1_1).connectTimeout(Duration.ofSeconds(5)).build();
    private final Consumer<String> save;
    private final Runnable onSessionLost;
    private Session session;
    private CompletableFuture<Session> refreshing;
    private long generation;

    Api(URI origin, Consumer<String> save, Runnable onSessionLost) {
        this.origin = origin;
        this.save = save;
        this.onSessionLost = onSessionLost;
    }

    CompletableFuture<User> restore(String refreshToken) {
        synchronized (this) {
            if (refreshToken == null || refreshToken.isBlank() || generation != 0 || session != null) {
                return CompletableFuture.completedFuture(null);
            }
            session = new Session(null, refreshToken, null);
            return refresh(session, generation).thenApply(Session::user);
        }
    }

    CompletableFuture<User> authenticate(boolean register, Map<String, String> body) {
        final long requestedGeneration;
        synchronized (this) {
            requestedGeneration = ++generation;
            refreshing = null;
        }
        return raw("POST", register ? "/auth/register" : "/auth/login", body, null)
                .thenApply(Session::read)
                .thenApply(result -> {
                    synchronized (this) {
                        requireGeneration(requestedGeneration);
                        session = result;
                        save.accept(result.refresh());
                        return result.user();
                    }
                });
    }

    CompletableFuture<JsonNode> logout() {
        final Session previous;
        final CompletableFuture<Session> pending;
        synchronized (this) {
            previous = session;
            pending = refreshing;
            clear();
        }
        if (previous == null) return CompletableFuture.completedFuture(NullNode.getInstance());
        var token = pending == null ? CompletableFuture.completedFuture(previous.refresh())
                : pending.handle((result, error) -> result == null ? previous.refresh() : result.refresh());
        return token.thenCompose(value -> raw("POST", "/auth/logout", Map.of("refreshToken", value), null));
    }

    private void clear() {
        generation++;
        session = null;
        refreshing = null;
        save.accept(null);
    }

    CompletableFuture<JsonNode> get(String path) {
        return request("GET", path, null, true);
    }

    CompletableFuture<JsonNode> anonymous(String method, String path, Object body) {
        return raw(method, path, body, null);
    }

    CompletableFuture<JsonNode> change(String method, String path, Object body) {
        return request(method, path, body, true);
    }

    private CompletableFuture<JsonNode> request(String method, String path, Object body, boolean retry) {
        final Session used;
        final long epoch;
        synchronized (this) {
            used = session;
            epoch = generation;
        }
        var prepared = used != null && used.access() == null
                ? refresh(used, epoch) : CompletableFuture.completedFuture(used);
        return prepared.thenCompose(ready -> send(method, path, body, retry, ready, epoch));
    }

    private CompletableFuture<JsonNode> send(String method, String path, Object body, boolean retry,
                                              Session used, long epoch) {
        return raw(method, path, body, used == null ? null : used.access())
                .handle((data, error) -> {
                    synchronized (this) {
                        requireGeneration(epoch);
                    }
                    if (error == null) return CompletableFuture.completedFuture(data);
                    Throwable cause = unwrap(error);
                    if (retry && used != null && cause instanceof Failure failure && failure.status == 401
                            && "UNAUTHORIZED".equals(failure.code)) {
                        return refresh(used, epoch).thenCompose(next -> send(method, path, body, false, next, epoch));
                    }
                    return CompletableFuture.<JsonNode>failedFuture(cause);
                }).thenCompose(future -> future);
    }

    private synchronized CompletableFuture<Session> refresh(Session used, long epoch) {
        if (epoch != generation) return CompletableFuture.failedFuture(new java.util.concurrent.CancellationException("会话已切换"));
        if (session != used) return CompletableFuture.completedFuture(session);
        if (refreshing != null) return refreshing;
        var shared = new CompletableFuture<Session>();
        refreshing = shared;
        raw("POST", "/auth/refresh", Map.of("refreshToken", used.refresh()), null)
                .thenApply(Session::read)
                .whenComplete((next, error) -> {
                    synchronized (this) {
                        if (epoch == generation) {
                            refreshing = null;
                            if (error == null) {
                                session = next;
                                save.accept(next.refresh());
                            } else if (unwrap(error) instanceof Failure failure && failure.status == 401) {
                                clear();
                                onSessionLost.run();
                            } else if (used.access() == null) session = null;
                        }
                    }
                    if (error == null) shared.complete(next);
                    else shared.completeExceptionally(unwrap(error));
                });
        return shared;
    }

    private void requireGeneration(long epoch) {
        if (epoch != generation) throw new java.util.concurrent.CancellationException("会话已切换");
    }

    private CompletableFuture<JsonNode> raw(String method, String path, Object body, String access) {
        try {
            var builder = HttpRequest.newBuilder(origin.resolve("/api/v1" + path))
                    .timeout(REQUEST_LIMIT).header("Accept", "application/json");
            if (access != null) builder.header("Authorization", "Bearer " + access);
            if (body == null) builder.method(method, HttpRequest.BodyPublishers.noBody());
            else builder.header("Content-Type", "application/json")
                    .method(method, HttpRequest.BodyPublishers.ofByteArray(JSON.writeValueAsBytes(body)));
            return http.sendAsync(builder.build(), HttpResponse.BodyHandlers.ofByteArray()).thenApply(response -> {
                if (response.statusCode() == 204) return NullNode.getInstance();
                try {
                    var envelope = JSON.readTree(response.body());
                    if (envelope != null) {
                        int status = response.statusCode();
                        if (status >= 200 && status < 300 && envelope.path("success").asBoolean()) {
                            return envelope.path("data");
                        }
                        throw new Failure(status, envelope.path("errorCode").asText(""),
                                envelope.path("message").asText("请求失败，请稍后重试"));
                    }
                } catch (IOException ignored) {
                    // 代理离线、HTML 错误页等仍以 HTTP 状态交给调用方。
                }
                throw new Failure(response.statusCode(), "", "服务暂时无法响应，请稍后重试");
            });
        } catch (IOException error) {
            return CompletableFuture.failedFuture(error);
        }
    }

    static String query(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }

    static Throwable unwrap(Throwable error) {
        while (error instanceof CompletionException && error.getCause() != null) error = error.getCause();
        return error;
    }

    static String message(Throwable error) {
        Throwable cause = unwrap(error);
        if (cause instanceof Failure failure) return switch (failure.status) {
            case 401 -> "验证失败，请检查邮箱和密码或重新登录";
            case 404 -> "查无此胶囊";
            case 429 -> "操作太频繁，请稍后重试";
            case 502, 503, 504 -> "后端暂时无法响应，请稍后重试";
            default -> failure.getMessage();
        };
        if (cause instanceof java.net.http.HttpTimeoutException) return "请求超时，请稍后重试";
        return "没能连上后端，请确认服务已启动后重试";
    }

    static boolean notFound(Throwable error) {
        return unwrap(error) instanceof Failure failure && failure.status == 404;
    }
}
