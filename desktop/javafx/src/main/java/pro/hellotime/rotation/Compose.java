package pro.hellotime.rotation;

import javafx.animation.Animation;
import javafx.animation.FadeTransition;
import javafx.animation.Interpolator;
import javafx.animation.KeyFrame;
import javafx.animation.KeyValue;
import javafx.animation.Timeline;
import javafx.beans.property.SimpleDoubleProperty;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Node;
import javafx.scene.control.Button;
import javafx.scene.control.CheckBox;
import javafx.scene.control.Label;
import javafx.scene.control.TextArea;
import javafx.scene.control.TextField;
import javafx.scene.layout.HBox;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.util.Duration;

import java.time.Instant;
import java.util.Map;

final class Compose {
    private final App app;
    private final int scope;
    private final TextField title = new TextField();
    private final TextArea content = new TextArea();
    private final Label count = Ui.label("0 / 5000", "mono", "dim");
    private final Label error = Ui.wrap("", "error");
    private final Button ai = Ui.button("✦ AI 代笔", this::suggest);
    private final Label aiNote = Ui.wrap("标题留空时，AI 会顺便起个标题", "dim");
    private final CheckBox publish = new CheckBox("发布到胶囊广场");
    private final VBox topics = Ui.column(7);
    private final TimeDial dial;
    private final Button seal = Ui.button("封存胶囊", this::submit, "primary", "large");
    private int suggestion;
    private boolean writing;
    private boolean sealed;
    private Timeline type;
    private Animation sealMotion;

    Compose(App app, int scope) {
        this.app = app;
        this.scope = scope;
        dial = new TimeDial(app, TimeDial.initial());
    }

    Node build() {
        title.setId("create-title");
        content.setId("create-content");
        title.setPromptText("给这枚胶囊起个名字");
        content.setPromptText("在这里写下想交给未来的话。\n可以是此刻的天气、正在读的书、一个小小的约定，\n或者只是一句：嘿，你还好吗？");
        title.getStyleClass().add("foil-title");
        content.getStyleClass().add("foil-body");
        content.setWrapText(true);
        content.setPrefRowCount(9);
        Ui.limit(title, 60);
        Ui.limit(content, 5000);
        title.textProperty().addListener(ignored -> changed());
        content.textProperty().addListener(ignored -> {
            count.setText(Ui.length(content.getText()) + " / 5000");
            changed();
        });
        dial.valueProperty().addListener(ignored -> changed());
        var sheet = Ui.column(8, title, content, Ui.row(5, Ui.flex(), count));
        sheet.getStyleClass().add("foil");
        var form = Ui.column(11, sheet, Ui.flow(7, ai, aiNote), topics);
        form.setMinWidth(0);
        publish.setSelected(true);
        var publicNote = Ui.wrap("标题与昵称公开展示，内容到时间才可见", "dim");
        publish.selectedProperty().addListener((obs, old, showing) ->
                publicNote.setText(showing ? "标题与昵称公开展示，内容到时间才可见" : "只有持有胶囊码的人能找到它。"));
        seal.setId("create-submit");
        seal.setMaxWidth(Double.MAX_VALUE);
        error.visibleProperty().bind(error.textProperty().isNotEmpty());
        error.managedProperty().bind(error.visibleProperty());
        var options = Ui.column(12, dial, Ui.card(4, 12, publish, publicNote), seal, error,
                Ui.wrap("• 封存后会得到 8 位胶囊码。\n• 开启时间到来前，正文对所有人不可见。\n• 封存后无法修改内容或开启时间，可以在「我创建的」里删除。", "dim"));
        options.setMinWidth(0);
        recommendations(false);
        return Ui.page(1120, Ui.label("写一枚胶囊", "heading"),
                Ui.wrap("写给未来的自己，或者某个还没出现的人。合上之后，在开启时间到来之前，没有任何人能读到它。", "lede"),
                Ui.split(form, options, 700, .55));
    }

    private void changed() {
        if (writing) return;
        if (ai.isDisabled() || type != null) {
            suggestion++;
            resetAI();
            aiNote.setText("已保留你的修改");
        }
        error.setText("");
    }

    private void resetAI() {
        if (type != null) type.stop();
        type = null;
        ai.setText("✦ AI 代笔");
        ai.setDisable(false);
    }

