package pro.hellotime.rotation;

import com.github.javakeyring.Keyring;
import com.github.javakeyring.PasswordAccessException;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.attribute.PosixFilePermissions;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class CredentialStore implements AutoCloseable {
    private static final String SERVICE = "HelloTime Pro · Rotation Independent";
    private final String account;
    private final Path fallback;
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private volatile String location = "系统凭据库";

    CredentialStore(String origin) {
        account = origin;
        fallback = Path.of(System.getProperty("user.home"), ".hellotime", "rotation-independent",
                "session-" + Integer.toUnsignedString(origin.hashCode(), 16));
    }

    String location() { return location; }

    CompletableFuture<String> load() {
        return CompletableFuture.supplyAsync(() -> {
            try (var keyring = Keyring.create()) {
                String token = keyring.getPassword(SERVICE, account);
                if (token != null && !token.isBlank()) return token;
            } catch (Exception | LinkageError ignored) {
                // 未保存或凭据库不可用时尝试读取后备凭据。
            }
            try {
                if (Files.exists(fallback)) {
                    location = "本机私有文件 · " + fallback.getParent();
                    return Files.readString(fallback).strip();
                }
            } catch (Exception ignored) {
                location = "当前仅保存在内存";
            }
            return null;
        }, worker);
    }

    void save(String refresh) {
        worker.execute(() -> {
            boolean stored = false;
            try (var keyring = Keyring.create()) {
                if (refresh == null) {
                    try {
                        keyring.deletePassword(SERVICE, account);
                    } catch (PasswordAccessException ignored) {
                        // 没有此凭据时目标状态已达成。
                    }
                } else {
                    keyring.setPassword(SERVICE, account, refresh);
                }
                stored = true;
                location = "系统凭据库";
            } catch (Exception | LinkageError ignored) {
                location = "当前仅保存在内存";
            }
            try {
                if (refresh == null || stored) Files.deleteIfExists(fallback);
                else if (Files.getFileStore(fallback.getParent().getParent().getParent())
                        .supportsFileAttributeView("posix")) {
                    var permissions = PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-------"));
                    Files.createDirectories(fallback.getParent());
                    var pending = Files.createTempFile(fallback.getParent(), ".session-", ".tmp", permissions);
                    try {
                        Files.writeString(pending, refresh);
                        Files.move(pending, fallback, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
                        location = "本机私有文件 · " + fallback.getParent();
                    } finally {
                        Files.deleteIfExists(pending);
                    }
                }
            } catch (Exception ignored) {
                location = "当前仅保存在内存";
            }
        });
    }

    @Override public void close() { worker.shutdown(); }
}
