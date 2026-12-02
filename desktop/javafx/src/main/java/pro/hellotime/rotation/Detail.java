package pro.hellotime.rotation;

import javafx.animation.Animation;
import javafx.animation.FadeTransition;
import javafx.animation.Interpolator;
import javafx.animation.KeyFrame;
import javafx.animation.KeyValue;
import javafx.animation.RotateTransition;
import javafx.animation.ScaleTransition;
import javafx.animation.Timeline;
import javafx.beans.property.SimpleDoubleProperty;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Node;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.scene.shape.Rectangle;
import javafx.scene.transform.Rotate;
import javafx.util.Duration;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;

final class Detail {
    private final App app;
    private final int scope;
    private final String code;
    private final boolean celebrate;
    private final VBox slot = Ui.column(0);
    private final Label crumb = Ui.label("", "dim");
    private final List<Animation> motion = new ArrayList<>();
    private Capsule current;
    private CapsuleArt art;
    private StackPane stage;
    private Button favorite;
    private Label availability;
    private VBox information;
    private Timeline ticker;
    private Instant pollAfter = Instant.MIN;
    private int pollDelay = 1;
    private boolean polling;
    private boolean changingFavorite;

    Detail(App app, int scope, String code, boolean celebrate) {
        this.app = app;
        this.scope = scope;
        this.code = code;
        this.celebrate = celebrate;
    }

    Capsule current() { return current; }

    Node build(Capsule prefetched) {
        var back = Ui.iconButton(Ui.ARROW, "返回", () -> app.go(app.back));
        crumb.setText(app.back.title + "  ›  " + code);
        var root = Ui.page(1100, Ui.row(7, back, crumb), slot);
        root.setId("capsule-detail");
        if (prefetched != null) setCapsule(prefetched, celebrate);
        else fetch();
        return root;
    }

    private void fetch() {
        slot.getChildren().setAll(Ui.card(8, 25, Ui.label("正在查找胶囊…", "subhead")));
        app.load(scope, app.api.get("/capsules/" + code), body -> setCapsule(Capsule.read(body), celebrate), this::loadFailed);
    }

    private void loadFailed(Throwable error) {
        stopTicker();
        if (Api.notFound(error)) {
            current = null;
            slot.getChildren().setAll(Ui.card(9, 27, Ui.label("查无此胶囊", "section"),
                    Ui.wrap("请核对 8 位胶囊码。胶囊也可能已被创建者删除。", "small"),
                    Ui.button("重新输入胶囊码", () -> app.go(App.Page.OPEN), "ghost")));
        } else {
            slot.getChildren().setAll(Ui.card(9, 27, Ui.label("暂时无法查看胶囊", "section"), Ui.wrap(Api.message(error), "small"),
                    Ui.button("重试", this::fetch)));
        }
    }

    private void setCapsule(Capsule c, boolean animateOpen) {
        current = c;
        crumb.setText(app.back.title + "  ›  " + c.title());
        stage = new StackPane();
        stage.setMinWidth(0);
        availability = Browse.badge(c.opened());
        information = side();
        slot.getChildren().setAll(Ui.split(stage, information, 670, .57));
        if (c.opened() && !animateOpen) showLetter(false);
        else {
            buildSealed();
            if (c.opened()) unfold();
        }
    }

    private VBox side() {
        var c = current;
        var tags = Ui.row(5, availability, Ui.label(c.inPlaza() ? "广场公开" : "仅凭码可见", "badge"));
        var author = Ui.row(7, Ui.avatar(c.avatar(), 24), Ui.label("来自 " + c.author(), "muted"));
        var kv = new GridPane();
        kv.setHgap(12);
        kv.setVgap(11);
        kv.addRow(0, Ui.label("封存于", "dim"), Ui.wrap(Capsule.full(c.createdAt())));
        kv.addRow(1, Ui.label("开启时间", "dim"), Ui.wrap(Capsule.full(c.openAt())));
        kv.addRow(2, Ui.label("沉睡时长", "dim"), Ui.wrap(c.sleepSpan()));
        var copy = Ui.button("复制", () -> app.copy(c.code()));
        copy.setId("copy-code");
        kv.addRow(3, Ui.label("胶囊码", "dim"), Ui.row(10, Ui.label(c.code(), "mono", "subhead"), copy));
        favorite = Ui.button("", this::toggleFavorite);
        favorite.setId("favorite-toggle");
        setFavorite();
        var export = Ui.button("导出胶囊", () -> app.desktop.export(null), "primary");
        export.setGraphic(Ui.icon(Ui.SAVE));
        var info = Ui.column(13, tags, Ui.wrap(c.title(), "heading"), author, Ui.card(5, 15, kv), Ui.flow(8, favorite, export));
        info.setMinWidth(0);
        if (!c.inPlaza()) info.getChildren().add(Ui.wrap("这枚胶囊只对持有胶囊码的人可见。", "dim"));
        return info;
    }