    private void recommendations(boolean replace) {
        if (replace) topics.setDisable(true);
        app.load(scope, app.api.anonymous("GET", "/capsule-recommendations?count=3&locale=zh-CN", null), data -> {
            topics.setDisable(false);
            var items = data.path("items");
            if (items.isEmpty()) { topics.getChildren().clear(); return; }
            var entries = Ui.column(0);
            items.forEach(item -> {
                var text = item.path("title").asText();
                var hint = item.path("hint").asText() + " · " + item.path("openInDays").asInt() + " 天后";
                var itemButton = Ui.button("", () -> {
                    title.setText(text);
                    suggest();
                }, "ghost", "list-row");
                itemButton.setAccessibleText(text + "，" + hint);
                itemButton.setMaxSize(Double.MAX_VALUE, Double.MAX_VALUE);
                var copy = Ui.column(2, Ui.wrap(text, "subhead"), Ui.wrap(hint, "dim"));
                copy.setPadding(new Insets(8, 11, 8, 11));
                copy.setMouseTransparent(true);
                // 由文字自身按可用宽度计算换行高度，按钮铺满整行。
                entries.getChildren().add(new StackPane(itemButton, copy));
            });
            topics.getChildren().setAll(Ui.row(5, Ui.label("没有头绪？试试这些", "subhead"), Ui.flex(),
                    Ui.button("换一批", () -> recommendations(true), "ghost")), Ui.card(0, 3, entries));
        }, ignored -> topics.setDisable(false));
    }

    private void suggest() {
        if (sealed || seal.isDisabled()) return;
        int token = ++suggestion;
        ai.setText("代笔中…");
        ai.setDisable(true);
        var inputTitle = title.getText().strip();
        app.load(scope, app.api.anonymous("POST", "/capsule-suggestion", Map.of("title", inputTitle, "locale", "zh-CN")),
                data -> {
                    if (suggestion != token) return;
                    writing = true;
                    if (inputTitle.isBlank() && data.path("title").isTextual()) title.setText(data.path("title").asText());
                    if (data.path("openAt").isTextual()) dial.set(Instant.parse(data.path("openAt").asText()), true);
                    String text = data.path("content").asText();
                    String source = data.path("generatedBy").asText();
                    aiNote.setText("建议 " + data.path("openInDays").asInt() + " 天后开启 · " + source);
                    if (app.reduced() || text.isEmpty()) {
                        content.setText(text);
                        resetAI();
                    } else typeText(text);
                    writing = false;
                }, failure -> {
                    if (suggestion != token) return;
                    resetAI();
                    aiNote.setText(Api.message(failure));
                });
    }

    private void typeText(String text) {
        int points = Ui.length(text);
        int step = Math.max(2, points / 74);
        int[] offset = {0};
        content.clear();
        type = new Timeline(new KeyFrame(Duration.millis(22), event -> {
            int end = text.offsetByCodePoints(offset[0], Math.min(step, text.codePointCount(offset[0], text.length())));
            writing = true;
            content.appendText(text.substring(offset[0], end));
            writing = false;
            offset[0] = end;
            if (end == text.length()) resetAI();
        }));
        type.setCycleCount(Timeline.INDEFINITE);
        type.play();
    }

    boolean hasDraft() { return !sealed && (!title.getText().isBlank() || !content.getText().isBlank()); }

    private void submit() {
        if (sealed || seal.isDisabled()) return;
        String heading = title.getText().strip();
        String letter = content.getText().strip();
        Instant now = Instant.now();
        if (heading.isBlank()) { error.setText("请给这枚胶囊起个名字"); title.requestFocus(); return; }
        if (letter.isBlank()) { error.setText("请先写下想交给未来的话"); content.requestFocus(); return; }
        if (!dial.get().isAfter(now.plusSeconds(60)) || dial.get().isAfter(Capsule.upperBound(now))) {
            error.setText("开启时间必须在 1 分钟后、10 个日历年内，请重新选择。");
            return;
        }
        suggestion++;
        resetAI();
        seal.setDisable(true);
        seal.setText("正在封存…");
        title.setDisable(true);
        content.setDisable(true);
        dial.setDisable(true);
        publish.setDisable(true);
        error.setText("");
        app.load(scope, app.api.change("POST", "/capsules", Map.of("title", heading, "content", letter,
                "openAt", dial.get().toString(), "inPlaza", publish.isSelected())), detail -> {
            sealed = true;
            app.receipt = Capsule.read(detail);
            app.desktop.refreshUpcoming();
            playSeal(app.receipt);
        }, failure -> {
            error.setText(Api.message(failure));
            seal.setDisable(false);
            seal.setText("封存胶囊");
            title.setDisable(false);
            content.setDisable(false);
            dial.setDisable(false);
            publish.setDisable(false);
        });
    }

