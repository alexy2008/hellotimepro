package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import javafx.animation.FadeTransition;
import javafx.animation.KeyFrame;
import javafx.animation.KeyValue;
import javafx.animation.PauseTransition;
import javafx.animation.Timeline;
import javafx.application.Application;
import javafx.application.ColorScheme;
import javafx.application.Platform;
import javafx.beans.property.BooleanProperty;
import javafx.beans.property.SimpleBooleanProperty;
import javafx.collections.ObservableList;
import javafx.fxml.FXMLLoader;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Node;
import javafx.scene.Scene;
import javafx.scene.control.Button;
import javafx.scene.control.ButtonBar;
import javafx.scene.control.ButtonBase;
import javafx.scene.control.ButtonType;
import javafx.scene.control.ContextMenu;
import javafx.scene.control.Dialog;
import javafx.scene.control.Label;
import javafx.scene.control.Menu;
import javafx.scene.control.MenuBar;
import javafx.scene.control.MenuItem;
import javafx.scene.control.ScrollPane;
import javafx.scene.control.SeparatorMenuItem;
import javafx.scene.control.TextInputControl;
import javafx.scene.control.ToggleButton;
import javafx.scene.control.ToggleGroup;
import javafx.scene.control.Tooltip;
import javafx.scene.input.Clipboard;
import javafx.scene.input.ClipboardContent;
import javafx.scene.input.KeyCode;
import javafx.scene.input.KeyCodeCombination;
import javafx.scene.input.KeyCombination;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.scene.paint.Color;
import javafx.stage.Stage;
import javafx.util.Duration;

import java.net.URI;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CancellationException;
import java.util.function.Consumer;

public final class App extends Application {
    enum Page {
        HOME("首页", Ui.HOME), PLAZA("胶囊广场", Ui.PLAZA), CREATE("写一枚", Ui.PEN), OPEN("开启胶囊", Ui.KEY),
        MINE("我创建的", Ui.PILL), FAVORITES("我收藏的", Ui.HEART), SETTINGS("账号设置", Ui.USER),
        ABOUT("关于", Ui.INFO), DETAIL("", "");
        final String title;
        final String icon;
        Page(String title, String icon) { this.title = title; this.icon = icon; }
        boolean account() { return this == CREATE || this == MINE || this == FAVORITES || this == SETTINGS; }
    }

    final java.util.prefs.Preferences prefs = java.util.prefs.Preferences.userRoot().node("pro/hellotime/rotation-independent");
    final BooleanProperty dark = new SimpleBooleanProperty();
    final Map<Page, ToggleButton> navigation = new LinkedHashMap<>();
    final ToggleGroup group = new ToggleGroup();
    final boolean mac = System.getProperty("os.name").startsWith("Mac");

    Stage stage;
    StackPane studio, viewport, overlays;
    VBox sidebar;
    ScrollPane scroll;
    Api api;
    CredentialStore credentials;
    Browse browse;
    Account account;
    DesktopActions desktop;
    AboutView about;
    Api.User user;
    JsonNode health;
    String backend = "";
    Page page = Page.HOME;
    Page back = Page.HOME;
    int view;
    Detail detail;
    Compose compose;
    Capsule receipt;
    boolean restoring;
    boolean quitting;
    private boolean collapsed;
    private boolean narrow;
    private Timeline sidebarMotion;
    private PauseTransition toastTimer;
    private Node toastNode;
    private Timeline healthTimer;
    private ButtonBase appearance;
    private Label connected;
    private Node connectionDot;
    private Tooltip connectionHint;

