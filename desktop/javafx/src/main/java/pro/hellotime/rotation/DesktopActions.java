package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import javafx.application.Platform;
import javafx.embed.swing.SwingFXUtils;
import javafx.event.ActionEvent;
import javafx.geometry.Insets;
import javafx.scene.Node;
import javafx.scene.Scene;
import javafx.scene.SnapshotParameters;
import javafx.scene.control.Button;
import javafx.scene.control.ButtonBar;
import javafx.scene.control.ButtonType;
import javafx.scene.control.Dialog;
import javafx.scene.control.TextField;
import javafx.scene.control.TextFormatter;
import javafx.scene.control.ToggleButton;
import javafx.scene.control.ToggleGroup;
import javafx.scene.image.WritableImage;
import javafx.scene.input.Clipboard;
import javafx.scene.layout.StackPane;
import javafx.scene.transform.Transform;
import javafx.stage.FileChooser;

import javax.imageio.ImageIO;
import java.awt.EventQueue;
import java.awt.MenuItem;
import java.awt.PopupMenu;
import java.awt.SystemTray;
import java.awt.TrayIcon;
import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.concurrent.CompletableFuture;

final class DesktopActions implements AutoCloseable {
    private final App app;
    private final boolean supported;
    private volatile TrayIcon tray;
    private volatile boolean trayWanted;
    private Dialog<ButtonType> export;
    private List<Capsule> upcoming = List.of();
    private boolean loadingUpcoming;
    private boolean reloadUpcoming;
    private int upcomingRequest;

    DesktopActions(App app) {
        this.app = app;
        boolean platform;
        try {
            platform = SystemTray.isSupported();
        } catch (RuntimeException | LinkageError error) {
            platform = false;
        }
        supported = platform;
    }

    boolean traySupported() { return supported; }
    boolean trayActive() { return tray != null && trayWanted; }

    void syncTray() {
        trayWanted = supported && app.prefs.getBoolean("tray", true);
        if (!supported) return;
        EventQueue.invokeLater(() -> {
            if (!trayWanted) {
                removeTray();
                return;
            }
            if (tray != null) return;
            try {
                var icon = new TrayIcon(SwingFXUtils.fromFXImage(Ui.ICON, null), "HelloTime Pro · 旋光");
                icon.setImageAutoSize(true);
                icon.addActionListener(event -> Platform.runLater(app::reveal));
                SystemTray.getSystemTray().add(icon);
                tray = icon;
                Platform.runLater(() -> {
                    if (!trayActive() || app.quitting) return;
                    rebuildTray();
                    refreshUpcoming();
                });
            } catch (java.awt.AWTException | RuntimeException error) {
                Platform.runLater(() -> app.toast("当前桌面无法显示托盘图标"));
            }
        });
    }

    void rebuildTray() {
        if (!trayActive()) return;
        String connection = app.health == null ? "后端离线" : "JavaFX × " + app.backend;
        List<Capsule> soon = upcoming;
        EventQueue.invokeLater(() -> {
            var icon = tray;
            if (icon == null || !trayWanted) return;
            var menu = new PopupMenu();
            menu.add(trayEntry(connection, null));
            menu.addSeparator();
            menu.add(trayEntry("显示 HelloTime Pro", app::reveal));
            menu.add(trayEntry("写一枚", () -> { app.reveal(); app.go(App.Page.CREATE); }));
            menu.add(trayEntry("开启胶囊", () -> { app.reveal(); app.go(App.Page.OPEN); }));
            if (!soon.isEmpty()) {
                menu.addSeparator();
                menu.add(trayEntry("即将开启", null));
                for (var capsule : soon) {
                    if (capsule.openAt().isAfter(Instant.now())) menu.add(trayEntry(Ui.shortText(capsule.title(), 23) +
                            " · " + Capsule.span(capsule.remaining()), () -> { app.reveal(); app.open(capsule.code(), false); }));
                }
            }
            menu.addSeparator();
            menu.add(trayEntry("退出", app::quit));
            icon.setPopupMenu(menu);
        });
    }

    private MenuItem trayEntry(String label, Runnable run) {
        var item = new MenuItem(label);
        item.setEnabled(run != null);
        if (run != null) item.addActionListener(event -> Platform.runLater(run));
        return item;
    }

    void refreshUpcoming() {
        if (!trayActive() || app.user == null || app.health == null) return;
        if (loadingUpcoming) { reloadUpcoming = true; return; }
        loadingUpcoming = true;
        int request = ++upcomingRequest;
        var mine = allUpcoming("/me/capsules", 1, new ArrayList<>());
        var favorites = allUpcoming("/me/favorites", 1, new ArrayList<>());
        mine.thenCombine(favorites, (a, b) -> {
            var dedup = new LinkedHashMap<String, Capsule>();
            a.forEach(c -> dedup.put(c.id(), c));
            b.forEach(c -> dedup.put(c.id(), c));
            return dedup.values().stream().sorted(Comparator.comparing(Capsule::openAt)).limit(3).toList();
        }).whenComplete((next, error) -> Platform.runLater(() -> {
            if (app.quitting || request != upcomingRequest) return;
            loadingUpcoming = false;
            if (error == null) {
                upcoming = next;
                rebuildTray();
            }
            if (reloadUpcoming) {
                reloadUpcoming = false;
                refreshUpcoming();
            }
        }));
    }