    private void setFavorite() {
        favorite.setText((current.favorite() ? "♥  已收藏  " : "♡  收藏  ") + current.favorites());
        favorite.getStyleClass().remove("faved");
        if (current.favorite()) favorite.getStyleClass().add("faved");
    }

    private void toggleFavorite() {
        if (changingFavorite || current == null) return;
        if (app.user == null) {
            app.requireLogin("登录后才能收藏", "收藏后可以在「我收藏的」里找到这枚胶囊，等它开启。", this::toggleFavorite);
            return;
        }
        Capsule before = current;
        boolean add = !before.favorite();
        favorite.setDisable(true);
        changingFavorite = true;
        var request = add ? app.api.change("POST", "/me/favorites", Map.of("capsuleId", before.id()))
                : app.api.change("DELETE", "/me/favorites/" + before.id(), null);
        app.load(scope, request, payload -> {
            changingFavorite = false;
            favorite.setDisable(false);
            if (current == null) return;
            current = current.withFavorite(add, add ? payload.path("favoriteCount").asInt(before.favorites() + 1)
                    : Math.max(0, before.favorites() - 1));
            setFavorite();
            app.desktop.refreshUpcoming();
            if (!app.reduced()) {
                var beat = new ScaleTransition(Duration.millis(155), favorite);
                beat.setFromX(.94);
                beat.setFromY(.94);
                beat.setToX(1);
                beat.setToY(1);
                beat.setInterpolator(Interpolator.SPLINE(.2, .83, .35, 1));
                beat.play();
            }
            if (!add) app.load(scope, app.api.get("/capsules/" + code), data -> {
                if (!changingFavorite && current != null && !current.favorite()) {
                    var refreshed = Capsule.read(data);
                    current = current.withFavorite(refreshed.favorite(), refreshed.favorites());
                    setFavorite();
                }
            }, ignored -> {});
        }, error -> {
            changingFavorite = false;
            favorite.setDisable(false);
            app.toast(Api.message(error));
        });
    }

    private void buildSealed() {
        art = new CapsuleArt(265, true, app.reduced());
        art.animate();
        var hint = Ui.label("拖动可以转动胶囊", "dim");
        var countdown = Ui.row(7);
        countdown.setAlignment(Pos.CENTER);
        String[] units = {"天", "时", "分", "秒"};
        List<Label> digits = new ArrayList<>();
        for (String unit : units) {
            var number = Ui.label("", "flip");
            number.setMinWidth(56);
            var cell = Ui.column(4, number, Ui.label(unit, "dim"));
            cell.setAlignment(Pos.CENTER);
            countdown.getChildren().add(cell);
            digits.add(number);
        }
        var progress = Ui.wrap("", "small");
        progress.setAlignment(Pos.CENTER);
        progress.setTextAlignment(javafx.scene.text.TextAlignment.CENTER);
        var panel = Ui.column(8, hint, art, Ui.label("距离开启还有", "subhead"), countdown, progress);
        panel.setAlignment(Pos.TOP_CENTER);
        panel.setPadding(new Insets(13, 12, 20, 12));
        stage.getStyleClass().add("stage");
        stage.getChildren().setAll(panel);
        if (current.opened()) return;
        Runnable tick = () -> {
            if (current == null || current.opened()) return;
            long left = current.remaining();
            long[] parts = {left / 86400, left % 86400 / 3600, left % 3600 / 60, left % 60};
            for (int i = 0; i < parts.length; i++) {
                var label = digits.get(i);
                var text = i == 0 ? Long.toString(parts[i]) : String.format(Locale.ROOT, "%02d", parts[i]);
                if (!text.equals(label.getText())) {
                    boolean previous = !label.getText().isEmpty();
                    label.setText(text);
                    if (!app.reduced() && previous) flip(label);
                }
            }
            double fraction = current.progress();
            art.style(left < 3600 ? Math.max(fraction, .94 + .06 * (1 - left / 3600.0)) : fraction, current.near(), 0, 0);
            if (left < 3600 && !digits.getLast().getStyleClass().contains("warm")) digits.getLast().getStyleClass().add("warm");
            if (Instant.now().isBefore(current.openAt())) {
                progress.setText(left < 3600 ? "最后 " + Math.max(1, (left + 59) / 60) + " 分钟 · 接缝的光环快要合拢了"
                        : String.format(Locale.ROOT, "时间已经走过 %.1f%% · 到点会自动开启", fraction * 100));
            } else {
                progress.setText("等待服务端确认开启…");
                if (!polling && !Instant.now().isBefore(pollAfter)) poll();
            }
        };
        ticker = new Timeline(new KeyFrame(Duration.seconds(1), event -> tick.run()));
        ticker.setCycleCount(Timeline.INDEFINITE);
        tick.run();
        ticker.play();
    }

    private void flip(Label label) {
        var transition = new RotateTransition(Duration.millis(190), label);
        transition.setAxis(Rotate.X_AXIS);
        transition.setFromAngle(-62);
        transition.setToAngle(0);
        transition.play();
    }