    @Override public void start(Stage window) throws Exception {
        stage = window;
        URI origin = URI.create(System.getenv().getOrDefault("HT_API_BASE", "http://127.0.0.1:9080"));
        if (origin.getHost() == null || !List.of("http", "https").contains(origin.getScheme())) {
            throw new IllegalArgumentException("HT_API_BASE 需要使用 http 或 https 地址");
        }
        credentials = new CredentialStore(origin.toString());
        api = new Api(origin, credentials::save, () -> Platform.runLater(this::expired));
        browse = new Browse(this);
        account = new Account(this);
        desktop = new DesktopActions(this);
        about = new AboutView(this);
        var loader = new FXMLLoader(App.class.getResource("shell.fxml"));
        studio = loader.load();
        var ns = loader.getNamespace();
        viewport = (StackPane)ns.get("viewport");
        overlays = (StackPane)ns.get("overlays");
        sidebar = (VBox)ns.get("sidebar");
        scroll = (ScrollPane)ns.get("scroll");
        MenuBar bar = (MenuBar)ns.get("menus");
        installMenu(bar);

        var scene = new Scene(studio, 1180, 790);
        setTheme();
        dark.addListener(ignored -> {
            applyTheme(scene.getStylesheets());
            accent(studio);
            if (appearance != null) appearance.setText(compact() ? "" : isDark() ? "切换浅色" : "切换深色");
        });
        Platform.getPreferences().colorSchemeProperty().addListener(ignored -> setTheme());
        Platform.getPreferences().accentColorProperty().addListener(ignored -> accent(studio));
        applyTheme(scene.getStylesheets());
        accent(studio);
        collapsed = prefs.getBoolean("sidebar.collapsed", false);
        scene.widthProperty().addListener((obs, old, width) -> {
            boolean newNarrow = width.doubleValue() < 850;
            if (narrow != newNarrow) {
                narrow = newNarrow;
                renderSidebar(true);
            }
        });
        stage.setTitle("HelloTime Pro · 旋光");
        stage.getIcons().add(Ui.ICON);
        stage.setMinWidth(476);
        stage.setMinHeight(570);
        stage.setScene(scene);
        stage.setOnCloseRequest(event -> {
            event.consume();
            quit();
        });
        restoring = true;
        go(Page.HOME);
        stage.show();
        desktop.syncTray();
        getHealth();
        healthTimer = new Timeline(new KeyFrame(Duration.seconds(25), event -> getHealth()));
        healthTimer.setCycleCount(Timeline.INDEFINITE);
        healthTimer.play();
        credentials.load().thenCompose(api::restore).whenComplete((restored, error) -> Platform.runLater(() -> {
            if (quitting) return;
            restoring = false;
            if (restored != null && user == null) {
                user = restored;
                renderSidebar(false);
                if (page == Page.HOME || page == Page.PLAZA || page == Page.OPEN) go(page);
            } else renderSidebar(false);
            if (restored != null) desktop.refreshUpcoming();
        }));
    }

    private void installMenu(MenuBar bar) {
        var capsules = new Menu("胶囊");
        capsules.getItems().addAll(item("写一枚", KeyCode.N, () -> go(Page.CREATE)),
                item("开启胶囊", KeyCode.O, () -> go(Page.OPEN)), new SeparatorMenuItem(),
                item("导出胶囊…", KeyCode.E, () -> desktop.export(null)));
        if (!mac) capsules.getItems().addAll(new SeparatorMenuItem(), item("退出 HelloTime Pro", null, this::quit));
        var edit = new Menu("编辑");
        edit.getItems().addAll(item("撤销", KeyCode.Z, () -> textEdit(TextInputControl::undo)),
                item("重做", KeyCode.Z, () -> textEdit(TextInputControl::redo)),
                new SeparatorMenuItem(), item("剪切", KeyCode.X, () -> textEdit(TextInputControl::cut)),
                item("复制", KeyCode.C, () -> textEdit(TextInputControl::copy)),
                item("粘贴", KeyCode.V, () -> textEdit(TextInputControl::paste)),
                item("全选", KeyCode.A, () -> textEdit(TextInputControl::selectAll)));
        edit.getItems().get(1).setAccelerator(new KeyCodeCombination(KeyCode.Z, KeyCombination.SHORTCUT_DOWN, KeyCombination.SHIFT_DOWN));
        var viewMenu = new Menu("视图");
        viewMenu.getItems().addAll(item("切换明暗", null, this::toggleTheme),
                item("跟随系统外观", null, () -> { prefs.remove("theme"); setTheme(); }),
                item("收起 / 展开导航", null, this::toggleSidebar));
        var help = new Menu("帮助");
        help.getItems().addAll(item("关于 HelloTime Pro", null, () -> go(Page.ABOUT)),
                item("账号设置", KeyCode.COMMA, () -> go(Page.SETTINGS)));
        bar.getMenus().addAll(capsules, edit, viewMenu, help);
        bar.setUseSystemMenuBar(mac);
    }

    private void textEdit(Consumer<TextInputControl> action) {
        if (stage.getScene().getFocusOwner() instanceof TextInputControl input) action.accept(input);
    }

    static MenuItem item(String caption, KeyCode key, Runnable action) {
        var item = new MenuItem(caption);
        if (key != null) item.setAccelerator(new KeyCodeCombination(key, KeyCombination.SHORTCUT_DOWN));
        item.setOnAction(event -> action.run());
        return item;
    }

