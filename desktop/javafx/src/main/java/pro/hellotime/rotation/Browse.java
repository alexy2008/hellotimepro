package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import javafx.animation.Animation;
import javafx.animation.FadeTransition;
import javafx.animation.KeyFrame;
import javafx.animation.PauseTransition;
import javafx.animation.Timeline;
import javafx.animation.TranslateTransition;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Node;
import javafx.scene.control.Button;
import javafx.scene.control.ComboBox;
import javafx.scene.control.Label;
import javafx.scene.control.TextField;
import javafx.scene.control.ToggleButton;
import javafx.scene.control.ToggleGroup;
import javafx.scene.input.KeyCode;
import javafx.scene.input.MouseButton;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.HBox;
import javafx.scene.layout.Priority;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.scene.text.Text;
import javafx.scene.text.TextFlow;
import javafx.util.Duration;

import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

final class Browse {
    private static final int PLAZA_SIZE = 9;
    private static final DateTimeFormatter CLOCK = DateTimeFormatter.ofPattern("yyyy.MM.dd  HH:mm:ss").withZone(Capsule.LOCAL);
    private final App app;
    private String lastQuery = "";
    private String filter = "all";
    private int sorting;
    private int pageIndex = 1;

    Browse(App app) { this.app = app; }

    Node home(int scope) {
        var caption = Ui.label("HELLOTIME PRO · 时间胶囊", "eyebrow");
        var opening = new Text("把此刻，寄给");
        var future = new Text("未来");
        var end = new Text("。");
        for (var text : List.of(opening, future, end)) text.getStyleClass().add("hero-title");
        future.getStyleClass().add("future");
        var title = new TextFlow(opening, future, end);
        title.setLineSpacing(-4);
        var shortcut = new CodeLookup(scope, true);
        var now = Ui.label("", "dim", "mono");
        clock(now, () -> now.setText(CLOCK.format(Instant.now())));
        var left = Ui.column(12, caption, title,
                Ui.wrap("写下一段话，选定一个未来的时刻，把它封进胶囊。\n在那之前，谁也读不到——包括你自己。", "lede"),
                Ui.flow(9, Ui.button("写一枚胶囊", () -> app.go(App.Page.CREATE), "primary", "large"),
                        Ui.button("逛逛胶囊广场", () -> app.go(App.Page.PLAZA), "large")),
                Ui.column(5, Ui.label("已有胶囊码？在这里开启", "dim"), shortcut.body),
                Ui.row(7, Ui.dot(true), Ui.label("此刻 ·", "dim"), now));
        left.setPadding(new Insets(16, 0, 5, 0));
        var art = new CapsuleArt(268, false, app.reduced());
        art.animate();
        art.style(.52, false, 0, 0);
        var slip = Ui.column(4, Ui.label("广场上最受期待的一枚", "dim"), Ui.label("正在寻找…", "subhead"));
        slip.getStyleClass().add("hero-slip");
        slip.setPadding(new Insets(12, 16, 12, 16));
        var hero = Ui.column(0, art, slip);
        hero.getStyleClass().add("stage");
        var stats = new GridPane();
        stats.setHgap(12);
        stats.setVgap(12);
        var grid = new CardGrid();
        var latest = Ui.row(10, Ui.column(2, Ui.label("广场上的新胶囊", "section"),
                Ui.wrap("最近封存、愿意被看见的几枚。", "dim")), Ui.flex(),
                Ui.button("去胶囊广场 →", () -> app.go(App.Page.PLAZA), "ghost"));
        var root = Ui.page(1150, Ui.split(left, hero, 665, .50), stats, latest, grid);
        app.load(scope, app.api.get("/plaza/stats"), data -> populateStats(stats, data), ignored -> {});
        app.load(scope, app.api.get("/plaza/capsules?filter=unopened&sort=hot&pageSize=1"), data -> {
            var candidates = Capsule.Page.read(data).items();
            if (candidates.isEmpty()) {
                slip.getChildren().setAll(Ui.label("广场上的胶囊都已开启", "small"));
                return;
            }
            Capsule chosen = candidates.getFirst();
            art.style(chosen.progress(), chosen.near(), 0, 0);
            var tick = Ui.label("", "small", "cold");
            clock(tick, () -> tick.setText(Capsule.span(chosen.remaining()) + " 后开启"));
            var target = Ui.wrap(chosen.title(), "subhead");
            var people = Ui.label("♡ " + chosen.favorites() + " 人在等它", "dim");
            slip.getChildren().setAll(Ui.label("广场上最受期待的一枚", "dim"), target, Ui.row(7, tick, Ui.flex(), people));
            makeOpen(hero, chosen.code());
        }, error -> slip.getChildren().setAll(Ui.label("暂时无法连接广场", "small"),
                Ui.button("重试", () -> app.go(App.Page.HOME), "ghost")));
        app.load(scope, app.api.get("/plaza/capsules?sort=new&pageSize=3"),
                data -> grid.show(Capsule.Page.read(data).items(), 0),
                error -> grid.status("暂时无法读取广场", Api.message(error), () -> app.go(App.Page.HOME)));
        return root;
    }