    private void poll() {
        polling = true;
        app.load(scope, app.api.get("/capsules/" + code), data -> {
            polling = false;
            var confirmed = Capsule.read(data);
            if (!confirmed.opened()) { waitToPoll(); return; }
            current = changingFavorite ? confirmed.withFavorite(current.favorite(), current.favorites()) : confirmed;
            setFavorite();
            availability.setText("已开启");
            availability.getStyleClass().remove("sealed");
            availability.getStyleClass().add("opened");
            unfold();
        }, error -> {
            polling = false;
            if (Api.notFound(error)) loadFailed(error);
            else waitToPoll();
        });
    }

    private void waitToPoll() {
        pollAfter = Instant.now().plusSeconds(pollDelay);
        pollDelay = Math.min(5, pollDelay * 2);
    }

    private void unfold() {
        stopTicker();
        if (app.reduced()) { showLetter(true); return; }
        art.lockPose(-13);
        var hint = Ui.label("点击任意处跳过", "dim");
        var button = Ui.button("读这封信", () -> showLetter(false), "ghost");
        var movement = Ui.column(8, art, hint, button);
        movement.setAlignment(Pos.CENTER);
        movement.setPadding(new Insets(13, 10, 22, 10));
        stage.getChildren().setAll(movement);
        stage.setOnMouseClicked(event -> showLetter(false));
        var amount = new SimpleDoubleProperty(0);
        amount.addListener((obs, old, value) -> {
            double t = value.doubleValue();
            double twist = Math.clamp((t - .18) / .43, 0, 1);
            double reveal = Math.clamp((t - .45) / .55, 0, 1);
            art.style(.92 + .08 * t, true, reveal * .9, twist);
        });
        var effect = new Timeline(new KeyFrame(Duration.ZERO, new KeyValue(amount, 0)),
                new KeyFrame(Duration.millis(1770), new KeyValue(amount, 1, Interpolator.EASE_BOTH)));
        effect.setOnFinished(event -> showLetter(true));
        motion.add(effect);
        effect.play();
    }

    private void showLetter(boolean animated) {
        motion.forEach(Animation::stop);
        motion.clear();
        stage.setOnMouseClicked(null);
        var lines = new ArrayList<Label>();
        var metadata = Ui.row(8, Ui.label("胶囊已开启", "warm", "small"), Ui.flex(), Ui.label(current.code(), "mono", "dim"));
        var body = Ui.column(13, metadata, Ui.wrap(current.title(), "heading"),
                Ui.wrap("来自 " + current.author() + " · 封存于 " + Capsule.date(current.createdAt()), "small"));
        body.getStyleClass().add("letter");
        body.setMinWidth(0);
        var content = current.content();
        for (String paragraph : (content == null ? "" : content).split("\n", -1)) {
            var line = Ui.wrap(paragraph.isBlank() ? " " : paragraph, "letter-copy");
            body.getChildren().add(line);
            lines.add(line);
        }
        body.getChildren().add(Ui.wrap("时间已经走过 " + current.sleepSpan() + "\n" + Capsule.date(current.createdAt())
                + "  →  " + Capsule.date(current.openAt()) + "\n—— " + current.author(), "small"));
        stage.getStyleClass().remove("stage");
        stage.getChildren().setAll(body);
        if (!animated) return;
        if (app.reduced()) {
            var fade = new FadeTransition(Duration.millis(180), body);
            fade.setFromValue(0);
            fade.setToValue(1);
            fade.play();
            return;
        }
        var clip = new Rectangle();
        var amount = new SimpleDoubleProperty(0.02);
        clip.widthProperty().bind(body.widthProperty());
        clip.heightProperty().bind(body.heightProperty().multiply(amount));
        clip.yProperty().bind(body.heightProperty().subtract(clip.heightProperty()).divide(2));
        body.setClip(clip);
        var spread = new Timeline(new KeyFrame(Duration.millis(570), new KeyValue(amount, 1, Interpolator.EASE_BOTH)));
        spread.setOnFinished(event -> body.setClip(null));
        motion.add(spread);
        spread.play();
        for (int i = 0; i < lines.size(); i++) {
            var line = lines.get(i);
            line.setOpacity(0);
            var fade = new FadeTransition(Duration.millis(245), line);
            fade.setDelay(Duration.millis(270 + Math.min(i, 8) * 55L));
            fade.setToValue(1);
            motion.add(fade);
            fade.play();
        }
        stage.setOnMouseClicked(event -> showLetter(false));
        var unlock = new javafx.animation.PauseTransition(Duration.millis(970));
        unlock.setOnFinished(event -> stage.setOnMouseClicked(null));
        motion.add(unlock);
        unlock.play();
    }

    private void stopTicker() { if (ticker != null) ticker.stop(); }

    void dispose() {
        stopTicker();
        motion.forEach(Animation::stop);
        motion.clear();
    }
}