    void go(Page next) {
        if (next.account() && user == null) {
            requireLogin(next == Page.CREATE ? "登录后才能写胶囊" : "登录后可以查看你的胶囊",
                    "登录后，你可以写胶囊、查看回执，也可以把想等的胶囊收藏起来。",
                    () -> go(next));
            updateSelection();
            return;
        }
        select(next);
        Node body = switch (next) {
            case HOME -> browse.home(view);
            case PLAZA -> browse.plaza(view);
            case OPEN -> browse.open(view);
            case CREATE -> {
                compose = new Compose(this, view);
                yield compose.build();
            }
            case MINE, FAVORITES -> account.list(view, next == Page.FAVORITES);
            case SETTINGS -> account.settings(view);
            case ABOUT -> about.build();
            case DETAIL -> throw new IllegalArgumentException();
        };
        show(body);
    }

    void open(String code, boolean celebrate) {
        open(code, celebrate, null);
    }

    void open(String code, boolean celebrate, Capsule found) {
        if (page != Page.DETAIL) back = page;
        select(Page.DETAIL);
        detail = new Detail(this, view, code, celebrate);
        show(detail.build(found));
    }

    private void select(Page next) {
        view++;
        if (detail != null) detail.dispose();
        if (compose != null) compose.dispose();
        detail = null;
        compose = null;
        receipt = null;
        overlays.getChildren().removeIf(node -> node != toastNode);
        page = next;
        updateSelection();
    }

    private void show(Node body) {
        viewport.getChildren().setAll(body);
        scroll.setVvalue(0);
        if (!reduced()) {
            var reveal = new FadeTransition(Duration.millis(190), body);
            reveal.setFromValue(.72);
            reveal.setToValue(1);
            reveal.play();
        }
    }

    private void updateSelection() {
        group.selectToggle(navigation.get(page == Page.DETAIL ? back : page));
    }

    private boolean compact() { return collapsed || narrow; }

    private void toggleSidebar() {
        collapsed = !collapsed;
        prefs.putBoolean("sidebar.collapsed", collapsed);
        renderSidebar(true);
    }

    void renderSidebar(boolean animate) {
        boolean compact = compact();
        double start = sidebar.getWidth();
        double goal = compact ? 64 : 230;
        if (sidebarMotion != null) sidebarMotion.stop();
        sidebar.setMinWidth(64);
        sidebar.setMaxWidth(230);
        sidebar.setPrefWidth(animate && start >= 64 ? start : goal);
        var panel = Ui.iconButton(Ui.PANEL, compact ? "展开导航" : "收起导航", this::toggleSidebar);
        var brand = compact ? Ui.row(8, panel) : Ui.row(8, panel, Ui.logo(25), Ui.label("HelloTime Pro", "brand-name"));
        if (compact) brand.setAlignment(Pos.CENTER);
        group.getToggles().clear();
        navigation.clear();
        var links = Ui.column(2);
        for (var entry : List.of(Page.HOME, Page.PLAZA, Page.CREATE, Page.OPEN)) links.getChildren().add(nav(entry, compact));
        if (user != null) {
            if (!compact) links.getChildren().add(Ui.label("我的", "nav-section", "dim"));
            for (var entry : List.of(Page.MINE, Page.FAVORITES, Page.SETTINGS)) links.getChildren().add(nav(entry, compact));
        }
        var about = nav(Page.ABOUT, compact);
        VBox.setMargin(about, new Insets(9, 0, 0, 0));
        links.getChildren().add(about);
        var footer = Ui.column(3);
        footer.getStyleClass().add("side-foot");
        appearance = sideButton(isDark() ? "切换浅色" : "切换深色", Ui.icon(Ui.MOON), compact, this::toggleTheme);
        footer.getChildren().add(appearance);
        if (user != null) {
            var face = Ui.avatar(user.avatarId(), 27);
            var profile = sideButton(user.nickname(), face, compact, () -> {});
            if (!compact) {
                profile.setText("");
                var identity = Ui.column(1, Ui.label(user.nickname(), "subhead"), Ui.label(user.email(), "dim"));
                profile.setGraphic(Ui.row(9, face, identity));
            }
            Tooltip.install(profile, new Tooltip(user.email()));
            profile.setOnAction(event -> {
                var menu = new ContextMenu(item("账号设置", null, () -> go(Page.SETTINGS)),
                        item("退出登录", null, this::signOut));
                applyTheme(menu.getScene().getStylesheets());
                menu.show(profile, javafx.geometry.Side.TOP, 0, 0);
            });
            footer.getChildren().add(profile);
        } else {
            var sign = sideButton(restoring ? "正在恢复会话…" : "登录 / 注册", Ui.icon(Ui.USER), compact, () -> account.auth(false, () -> go(page)));
            sign.getStyleClass().add("primary");
            sign.setDisable(restoring);
            footer.getChildren().add(sign);
        }
        connected = Ui.label("", "dim");
        connectionDot = Ui.dot(health != null);
        Node connection = compact ? connectionDot : Ui.row(9, connectionDot, connected);
        var info = sideButton("", connection, compact, () -> go(Page.ABOUT));
        info.setId("backend-connection");
        connectionHint = new Tooltip();
        info.setTooltip(connectionHint);
        footer.getChildren().add(info);
        sidebar.getChildren().setAll(brand, links, Ui.flex(), footer);
        updateConnection();
        updateSelection();
        if (animate && !reduced() && Math.abs(start - goal) > 1) {
            sidebarMotion = new Timeline(new KeyFrame(Duration.millis(245),
                    new KeyValue(sidebar.prefWidthProperty(), goal, javafx.animation.Interpolator.EASE_BOTH)));
            sidebarMotion.play();
        } else sidebar.setPrefWidth(goal);
    }

