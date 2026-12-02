package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import javafx.animation.FadeTransition;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Node;
import javafx.scene.control.Button;
import javafx.scene.control.ButtonBar;
import javafx.scene.control.ButtonType;
import javafx.scene.control.CheckBox;
import javafx.scene.control.ContextMenu;
import javafx.scene.control.Dialog;
import javafx.scene.control.Label;
import javafx.scene.control.PasswordField;
import javafx.scene.control.ScrollPane;
import javafx.scene.control.TextField;
import javafx.scene.control.TitledPane;
import javafx.scene.control.ToggleButton;
import javafx.scene.control.ToggleGroup;
import javafx.scene.input.KeyCode;
import javafx.scene.input.MouseButton;
import javafx.scene.layout.FlowPane;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.HBox;
import javafx.scene.layout.Priority;
import javafx.scene.layout.VBox;
import javafx.util.Duration;

import java.util.Map;

final class Account {
    private static final int SIZE = 12;
    private final App app;
    private JsonNode avatars;
    private Dialog<ButtonType> auth;

    Account(App app) {
        this.app = app;
        try (var input = Account.class.getResourceAsStream("/avatars/catalog.json")) {
            avatars = Api.JSON.readTree(input).path("avatars");
        } catch (Exception error) {
            avatars = Api.JSON.createArrayNode();
        }
    }

    Node list(int scope, boolean saved) { return new CapsuleList(scope, saved).root; }

    private final class CapsuleList {
        final int scope;
        final boolean saved;
        final PageWindow model = new PageWindow(SIZE);
        final VBox root;
        final VBox identity = Ui.card(6, 14);
        final VBox entries = Ui.column(0);
        final Label message = Ui.wrap("", "small");
        final Button more = Ui.button("加载更多", this::fetch);
        boolean loading;
        boolean editing;

        CapsuleList(int scope, boolean saved) {
            this.scope = scope;
            this.saved = saved;
            var title = saved ? "我收藏的" : "我创建的";
            var controls = Ui.row(7, message, Ui.flex(), more);
            root = Ui.page(930, Ui.label(title, "heading"), identity, Ui.card(4, 4, entries), controls);
            if (!saved) root.getChildren().add(Ui.wrap("胶囊封存后，内容与开启时间无法修改。你可以随时删除自己的胶囊。", "dim"));
            entries.setId(saved ? "favorite-capsules" : "created-capsules");
            more.setId("list-next");
            profileHeader(scope, identity);
            fetch();
        }

        private void showMore(boolean show) {
            more.setVisible(show);
            more.setManaged(show);
        }

        private void fetch() {
            if (loading || editing) return;
            int page = model.page();
            loading = true;
            more.setDisable(true);
            message.setText("正在读取…");
            String target = saved ? "/me/favorites" : "/me/capsules";
            app.load(scope, app.api.get(target + "?page=" + page + "&pageSize=" + SIZE), data -> {
                loading = false;
                more.setDisable(false);
                more.setText("加载更多");
                int previous = model.rows().size();
                model.merge(page, Capsule.Page.read(data));
                renderRows();
                message.setText(model.total() == 0 ? "" : model.rows().size() + " / " + model.total() + " 枚");
                if (model.hasMore() && model.rows().size() == previous) {
                    message.setText("列表刚刚发生变化，可再加载一次。");
                }
                showMore(model.hasMore());
            }, error -> {
                loading = false;
                message.setText(Api.message(error));
                more.setDisable(false);
                more.setText("重试");
                showMore(true);
            });
        }

        private void renderRows() {
            entries.getChildren().clear();
            if (model.rows().isEmpty()) {
                var empty = Ui.column(8, Ui.label(saved ? "还没有收藏" : "还没有封存过胶囊", "subhead"),
                        Ui.button(saved ? "逛逛广场" : "写一枚胶囊", () -> app.go(saved ? App.Page.PLAZA : App.Page.CREATE), "ghost"));
                empty.setPadding(new Insets(19));
                entries.getChildren().add(empty);
                return;
            }
            model.rows().forEach(capsule -> entries.getChildren().add(row(capsule)));
        }