    private void playSeal(Capsule capsule) {
        var curtain = new StackPane();
        curtain.getStyleClass().add("scrim");
        app.overlays.getChildren().add(curtain);
        if (app.reduced()) {
            showReceipt(curtain, capsule);
            return;
        }
        var art = new CapsuleArt(248, false, false);
        art.lockPose(-17);
        var roll = Ui.label("写给未来", "plate");
        var copy = Ui.label("把信封进时间", "section");
        var box = Ui.card(7, 18, copy, new StackPane(art, roll));
        box.getStyleClass().add("receipt");
        box.setAlignment(Pos.CENTER);
        box.setMaxWidth(445);
        box.setMaxHeight(Region.USE_PREF_SIZE);
        curtain.getChildren().add(box);
        var elapsed = new SimpleDoubleProperty(0);
        elapsed.addListener((obs, old, value) -> {
            double time = value.doubleValue();
            double close = Math.clamp((time - .37) / .49, 0, 1);
            double fold = Math.clamp(time / .48, 0, 1);
            roll.setOpacity(1 - fold);
            roll.setScaleY(1 - fold * .91);
            roll.setTranslateY(-71 + fold * 71);
            art.style(close, close > .86, (1 - close) * .82, 1 - close);
            copy.setText(time < .38 ? "把信封进时间" : time < .83 ? "正在旋紧胶囊" : "胶囊已封存");
        });
        Runnable complete = () -> showReceipt(curtain, capsule);
        curtain.setOnMouseClicked(event -> complete.run());
        var timeline = new Timeline(new KeyFrame(Duration.ZERO, new KeyValue(elapsed, .001)),
                new KeyFrame(Duration.millis(2070), new KeyValue(elapsed, 1, Interpolator.EASE_BOTH)));
        timeline.setOnFinished(event -> complete.run());
        sealMotion = timeline;
        timeline.play();
    }

    private void showReceipt(StackPane curtain, Capsule capsule) {
        if (sealMotion != null) sealMotion.stop();
        curtain.setOnMouseClicked(null);
        var plate = Ui.row(5);
        plate.setAlignment(Pos.CENTER);
        var display = Ui.column(11, Ui.label("胶囊已封存", "heading"), Ui.label("胶囊码", "dim"), plate,
                Ui.card(6, 13, Ui.wrap("开启时间  " + Capsule.full(capsule.openAt())),
                        Ui.wrap("沉睡时长  " + capsule.sleepSpan(), "small")),
                Ui.wrap(capsule.inPlaza() ? "已发布到胶囊广场。" : "仅凭胶囊码可见。", "small"),
                Ui.flow(7, Ui.button("复制胶囊码", () -> app.copy(capsule.code())),
                        Ui.button("再写一枚", () -> app.go(App.Page.CREATE)),
                        Ui.button("查看胶囊", () -> app.open(capsule.code(), false, capsule), "primary")));
        display.setId("sealed-receipt");
        display.getStyleClass().add("receipt");
        display.setAlignment(Pos.CENTER);
        display.setMaxSize(458, Region.USE_PREF_SIZE);
        for (int i = 0; i < capsule.code().length(); i++) {
            var digit = Ui.label(capsule.code().substring(i, i + 1), "plate");
            plate.getChildren().add(digit);
            if (!app.reduced()) {
                digit.setOpacity(.18);
                var illuminate = new FadeTransition(Duration.millis(225), digit);
                illuminate.setToValue(1);
                illuminate.setDelay(Duration.millis(57L * i));
                illuminate.play();
            }
        }
        curtain.getChildren().setAll(display);
    }

    void dispose() {
        if (type != null) type.stop();
        if (sealMotion != null) sealMotion.stop();
    }
}