    private Button sideButton(String title, Node graphic, boolean compact, Runnable run) {
        var button = Ui.button(compact ? "" : title, run, "nav");
        button.setMaxWidth(Double.MAX_VALUE);
        button.setGraphic(graphic);
        if (compact) {
            button.getStyleClass().add("compact");
            if (!title.isBlank()) button.setTooltip(new Tooltip(title));
        }
        button.setAccessibleText(title);
        return button;
    }

    private ToggleButton nav(Page entry, boolean compact) {
        var button = new ToggleButton(compact ? "" : entry.title, Ui.icon(entry.icon));
        button.setId("nav-" + entry.name().toLowerCase(java.util.Locale.ROOT));
        button.setAccessibleText(entry.title);
        button.getStyleClass().add("nav");
        button.setToggleGroup(group);
        button.setMaxWidth(Double.MAX_VALUE);
        if (compact) {
            button.getStyleClass().add("compact");
            button.setTooltip(new Tooltip(entry.title));
        }
        button.setOnAction(event -> go(entry));
        navigation.put(entry, button);
        return button;
    }

    void getHealth() {
        api.anonymous("GET", "/health", null).whenComplete((value, error) -> Platform.runLater(() -> {
            if (quitting) return;
            health = error == null && value.path("status").asText().equals("ok") ? value : null;
            backend = "";
            if (health != null) {
                for (var item : health.path("stack").path("items")) {
                    if ("framework".equals(item.path("role").asText())) {
                        backend = item.path("name").asText();
                        break;
                    }
                }
                if (backend.isBlank()) backend = health.path("service").asText("后端");
            }
            updateConnection();
            if (page == Page.ABOUT) about.refresh();
            desktop.rebuildTray();
            desktop.refreshUpcoming();
        }));
    }

    private void updateConnection() {
        if (connected == null) return;
        connected.setText(health == null ? "JavaFX · 后端离线" : "JavaFX × " + backend);
        connectionHint.setText(connected.getText());
        if (health == null && !connectionDot.getStyleClass().contains("offline")) connectionDot.getStyleClass().add("offline");
        if (health != null) connectionDot.getStyleClass().remove("offline");
    }

    void requireLogin(String title, String message, Runnable done) {
        if (user != null) { done.run(); return; }
        if (restoring) { toast("正在恢复会话，请稍候"); return; }
        confirm(title, message, "去登录", "再逛逛", false, () -> account.auth(false, done));
    }

    void signedIn(Api.User person) {
        user = person;
        restoring = false;
        renderSidebar(false);
        desktop.refreshUpcoming();
        toast("你好，" + person.nickname());
    }

    void updateUser(Api.User person) {
        user = person;
        renderSidebar(false);
    }

    void signOut() {
        api.logout();
        resetAccount();
        toast("已退出登录");
    }

    private void expired() {
        if (restoring) return;
        resetAccount();
        toast("登录已过期，请重新登录");
    }

    private void resetAccount() {
        user = null;
        renderSidebar(false);
        desktop.clearUpcoming();
        go(Page.HOME);
    }