        private HBox row(Capsule capsule) {
            var key = Ui.button(capsule.code(), () -> app.copy(capsule.code()), "ghost", "mono");
            key.setPadding(new Insets(2, 1, 2, 1));
            var description = Ui.column(2, Ui.wrap(capsule.title(), "subhead"), key);
            var badge = Browse.badge(capsule.opened());
            var row = Ui.row(9, CapsuleArt.shot(capsule, 72, 43), description, Ui.flex(), badge);
            if (!saved) row.getChildren().add(Ui.label(capsule.inPlaza() ? "广场公开" : "仅凭码可见", "badge"));
            var remove = Ui.button(saved ? "取消收藏" : "删除", () -> remove(capsule, row), "ghost");
            row.getChildren().add(remove);
            row.getStyleClass().addAll("list-row", "clickable");
            row.setAccessibleText(capsule.title());
            row.setFocusTraversable(true);
            row.setOnMouseClicked(event -> {
                if (event.getButton() == MouseButton.PRIMARY
                        && !insideButton(event.getPickResult().getIntersectedNode())) app.open(capsule.code(), false);
            });
            var menu = new ContextMenu(App.item("复制胶囊码", null, () -> app.copy(capsule.code())),
                    App.item("导出胶囊…", null, () -> app.desktop.export(capsule.code())),
                    App.item(saved ? "取消收藏" : "删除…", null, () -> remove(capsule, row)));
            app.applyTheme(menu.getScene().getStylesheets());
            row.setOnContextMenuRequested(event -> menu.show(row, event.getScreenX(), event.getScreenY()));
            row.setOnKeyPressed(event -> {
                if (event.getTarget() != row) return;
                if (event.getCode() == KeyCode.ENTER) app.open(capsule.code(), false);
                if (event.getCode() == KeyCode.DELETE && !saved) remove(capsule, row);
            });
            return row;
        }

        private boolean insideButton(Node node) {
            for (Node parent = node; parent != null; parent = parent.getParent()) if (parent instanceof Button) return true;
            return false;
        }

        private void remove(Capsule capsule, HBox row) {
            if (editing || loading) return;
            Runnable action = () -> removeRemote(capsule, row);
            if (saved) action.run();
            else app.confirm("删除这枚胶囊？", "《" + capsule.title() + "》会被永久删除。持有胶囊码 "
                            + capsule.code() + " 的人将无法再打开它，所有收藏也会一并删除。",
                    "删除", "再想想", true, action);
        }

        private void removeRemote(Capsule capsule, HBox row) {
            if (editing || loading || app.view != scope) return;
            editing = true;
            more.setDisable(true);
            row.setDisable(true);
            app.load(scope, app.api.change("DELETE", (saved ? "/me/favorites/" : "/me/capsules/") + capsule.id(), null), result -> {
                Runnable finish = () -> {
                    if (app.view != scope) return;
                    model.remove(capsule.id());
                    editing = false;
                    more.setDisable(false);
                    renderRows();
                    if (model.hasMore()) fetch();
                    else {
                        message.setText(model.total() == 0 ? "" : model.total() + " 枚");
                        showMore(false);
                    }
                    profileHeader(scope, identity);
                    app.desktop.refreshUpcoming();
                    app.toast(saved ? "已取消收藏" : "已删除胶囊");
                };
                if (app.reduced()) finish.run();
                else {
                    var fade = new FadeTransition(Duration.millis(160), row);
                    fade.setToValue(0);
                    fade.setOnFinished(event -> finish.run());
                    fade.play();
                }
            }, error -> {
                editing = false;
                row.setDisable(false);
                more.setDisable(false);
                app.toast(Api.message(error));
            });
        }
    }