    private static void populateStats(GridPane stats, JsonNode data) {
        var counts = data.path("counts");
        var farthest = data.path("farthestOpenAt");
        String year = farthest.isTextual() ? String.valueOf(Instant.parse(farthest.asText()).atZone(Capsule.LOCAL).getYear()) : "—";
        var tiles = List.of(stat(counts.path("all").asText("0"), "枚胶囊在广场上"),
                stat(counts.path("unopened").asText("0"), "枚正在等待开启"),
                stat(counts.path("opened").asText("0"), "枚已经被人读到"),
                stat(year, "年，最远的一枚才会打开"));
        Runnable arrange = () -> {
            int cols = stats.getWidth() > 0 && stats.getWidth() < 550 ? 2 : 4;
            if (stats.getColumnConstraints().size() == cols) return;
            stats.getChildren().clear();
            stats.getColumnConstraints().clear();
            for (int i = 0; i < cols; i++) {
                var col = new javafx.scene.layout.ColumnConstraints();
                col.setPercentWidth(100.0 / cols);
                stats.getColumnConstraints().add(col);
            }
            for (int i = 0; i < tiles.size(); i++) stats.add(tiles.get(i), i % cols, i / cols);
        };
        stats.widthProperty().addListener(ignored -> arrange.run());
        arrange.run();
    }

    private static Node stat(String value, String title) {
        return Ui.card(4, 13, Ui.label(value, "mono-stat"), Ui.wrap(title, "small"));
    }

    Node plaza(int scope) { return new PlazaView(scope).root; }

    private final class PlazaView {
        private final int scope;
        private final VBox root;
        private final TextField query = new TextField();
        private final Label count = Ui.label("", "dim");
        private final CardGrid cards = new CardGrid();
        private final HBox pager = Ui.row(6);
        private final PauseTransition debounce = new PauseTransition(Duration.millis(300));
        private final String[] keys = {"all", "unopened", "opened"};
        private final String[] labels = {"全部", "封存中", "已开启"};
        private final ToggleButton[] tabs = new ToggleButton[3];
        private int request;

        PlazaView(int scope) {
            this.scope = scope;
            query.setId("plaza-search");
            query.setPrefWidth(237);
            query.setPromptText("搜索标题或昵称…");
            Ui.limit(query, 50);
            query.setText(lastQuery);
            var clear = Ui.button("×", query::clear, "ghost");
            clear.visibleProperty().bind(query.textProperty().isNotEmpty());
            clear.managedProperty().bind(clear.visibleProperty());
            var group = new ToggleGroup();
            var segment = Ui.row(3);
            for (int i = 0; i < tabs.length; i++) {
                var tab = new ToggleButton(labels[i]);
                tabs[i] = tab;
                tab.getStyleClass().add("segment");
                tab.setToggleGroup(group);
                tab.setSelected(keys[i].equals(filter));
                String key = keys[i];
                tab.setOnAction(event -> {
                    group.selectToggle(tab);
                    filter = key;
                    pageIndex = 1;
                    refresh();
                });
                segment.getChildren().add(tab);
            }
            var sort = new ComboBox<String>();
            sort.getItems().addAll("最新封存", "最多收藏");
            sort.getSelectionModel().select(sorting);
            sort.getSelectionModel().selectedIndexProperty().addListener((obs, old, next) -> {
                if (next.intValue() < 0) return;
                sorting = next.intValue();
                pageIndex = 1;
                refresh();
            });
            pager.setAlignment(Pos.CENTER);
            var heading = Ui.row(10, Ui.label("胶囊广场", "heading"), Ui.flex(),
                    Ui.button("我也放一枚", () -> app.go(App.Page.CREATE), "primary"));
            root = Ui.page(1150, heading,
                    Ui.wrap("这里陈列着愿意被看见的胶囊。封存中的只露出标题与倒计时；时间到了，才会交出里面的话。", "lede"),
                    Ui.flow(9, Ui.row(3, query, clear), segment, sort), count, cards, pager);
            query.textProperty().addListener((obs, old, next) -> {
                lastQuery = next;
                pageIndex = 1;
                request++;
                count.setText("");
                cards.status("正在查找胶囊…", "", null);
                pager.getChildren().clear();
                debounce.playFromStart();
            });
            debounce.setOnFinished(event -> { if (app.view == scope) refresh(); });
            query.setOnAction(event -> refresh());
            refresh();
        }