    void confirm(String title, String text, String ok, String cancel, boolean destructive, Runnable done) {
        var box = Ui.column(8, Ui.wrap(text, "lede"));
        box.setPrefWidth(375);
        var dialog = dialog(title, box);
        var yes = new ButtonType(ok, ButtonBar.ButtonData.OK_DONE);
        var no = new ButtonType(cancel, ButtonBar.ButtonData.CANCEL_CLOSE);
        dialog.getDialogPane().getButtonTypes().setAll(no, yes);
        dialog.getDialogPane().lookupButton(yes).getStyleClass().add(destructive ? "danger" : "primary");
        if (destructive) {
            ((Button)dialog.getDialogPane().lookupButton(yes)).setDefaultButton(false);
            ((Button)dialog.getDialogPane().lookupButton(no)).setDefaultButton(true);
        }
        dialog.setOnHidden(event -> { if (dialog.getResult() == yes) done.run(); });
        dialog.show();
    }

    Dialog<ButtonType> dialog(String title, Node body) {
        var dialog = new Dialog<ButtonType>();
        dialog.initOwner(stage);
        dialog.setTitle(title);
        dialog.setHeaderText(title);
        var pane = dialog.getDialogPane();
        pane.setContent(body);
        applyTheme(pane.getStylesheets());
        accent(pane);
        return dialog;
    }

    void toast(String message) {
        if (toastTimer != null) toastTimer.stop();
        if (toastNode != null) overlays.getChildren().remove(toastNode);
        var banner = Ui.row(8, Ui.icon(Ui.INFO), Ui.wrap(message), Ui.button("×", () -> overlays.getChildren().remove(toastNode), "ghost"));
        banner.getStyleClass().add("toast");
        banner.setMaxSize(VBox.USE_PREF_SIZE, VBox.USE_PREF_SIZE);
        StackPane.setAlignment(banner, Pos.TOP_CENTER);
        StackPane.setMargin(banner, new Insets(12));
        overlays.getChildren().add(banner);
        toastNode = banner;
        if (!reduced()) {
            var slide = new javafx.animation.TranslateTransition(Duration.millis(210), banner);
            slide.setFromY(-19);
            slide.setToY(0);
            slide.play();
        }
        toastTimer = new PauseTransition(Duration.seconds(3.6));
        toastTimer.setOnFinished(event -> overlays.getChildren().remove(banner));
        toastTimer.play();
    }

    void copy(String text) {
        var data = new ClipboardContent();
        data.putString(text);
        Clipboard.getSystemClipboard().setContent(data);
        toast("已复制胶囊码");
    }

    <T> void load(int scope, CompletableFuture<T> task, Consumer<T> result, Consumer<Throwable> failure) {
        task.whenComplete((value, error) -> Platform.runLater(() -> {
            if (quitting || scope != view || Api.unwrap(error) instanceof CancellationException) return;
            if (error == null) result.accept(value);
            else failure.accept(Api.unwrap(error));
        }));
    }

    void applyTheme(ObservableList<String> styles) {
        styles.setAll(App.class.getResource(isDark() ? "dark.css" : "light.css").toExternalForm(),
                App.class.getResource("app.css").toExternalForm());
    }

    boolean isDark() { return dark.get(); }
    BooleanProperty darkProperty() { return dark; }

    boolean reduced() {
        String override = System.getenv("HT_MOTION");
        return override == null ? Platform.getPreferences().isReducedMotion()
                : List.of("reduce", "reduced", "off", "0").contains(override.toLowerCase(java.util.Locale.ROOT));
    }

    private void setTheme() {
        String forced = System.getenv("HT_THEME");
        String choice = forced == null ? prefs.get("theme", "system") : forced;
        dark.set(choice.equals("dark") || choice.equals("system") && Platform.getPreferences().getColorScheme() == ColorScheme.DARK);
    }

    private void toggleTheme() {
        prefs.put("theme", isDark() ? "light" : "dark");
        dark.set(!isDark());
    }

    private void accent(Node node) {
        Color color = Platform.getPreferences().getAccentColor();
        if (color == null) return;
        int red = (int)Math.round(color.getRed() * 255), green = (int)Math.round(color.getGreen() * 255),
                blue = (int)Math.round(color.getBlue() * 255);
        node.setStyle("-ht-accent: rgb(" + red + "," + green + "," + blue + ");");
    }

    void reveal() {
        stage.show();
        stage.setIconified(false);
        stage.toFront();
        stage.requestFocus();
    }

    void quit() {
        if (quitting) return;
        quitting = true;
        desktop.removeTrayBeforeQuit(Platform::exit);
    }

    @Override public void stop() {
        quitting = true;
        if (healthTimer != null) healthTimer.stop();
        if (detail != null) detail.dispose();
        if (compose != null) compose.dispose();
        if (desktop != null) desktop.close();
        if (credentials != null) credentials.close();
    }
}