    private void profileHeader(int scope, VBox target) {
        Api.User user = app.user;
        if (user == null) return;
        var person = Ui.row(9, Ui.avatar(user.avatarId(), 43), Ui.column(2,
                Ui.label(user.nickname(), "subhead"), Ui.label(user.email(), "dim")));
        var data = Ui.flow(12);
        target.getChildren().setAll(person, data);
        app.load(scope, app.api.get("/me/stats"), stats -> {
            data.getChildren().setAll(counter(stats, "created", "写下的胶囊"),
                    counter(stats, "unopened", "还在封存中"), counter(stats, "favoritesReceived", "被收藏"),
                    counter(stats, "favoritesGiven", "我收藏的"));
        }, error -> data.getChildren().setAll(Ui.button("重试读取统计", () -> profileHeader(scope, target), "ghost")));
    }

    private Node counter(JsonNode stats, String field, String description) {
        return Ui.column(2, Ui.label(stats.path(field).asText("0"), "mono-stat"), Ui.label(description, "dim"));
    }

    Node settings(int scope) {
        var identity = Ui.card(7, 14);
        profileHeader(scope, identity);
        var user = app.user;
        var email = new TextField(user.email());
        email.setEditable(false);
        email.setFocusTraversable(false);
        var nick = new TextField(user.nickname());
        Ui.limit(nick, 20);
        nick.setAccessibleText("昵称");
        var choice = new AvatarPicker(user.avatarId());
        var problem = Ui.wrap("", "error");
        var save = Ui.button("保存更改", () -> {}, "primary");
        var reset = Ui.button("还原", () -> {
            nick.setText(app.user.nickname());
            choice.select(app.user.avatarId());
            problem.setText("");
        });
        nick.textProperty().addListener(ignored -> problem.setText(""));
        save.setOnAction(event -> {
            String name = nick.getText().strip();
            if (!Ui.nickname(name)) { problem.setText("昵称须为 2–20 个字母、数字、下划线或连字符"); return; }
            save.setDisable(true);
            app.load(scope, app.api.change("PATCH", "/me", Map.of("nickname", name, "avatarId", choice.value())), response -> {
                save.setDisable(false);
                app.updateUser(Api.User.read(response));
                profileHeader(scope, identity);
                app.toast("个人资料已更新");
            }, error -> {
                save.setDisable(false);
                problem.setText(conflict(error) ? "这个昵称已被使用" : Api.message(error));
            });
        });
        var grid = form();
        field(grid, 0, "邮箱", email, "邮箱是登录账号，不可修改。");
        field(grid, 2, "昵称", nick, "2–20 个字符，全站唯一。");
        field(grid, 4, "头像", choice.tiles, "十选一，点击头像即可更换。");
        var profile = panel("个人资料", Ui.column(8, grid, problem, Ui.row(6, Ui.flex(), reset, save)), true);

        var before = new PasswordField();
        var password = new PasswordField();
        var repeat = new PasswordField();
        var issues = Ui.wrap("", "error");
        var update = Ui.button("更新密码", () -> {}, "primary");
        update.setOnAction(event -> {
            if (before.getText().isEmpty()) { issues.setText("请输入当前密码"); return; }
            if (!Ui.password(password.getText())) { issues.setText("新密码须为 8–128 位，同时包含字母和数字"); return; }
            if (!password.getText().equals(repeat.getText())) { issues.setText("两次输入的新密码不一致"); return; }
            update.setDisable(true);
            app.load(scope, app.api.change("POST", "/me/password",
                    Map.of("currentPassword", before.getText(), "newPassword", password.getText())), ignored -> {
                app.signOut();
                app.toast("密码已更新，请重新登录");
                auth(false, () -> app.go(App.Page.SETTINGS));
            }, error -> {
                update.setDisable(false);
                issues.setText(Api.message(error));
            });
        });
        var passwordGrid = form();
        field(passwordGrid, 0, "当前密码", before, "");
        field(passwordGrid, 1, "新密码", password, "至少 8 位，同时包含字母和数字。");
        field(passwordGrid, 3, "再输一次", repeat, "修改成功后，需要在所有设备上重新登录。");
        var security = panel("修改密码", Ui.column(8, passwordGrid, issues, Ui.row(6, Ui.flex(), update)), false);

        var tray = new CheckBox("在" + (app.mac ? "菜单栏" : "系统托盘") + "显示图标");
        tray.setSelected(app.prefs.getBoolean("tray", true));
        tray.setDisable(!app.desktop.traySupported());
        tray.selectedProperty().addListener((obs, old, enabled) -> {
            app.prefs.putBoolean("tray", enabled);
            app.desktop.syncTray();
        });
        var device = panel("本机", Ui.column(8, tray,
                Ui.wrap(app.desktop.traySupported() ? "可查看连接状态、即将开启的胶囊和快捷入口。"
                        : "当前桌面环境未提供系统托盘。", "dim"),
                Ui.wrap("登录凭据 · " + app.credentials.location(), "small"),
                Ui.wrap("本机偏好 · Java Preferences", "small")), true);
        var root = Ui.page(850, Ui.label("账号设置", "heading"), identity, profile, security, device);
        fetchAvatars(scope, choice);
        app.load(scope, app.api.get("/me"), body -> {
            var refreshed = Api.User.read(body);
            if (nick.getText().equals(user.nickname()) && choice.value().equals(user.avatarId())) {
                nick.setText(refreshed.nickname());
                choice.select(refreshed.avatarId());
            }
            if (!refreshed.equals(app.user)) {
                app.updateUser(refreshed);
                profileHeader(scope, identity);
            }
        }, error -> problem.setText(Api.message(error)));
        return root;
    }