    private CompletableFuture<List<Capsule>> allUpcoming(String path, int page, List<Capsule> rows) {
        return app.api.get(path + "?pageSize=50&page=" + page).thenCompose(data -> {
            var result = Capsule.Page.read(data);
            for (var capsule : result.items()) if (!capsule.opened() && capsule.openAt().isAfter(Instant.now())) rows.add(capsule);
            return page < result.pages() ? allUpcoming(path, page + 1, rows) : CompletableFuture.completedFuture(rows);
        });
    }

    void clearUpcoming() {
        upcomingRequest++;
        loadingUpcoming = reloadUpcoming = false;
        upcoming = List.of();
        rebuildTray();
    }

    void export(String explicit) {
        if (export != null && export.isShowing()) {
            export.getDialogPane().getScene().getWindow().requestFocus();
            return;
        }
        var code = new TextField();
        code.getStyleClass().add("mono");
        code.setId("export-code");
        code.setPromptText("8 位字母或数字");
        code.setTextFormatter(new TextFormatter<String>(change -> {
            if (!change.isContentChange()) return change;
            String normalized = Capsule.code(change.getControlNewText());
            if (!normalized.equals(change.getControlNewText())) {
                change.setRange(0, change.getControlText().length());
                change.setText(normalized);
            }
            return change;
        }));
        var source = Ui.label("", "small", "cold");
        code.textProperty().addListener(ignored -> source.setText(""));
        if (explicit != null) {
            code.setText(explicit);
            source.setText("已从所选胶囊带入");
        } else if (app.detail != null && app.detail.current() != null) {
            code.setText(app.detail.current().code());
            source.setText("已从当前胶囊页带入");
        } else if (app.receipt != null) {
            code.setText(app.receipt.code());
            source.setText("已从刚封存的回执带入");
        } else {
            code.setText(ExportData.clipboardCode(Clipboard.getSystemClipboard().getString()));
            if (!code.getText().isEmpty()) source.setText("已从剪贴板带入");
        }
        var options = new ToggleGroup();
        var format = Ui.flow(5);
        var hint = Ui.wrap("", "dim");
        String[] labels = {"JSON", "Markdown", "卡片图 PNG"};
        String[] types = {"json", "md", "png"};
        String[] hints = {"保留接口返回的字段，附导出时间。", "导出为可阅读的文本。", "将这枚胶囊绘制成一张卡片图。"};
        for (int i = 0; i < types.length; i++) {
            var button = new ToggleButton(labels[i]);
            String note = hints[i];
            button.getStyleClass().add("segment");
            button.setUserData(types[i]);
            button.setToggleGroup(options);
            button.setOnAction(event -> { options.selectToggle(button); hint.setText(note); });
            if (i == 0) { button.setSelected(true); hint.setText(note); }
            format.getChildren().add(button);
        }
        boolean draft = app.compose != null && app.compose.hasDraft();
        var result = Ui.wrap("", "small");
        var body = Ui.column(9, Ui.wrap("把一枚胶囊存成文件。未开启的胶囊只导出公开信息。", "lede"),
                Ui.label("胶囊码", "subhead"), code, source, Ui.label("格式", "subhead"), format, hint);
        if (draft) body.getChildren().add(Ui.wrap("导出会离开写信页，未封存的内容将丢失。", "warm"));
        body.getChildren().add(result);
        body.setPrefWidth(400);
        var dialog = app.dialog("导出胶囊", body);
        export = dialog;
        var save = new ButtonType(draft ? "离开并导出…" : "导出…", ButtonBar.ButtonData.OK_DONE);
        dialog.getDialogPane().getButtonTypes().setAll(ButtonType.CANCEL, save);
        dialog.setOnHidden(event -> { if (export == dialog) export = null; });
        var button = (Button)dialog.getDialogPane().lookupButton(save);
        button.getStyleClass().add("primary");
        button.setDisable(code.getText().length() != 8);
        code.textProperty().addListener((obs, old, value) -> {
            if (!code.isDisabled()) button.setDisable(value.length() != 8);
        });
        button.addEventFilter(ActionEvent.ACTION, event -> {
            event.consume();
            String key = code.getText();
            if (!key.matches("[A-Z0-9]{8}")) return;
            String chosen = (String)options.getSelectedToggle().getUserData();
            result.getStyleClass().remove("error");
            result.setText("正在读取胶囊…");
            button.setDisable(true);
            format.setDisable(true);
            code.setDisable(true);
            app.api.get("/capsules/" + key).whenComplete((data, error) -> Platform.runLater(() -> {
                if (app.quitting || !dialog.isShowing()) return;
                Runnable unlock = () -> { button.setDisable(false); format.setDisable(false); code.setDisable(false); };
                if (error != null) {
                    if (Api.notFound(error)) app.open(key, false);
                    result.getStyleClass().add("error");
                    result.setText(Api.message(error));
                    unlock.run();
                    return;
                }
                var capsule = Capsule.read(data);
                if (app.detail == null || app.detail.current() == null || !key.equals(app.detail.current().code())) {
                    app.open(key, false, capsule);
                }
                var chooser = new FileChooser();
                chooser.setTitle("保存胶囊");
                File downloads = new File(System.getProperty("user.home"), "Downloads");
                if (downloads.isDirectory()) chooser.setInitialDirectory(downloads);
                chooser.setInitialFileName("capsule-" + key + "." + chosen);
                chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter(chosen.toUpperCase(java.util.Locale.ROOT), "*." + chosen));
                File destination = chooser.showSaveDialog(dialog.getDialogPane().getScene().getWindow());
                if (destination == null) { result.setText(""); unlock.run(); return; }
                WritableImage png = chosen.equals("png") ? renderCard(capsule) : null;
                result.setText("正在保存…");
                CompletableFuture.runAsync(() -> write(chosen, destination, data, capsule, png)).whenComplete((done, failure) ->
                        Platform.runLater(() -> {
                            if (!dialog.isShowing()) return;
                            unlock.run();
                            if (failure == null) result.setText("已保存到 " + destination.getAbsolutePath());
                            else { result.getStyleClass().add("error"); result.setText("保存失败，请检查目录权限或重试。"); }
                        }));
            }));
        });
        dialog.show();
    }

    private void write(String format, File destination, JsonNode data, Capsule capsule, WritableImage png) {
        try {
            Instant at = Instant.now();
            switch (format) {
                case "json" -> Files.writeString(destination.toPath(), ExportData.json(data, at));
                case "md" -> Files.writeString(destination.toPath(), ExportData.markdown(capsule, at));
                case "png" -> {
                    if (!ImageIO.write(SwingFXUtils.fromFXImage(png, null), "png", destination)) throw new IOException("PNG writer unavailable");
                }
                default -> throw new IllegalArgumentException(format);
            }
        } catch (IOException error) {
            throw new java.util.concurrent.CompletionException(error);
        }
    }

    private WritableImage renderCard(Capsule capsule) {
        var image = CapsuleArt.shot(capsule, 390, 174);
        var header = Ui.row(7, Ui.logo(25), Ui.label("HelloTime Pro · 旋光", "eyebrow"), Ui.flex(), Browse.badge(capsule.opened()));
        var shot = new StackPane(image);
        shot.getStyleClass().add("shot");
        shot.setMinHeight(157);
        var information = Ui.column(11, header, shot, Ui.wrap(capsule.title(), "heading"),
                Ui.row(8, Ui.avatar(capsule.avatar(), 27), Ui.label(capsule.author(), "subhead"), Ui.flex(),
                        Ui.label(capsule.code(), "plate")),
                Ui.wrap("开启时间  " + Capsule.full(capsule.openAt()), "muted"),
                Ui.wrap(capsule.opened() ? Ui.shortText(capsule.content() == null ? "" : capsule.content(), 210)
                        : "未到开启时间，正文尚未解封。", "small"));
        var card = Ui.card(0, 22, information);
        var surface = new StackPane(card);
        surface.getStyleClass().add("studio");
        surface.setPadding(new Insets(18));
        surface.setPrefWidth(585);
        var scene = new Scene(surface);
        app.applyTheme(scene.getStylesheets());
        surface.applyCss();
        surface.autosize();
        surface.layout();
        var parameters = new SnapshotParameters();
        parameters.setTransform(Transform.scale(2, 2));
        return surface.snapshot(parameters, null);
    }

    private void removeTray() {
        var icon = tray;
        if (icon != null) {
            SystemTray.getSystemTray().remove(icon);
            tray = null;
        }
    }

    void removeTrayBeforeQuit(Runnable finish) {
        trayWanted = false;
        if (!supported) {
            finish.run();
            return;
        }
        // 在 JavaFX 关闭原生事件循环前，让 AWT 释放菜单栏图标。
        EventQueue.invokeLater(() -> {
            try {
                removeTray();
            } finally {
                Platform.runLater(finish);
            }
        });
    }

    @Override public void close() {
        trayWanted = false;
        if (tray != null) EventQueue.invokeLater(this::removeTray);
    }
}