        private void refresh() {
            debounce.stop();
            int key = ++request;
            String q = query.getText().strip();
            String extra = q.isEmpty() ? "" : "&q=" + Api.query(q);
            count.setText("");
            cards.status("正在读取广场…", "", null);
            pager.getChildren().clear();
            app.load(scope, app.api.get("/plaza/stats" + (extra.isEmpty() ? "" : "?" + extra.substring(1))), data -> {
                if (request != key) return;
                for (int i = 0; i < tabs.length; i++) tabs[i].setText(labels[i] + "  " + data.path("counts").path(keys[i]).asInt());
            }, error -> {
                if (request != key) return;
                for (int i = 0; i < tabs.length; i++) tabs[i].setText(labels[i]);
            });
            app.load(scope, app.api.get("/plaza/capsules?page=" + pageIndex + "&pageSize=" + PLAZA_SIZE +
                    "&filter=" + filter + "&sort=" + (sorting == 0 ? "new" : "hot") + extra), data -> {
                if (request != key) return;
                var result = Capsule.Page.read(data);
                if (pageIndex > Math.max(result.pages(), 1)) {
                    pageIndex = Math.max(result.pages(), 1);
                    refresh();
                    return;
                }
                count.setText("共 " + result.total() + " 枚胶囊" + (q.isEmpty() ? "" : " · 关键词「" + q + "」"));
                if (result.items().isEmpty()) {
                    cards.status(q.isEmpty() ? "这里还没有胶囊" : "没有找到「" + q + "」",
                            q.isEmpty() ? "试试其他筛选条件。" : "换个关键词试试，标题和昵称都可以搜。", null);
                } else cards.show(result.items(), sorting == 1 && pageIndex == 1 && q.isEmpty() && filter.equals("all") ? 3 : 0);
                paginate(result.pages());
            }, error -> {
                if (request == key) cards.status("广场暂时打不开", Api.message(error), this::refresh);
            });
        }

        private void paginate(int pages) {
            if (pages <= 1) return;
            var previous = Ui.button("‹", () -> changePage(pageIndex - 1), "ghost");
            previous.setAccessibleText("上一页");
            previous.setDisable(pageIndex <= 1);
            pager.getChildren().add(previous);
            int first = Math.clamp(pageIndex - 2, 1, Math.max(1, pages - 4));
            for (int i = first; i <= Math.min(pages, first + 4); i++) {
                int number = i;
                pager.getChildren().add(Ui.button(Integer.toString(number), () -> changePage(number),
                        number == pageIndex ? "primary" : "ghost"));
            }
            var next = Ui.button("›", () -> changePage(pageIndex + 1), "ghost");
            next.setAccessibleText("下一页");
            next.setDisable(pageIndex >= pages);
            pager.getChildren().add(next);
        }

        private void changePage(int number) {
            pageIndex = number;
            app.scroll.setVvalue(0);
            refresh();
        }
    }