    private void fetchAvatars(int scope, AvatarPicker picker) {
        app.load(scope, app.api.anonymous("GET", "/avatars", null), data -> {
            if (data.isArray() && !data.isEmpty()) {
                avatars = data;
                picker.render();
            }
        }, ignored -> {});
    }

    void auth(boolean register, Runnable resume) {
        if (auth != null && auth.isShowing()) return;
        var fields = form();
        var email = new TextField();
        email.setPromptText("you@example.com");
        var nickname = new TextField();
        nickname.setPromptText("2–20 个字符");
        Ui.limit(nickname, 20);
        var pwd = new PasswordField();
        pwd.setPromptText(register ? "设置密码" : "输入密码");
        var picker = new AvatarPicker("glyph");
        field(fields, 0, "邮箱", email, register ? "作为登录账号，注册后不可修改。" : "");
        if (register) field(fields, 2, "昵称", nickname, "全站唯一，注册后可以改。");
        field(fields, 4, "密码", pwd, register ? "至少 8 位，同时包含字母和数字。" : "");
        if (register) field(fields, 6, "头像", picker.tiles, "");
        var error = Ui.wrap("", "error");
        var body = Ui.column(11, Ui.wrap(register ? "挑一个头像，然后写下你的第一枚胶囊。" : "你封存的胶囊，还在等你回来开启。", "lede"),
                fields, error);
        body.setPrefWidth(register ? 459 : 379);
        var dialog = app.dialog(register ? "领一个身份" : "欢迎回来", body);
        auth = dialog;
        var swap = Ui.button(register ? "已有账号，去登录" : "还没有账号？注册一个", () -> {
            dialog.close();
            auth(!register, resume);
        }, "ghost");
        body.getChildren().add(swap);
        var done = new ButtonType(register ? "创建账号，开始写胶囊" : "登录", ButtonBar.ButtonData.OK_DONE);
        dialog.getDialogPane().getButtonTypes().addAll(ButtonType.CANCEL, done);
        var commit = (Button)dialog.getDialogPane().lookupButton(done);
        commit.getStyleClass().add("primary");
        var cancel = dialog.getDialogPane().lookupButton(ButtonType.CANCEL);
        final boolean[] busy = {false};
        dialog.setOnCloseRequest(event -> { if (busy[0]) event.consume(); });
        dialog.setOnHidden(event -> { if (auth == dialog) auth = null; });
        commit.addEventFilter(javafx.event.ActionEvent.ACTION, event -> {
            event.consume();
            if (busy[0]) return;
            String mail = email.getText().strip();
            String name = nickname.getText().strip();
            if (Ui.length(mail) > 254 || !mail.matches("[^@\\s]+@[^@\\s]+")) { error.setText("请输入有效的邮箱地址"); return; }
            if (pwd.getText().isEmpty()) { error.setText("请输入密码"); return; }
            if (register && !Ui.nickname(name)) { error.setText("昵称须为 2–20 个字母、数字、下划线或连字符"); return; }
            if (register && !Ui.password(pwd.getText())) { error.setText("密码须为 8–128 位，同时包含字母和数字"); return; }
            Map<String, String> bodyData = register
                    ? Map.of("email", mail, "password", pwd.getText(), "nickname", name, "avatarId", picker.value())
                    : Map.of("email", mail, "password", pwd.getText());
            busy[0] = true;
            commit.setDisable(true);
            swap.setDisable(true);
            cancel.setDisable(true);
            error.setText("");
            app.api.authenticate(register, bodyData).whenComplete((person, failure) -> javafx.application.Platform.runLater(() -> {
                busy[0] = false;
                if (app.quitting || !dialog.isShowing()) return;
                commit.setDisable(false);
                swap.setDisable(false);
                cancel.setDisable(false);
                if (failure != null) error.setText(Api.message(failure));
                else {
                    dialog.close();
                    app.signedIn(person);
                    if (register) app.go(App.Page.CREATE);
                    else resume.run();
                }
            }));
        });
        dialog.show();
        email.requestFocus();
        if (register) fetchAvatars(app.view, picker);
    }