    Node open(int scope) {
        var art = CapsuleArt.shot(null, 240, 108);
        var lookup = new CodeLookup(scope, false);
        var main = Ui.column(12, art, Ui.label("开启胶囊", "heading"),
                Ui.wrap("输入 8 位胶囊码。到了开启时间，就能读到里面的话；还没到，就陪它一起倒数。", "lede"),
                lookup.body);
        main.setAlignment(Pos.CENTER);
        var recent = Ui.column(7);
        if (app.user != null) {
            recent.getChildren().add(Ui.label("我封存过的胶囊", "subhead"));
            app.load(scope, app.api.get("/me/capsules?pageSize=3"), data -> {
                var items = Capsule.Page.read(data).items();
                if (items.isEmpty()) recent.getChildren().add(Ui.label("还没有写过胶囊。", "small"));
                else for (var capsule : items) {
                    var row = Ui.row(7, CapsuleArt.shot(capsule, 69, 37), Ui.wrap(capsule.title()), Ui.flex(),
                            Ui.label(capsule.code(), "mono", "dim"), badge(capsule.opened()));
                    var pane = Ui.card(0, 3, row);
                    makeOpen(pane, capsule.code());
                    recent.getChildren().add(pane);
                }
            }, error -> recent.getChildren().add(Ui.button("重试读取列表", () -> app.go(App.Page.OPEN), "ghost")));
        }
        var page = Ui.page(670, main, recent);
        VBox.setMargin(main, new Insets(18, 0, 17, 0));
        javafx.application.Platform.runLater(() -> { if (app.view == scope) lookup.pad.focus(0); });
        return page;
    }

    private final class CodeLookup {
        private final VBox body;
        private final CodePad pad;
        private final Label error = Ui.wrap("", "error");
        private final Button action;
        private final int scope;
        private int request;

        CodeLookup(int scope, boolean compact) {
            this.scope = scope;
            pad = new CodePad(compact, () -> submit(false), () -> {
                request++;
                actionReady();
                error.setText("");
            });
            action = Ui.button("开启", () -> submit(true), compact ? "" : "primary", compact ? "" : "large");
            action.setId(compact ? "quick-open" : "open-submit");
            body = compact ? Ui.column(3, Ui.flow(6, pad, action), error) : Ui.column(9, pad, action, error);
            if (!compact) body.setAlignment(Pos.CENTER);
            error.visibleProperty().bind(error.textProperty().isNotEmpty());
            error.managedProperty().bind(error.visibleProperty());
        }

        private void actionReady() { action.setDisable(false); action.setText("开启"); }

        private void submit(boolean explicit) {
            if (action.isDisabled() || app.view != scope) return;
            var code = pad.code();
            if (code.length() != 8) {
                if (explicit) { error.setText("请填满 8 位字母或数字"); pad.error(app.reduced()); }
                return;
            }
            int key = ++request;
            action.setDisable(true);
            action.setText("查找中…");
            error.setText("");
            app.load(scope, app.api.get("/capsules/" + code), data -> {
                if (request != key) return;
                Runnable ready = () -> {
                    if (request == key && app.view == scope) app.open(code, true, Capsule.read(data));
                };
                if (app.reduced()) ready.run();
                else {
                    var join = new javafx.animation.ScaleTransition(Duration.millis(160), pad);
                    join.setFromX(1);
                    join.setToX(.93);
                    join.setAutoReverse(true);
                    join.setCycleCount(2);
                    join.setOnFinished(event -> ready.run());
                    join.play();
                }
            }, failure -> {
                if (request != key) return;
                actionReady();
                error.setText(Api.message(failure));
                if (Api.notFound(failure)) pad.error(app.reduced());
            });
        }
    }

    static Label badge(boolean opened) { return Ui.label(opened ? "已开启" : "封存中", "badge", opened ? "opened" : "sealed"); }

    private void makeOpen(Node element, String code) {
        element.getStyleClass().add("clickable");
        element.setFocusTraversable(true);
        element.setOnMouseClicked(event -> {
            if (event.getButton() == MouseButton.PRIMARY) app.open(code, false);
        });
        element.setOnKeyPressed(event -> {
            if (event.getCode() == KeyCode.ENTER || event.getCode() == KeyCode.SPACE) {
                app.open(code, false);
                event.consume();
            }
        });
    }

    static void clock(Node node, Runnable tick) {
        tick.run();
        var clock = new Timeline(new KeyFrame(Duration.seconds(1), event -> tick.run()));
        clock.setCycleCount(Animation.INDEFINITE);
        node.sceneProperty().addListener((obs, old, scene) -> {
            if (scene == null) clock.stop();
            else { tick.run(); clock.play(); }
        });
        if (node.getScene() != null) clock.play();
    }

    private final class CardGrid extends GridPane {
        private List<Node> tiles = List.of();
        private int columns;

        CardGrid() {
            setHgap(14);
            setVgap(14);
            widthProperty().addListener(ignored -> layoutCards(false));
        }