    private boolean conflict(Throwable error) {
        return error instanceof Api.Failure failure && failure.status == 409;
    }

    private static GridPane form() {
        var grid = new GridPane();
        grid.setHgap(11);
        grid.setVgap(7);
        return grid;
    }

    private static void field(GridPane grid, int row, String name, Node input, String hint) {
        var label = Ui.label(name, "small");
        label.setLabelFor(input);
        GridPane.setValignment(label, javafx.geometry.VPos.TOP);
        GridPane.setMargin(label, new Insets(8, 0, 0, 0));
        grid.add(label, 0, row);
        grid.add(input, 1, row);
        GridPane.setHgrow(input, Priority.ALWAYS);
        if (!hint.isBlank()) grid.add(Ui.wrap(hint, "dim"), 1, row + 1);
    }

    private static TitledPane panel(String name, VBox content, boolean opened) {
        content.setPadding(new Insets(5));
        var pane = new TitledPane(name, content);
        pane.setExpanded(opened);
        return pane;
    }

    private final class AvatarPicker {
        final FlowPane tiles = Ui.flow(5);
        String selected;
        ToggleGroup group;

        AvatarPicker(String initial) {
            selected = initial;
            tiles.setPrefWrapLength(390);
            render();
        }

        void render() {
            group = new ToggleGroup();
            tiles.getChildren().clear();
            avatars.forEach(item -> {
                var id = item.path("id").asText();
                var name = item.path("name").asText();
                var button = new ToggleButton(name, Ui.avatar(id, 23));
                button.setToggleGroup(group);
                button.getStyleClass().add("segment");
                button.setSelected(id.equals(selected));
                button.setUserData(id);
                button.setOnAction(event -> { group.selectToggle(button); selected = id; });
                tiles.getChildren().add(button);
            });
        }

        String value() { return selected; }

        void select(String id) {
            selected = id;
            group.getToggles().stream().filter(toggle -> id.equals(toggle.getUserData())).findFirst().ifPresent(group::selectToggle);
        }
    }
}