        void status(String title, String detail, Runnable retry) {
            tiles = List.of();
            columns = 0;
            getColumnConstraints().clear();
            var card = Ui.card(9, 28, Ui.icon(Ui.PILL), Ui.wrap(title, "subhead"));
            card.setAlignment(Pos.CENTER);
            if (!detail.isEmpty()) card.getChildren().add(Ui.wrap(detail, "small"));
            if (retry != null) card.getChildren().add(Ui.button("重试", retry));
            getChildren().setAll(card);
            GridPane.setHgrow(card, Priority.ALWAYS);
        }

        void show(List<Capsule> content, int ranked) {
            var built = new java.util.ArrayList<Node>();
            for (int i = 0; i < content.size(); i++) built.add(card(content.get(i), i < ranked ? i + 1 : 0));
            tiles = built;
            layoutCards(true);
            if (!app.reduced()) for (int i = 0; i < tiles.size(); i++) {
                var fade = new FadeTransition(Duration.millis(250), tiles.get(i));
                fade.setFromValue(.1);
                fade.setToValue(1);
                fade.setDelay(Duration.millis(i * 32L));
                fade.play();
            }
        }

        private void layoutCards(boolean force) {
            if (tiles.isEmpty()) return;
            int wanted = Math.clamp((int)((getWidth() + 14) / 251), 1, 3);
            if (getWidth() == 0) wanted = 3;
            if (wanted == columns && !force) return;
            columns = wanted;
            getChildren().clear();
            getColumnConstraints().clear();
            for (int c = 0; c < columns; c++) {
                var column = new javafx.scene.layout.ColumnConstraints();
                column.setPercentWidth(100.0 / columns);
                getColumnConstraints().add(column);
            }
            for (int i = 0; i < tiles.size(); i++) add(tiles.get(i), i % columns, i / columns);
        }
    }

    private Node card(Capsule capsule, int rank) {
        var portrait = CapsuleArt.shot(capsule, 235, 119);
        var tags = Ui.row(4, badge(capsule.opened()));
        if (rank > 0) tags.getChildren().add(Ui.label("热度 No." + rank, "badge"));
        if (app.user != null && capsule.author().equals(app.user.nickname())) tags.getChildren().add(Ui.label("我", "badge"));
        tags.setMaxSize(Region.USE_PREF_SIZE, Region.USE_PREF_SIZE);
        StackPane.setAlignment(tags, Pos.TOP_LEFT);
        StackPane.setMargin(tags, new Insets(8));
        var shot = new StackPane(portrait, tags);
        shot.getStyleClass().add("shot");
        shot.setMinHeight(119);
        var person = Ui.row(6, Ui.avatar(capsule.avatar(), 17), Ui.label(capsule.author(), "small"));
        var summary = Ui.wrap(capsule.opened() ? Ui.shortText(capsule.preview().replace('\n', ' '), 52) : "", "small");
        if (!capsule.opened()) {
            summary.getStyleClass().add("cold");
            clock(summary, () -> summary.setText(capsule.remaining() > 0 ? Capsule.span(capsule.remaining()) + " 后开启" : "等待服务端确认开启"));
        }
        var foot = Ui.row(5, Ui.label(capsule.opened() ? Capsule.date(capsule.openAt()) + " 开启" :
                "封存于 " + Capsule.date(capsule.createdAt()), capsule.opened() ? "warm" : "dim", "small"),
                Ui.flex(), Ui.label((capsule.favorite() ? "♥ " : "♡ ") + capsule.favorites(), capsule.favorite() ? "warm" : "small"));
        var caption = Ui.label(capsule.title(), "subhead");
        caption.setMaxWidth(Double.MAX_VALUE);
        var text = Ui.column(6, caption, person, summary, Ui.flex(), foot);
        text.setPadding(new Insets(11, 14, 12, 14));
        text.setMinHeight(113);
        VBox.setVgrow(text, Priority.ALWAYS);
        var box = Ui.card(0, 0, shot, text);
        box.setMinWidth(0);
        box.getStyleClass().add("capsule-card");
        box.setAccessibleText(capsule.title());
        makeOpen(box, capsule.code());
        if (!app.reduced()) box.hoverProperty().addListener((obs, old, hover) -> {
            var raise = new TranslateTransition(Duration.millis(155), box);
            raise.setToY(hover ? -3 : 0);
            raise.play();
            var tilt = new javafx.animation.RotateTransition(Duration.millis(260), portrait);
            tilt.setToAngle(hover ? 4 : 0);
            tilt.play();
        });
        return box;
    }
}
