package pro.hellotime.rotation;

import javafx.animation.Interpolator;
import javafx.animation.KeyFrame;
import javafx.animation.KeyValue;
import javafx.animation.Timeline;
import javafx.beans.property.DoubleProperty;
import javafx.beans.property.ObjectProperty;
import javafx.beans.property.SimpleDoubleProperty;
import javafx.beans.property.SimpleObjectProperty;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.AccessibleAttribute;
import javafx.scene.AccessibleRole;
import javafx.scene.canvas.Canvas;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.control.Spinner;
import javafx.scene.control.SpinnerValueFactory;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.scene.paint.Color;
import javafx.scene.shape.Polygon;
import javafx.scene.text.Font;
import javafx.scene.text.TextAlignment;
import javafx.stage.Popup;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.YearMonth;
import java.time.ZonedDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;

final class TimeDial extends VBox {
    private static final String[] MARKS = {"1 分钟", "1 小时", "1 天", "1 周", "1 月", "半年", "1 年", "3 年", "5 年", "10 年"};
    private static final int LAST = MARKS.length - 1;
    private final ObjectProperty<Instant> value = new SimpleObjectProperty<>();
    private final DoubleProperty position = new SimpleDoubleProperty();
    private final Label delay = Ui.label("", "section", "cold");
    private final Label exact = Ui.wrap("", "small");
    private final Label hub = Ui.label("", "dial-hub");
    private final Canvas ticks = new Canvas(256, 256);
    private final Canvas face = new Canvas(256, 256);
    private final boolean reduced;
    private final App app;
    private double previousAngle;
    private double dragPosition;
    private Timeline turn;
    private Popup calendar;

    TimeDial(App app, Instant initial) {
        super(9);
        this.app = app;
        reduced = app.reduced();
        getStyleClass().add("card");
        setPadding(new Insets(17));
        var knob = new Knob();
        knob.getStyleClass().add("dial");
        knob.setAccessibleRole(AccessibleRole.SLIDER);
        knob.setAccessibleText("开启时间");
        knob.setFocusTraversable(true);
        knob.setMinSize(256, 256);
        knob.setPrefSize(256, 256);
        knob.setMaxSize(256, 256);
        var rim = new Region();
        rim.getStyleClass().add("dial-rim");
        rim.setMaxSize(225, 225);
        hub.setMinSize(72, 72);
        hub.setMaxSize(72, 72);
        hub.setAlignment(Pos.CENTER);
        var pointer = new Polygon(0, 0, 14, 0, 7, 12);
        pointer.getStyleClass().add("dial-pointer");
        StackPane.setAlignment(pointer, Pos.TOP_CENTER);
        StackPane.setMargin(pointer, new Insets(7, 0, 0, 0));
        knob.getChildren().addAll(rim, face, ticks, hub, pointer);
        var dialRow = new StackPane(knob);
        var fine = new Button("微调日期时间 ▾");
        fine.setOnAction(event -> openCalendar(fine));
        var readout = Ui.column(5, delay, exact, fine);
        readout.setAlignment(Pos.CENTER);
        exact.setAlignment(Pos.CENTER);
        var presets = Ui.flow(6);
        var names = List.of("1 分钟后", "明早 9 点", "一周后", "一个月后", "一年后", "五年后", "十年后");
        for (int i = 0; i < names.size(); i++) {
            int preset = i;
            presets.getChildren().add(Ui.button(names.get(i), () -> preset(preset)));
        }
        presets.setAlignment(Pos.CENTER);
        getChildren().addAll(Ui.label("选一个开启的时刻", "subhead"),
                Ui.wrap("转动旋钮，为这封信选一个到达的时刻。", "small"), dialRow,
                readout, presets, Ui.label("最早 1 分钟后 · 最晚 10 年内", "dim"));
        knob.setOnMousePressed(event -> {
            knob.requestFocus();
            previousAngle = angle(event.getX(), event.getY());
            dragPosition = position.get();
        });
        knob.setOnMouseDragged(event -> {
            double angle = angle(event.getX(), event.getY());
            double delta = ((angle - previousAngle + 540) % 360) - 180;
            previousAngle = angle;
            dragPosition = Math.clamp(dragPosition + delta / 300, 0, 1);
            setPosition(dragPosition);
        });
        knob.setOnScroll(event -> {
            setPosition(position.get() + Math.signum(event.getDeltaY()) / 160);
            event.consume();
        });
        knob.setOnKeyPressed(event -> {
            double p = position.get();
            switch (event.getCode()) {
                case RIGHT, UP -> setPosition(p + .008);
                case LEFT, DOWN -> setPosition(p - .008);
                case PAGE_UP -> setPosition(Math.min(1, (Math.floor(p * LAST + .001) + 1) / LAST));
                case PAGE_DOWN -> setPosition(Math.max(0, (Math.ceil(p * LAST - .001) - 1) / LAST));
                case HOME -> setPosition(0);
                case END -> setPosition(1);
                default -> { return; }
            }
            event.consume();
        });
        position.addListener(ignored -> drawTicks());
        javafx.beans.InvalidationListener themeChanged = ignored -> { drawFace(); drawTicks(); };
        sceneProperty().addListener((obs, old, scene) -> {
            if (old != null) app.darkProperty().removeListener(themeChanged);
            if (scene == null && calendar != null) calendar.hide();
            if (scene != null) {
                app.darkProperty().addListener(themeChanged);
                drawFace();
                drawTicks();
            }
        });
        set(initial, false);
    }

    ObjectProperty<Instant> valueProperty() { return value; }
    Instant get() { return value.get(); }

    void set(Instant target, boolean animate) {
        Instant now = Instant.now();
        value.set(clamp(now, target));
        long seconds = Duration.between(now, get()).toSeconds();
        double p = positionFor(now, seconds);
        delay.setText("沉睡 " + Capsule.span(seconds) + " 后开启");
        exact.setText(Capsule.full(get()));
        if (turn != null) turn.stop();
        if (animate && !reduced) {
            turn = new Timeline(new KeyFrame(javafx.util.Duration.millis(330),
                    new KeyValue(position, p, Interpolator.SPLINE(.2, .7, .2, 1))));
            turn.play();
        } else position.set(p);
        drawTicks();
    }

    static Instant initial() {
        return ZonedDateTime.now(Capsule.LOCAL).plusYears(1).with(LocalTime.of(9, 0)).toInstant();
    }

    static Instant clamp(Instant base, Instant target) {
        Instant first = base.plusSeconds(68);
        Instant last = Capsule.upperBound(base).minusSeconds(90);
        return target.isBefore(first) ? first : target.isAfter(last) ? last : target;
    }

    private void preset(int index) {
        var now = ZonedDateTime.now(Capsule.LOCAL);
        Instant base = now.toInstant();
        Instant target = switch (index) {
            case 0 -> base.plusSeconds(70);
            case 1 -> now.plusDays(1).with(LocalTime.of(9, 0)).toInstant();
            case 2 -> now.plusWeeks(1).toInstant();
            case 3 -> now.plusMonths(1).toInstant();
            case 4 -> now.plusYears(1).toInstant();
            case 5 -> now.plusYears(5).toInstant();
            default -> Capsule.upperBound(base);
        };
        set(target, true);
    }

    private void setPosition(double p) {
        p = Math.clamp(p, 0, 1);
        int closest = (int)Math.round(p * LAST);
        if (Math.abs(p - (double)closest / LAST) < .006) p = (double)closest / LAST;
        Instant now = Instant.now();
        double scaled = p * LAST;
        int section = Math.min(LAST - 1, (int)scaled);
        long[] anchors = anchors(now);
        double time = Math.exp(Math.log(anchors[section]) + (scaled - section) * Math.log((double)anchors[section + 1] / anchors[section]));
        Instant wanted = now.plusSeconds(Math.round(time));
        if (time > 3600 && p < .999) wanted = wanted.plusSeconds(30).truncatedTo(ChronoUnit.MINUTES);
        set(wanted, false);
    }

    private static long[] anchors(Instant now) {
        var date = now.atZone(java.time.ZoneOffset.UTC);
        return new long[]{68, 3600, 86400, 604800, 2592000, 15724800,
                date.plusYears(1).toEpochSecond() - now.getEpochSecond(),
                date.plusYears(3).toEpochSecond() - now.getEpochSecond(),
                date.plusYears(5).toEpochSecond() - now.getEpochSecond(),
                Capsule.upperBound(now).minusSeconds(90).getEpochSecond() - now.getEpochSecond()};
    }

    private static double positionFor(Instant now, long seconds) {
        long[] values = anchors(now);
        for (int i = 0; i < LAST; i++) {
            if (seconds <= values[i + 1]) {
                double weight = Math.log((double)Math.max(values[0], seconds) / values[i])
                        / Math.log((double)values[i + 1] / values[i]);
                return Math.clamp((i + weight) / LAST, 0, 1);
            }
        }
        return 1;
    }

    private static double angle(double x, double y) { return Math.toDegrees(Math.atan2(y - 128, x - 128)); }

    private void drawFace() {
        var g = face.getGraphicsContext2D();
        g.clearRect(0, 0, 256, 256);
        for (int i = 0; i < 150; i++) {
            double a = i * Math.TAU / 150;
            g.setStroke(i % 2 == 0 ? Color.rgb(225, 238, 250, .33) : Color.rgb(14, 25, 37, .36));
            g.strokeLine(128 + 105 * Math.cos(a), 128 + 105 * Math.sin(a),
                    128 + 111 * Math.cos(a), 128 + 111 * Math.sin(a));
        }
        g.setStroke(Color.rgb(210, 226, 241, .34));
        g.strokeOval(28, 28, 200, 200);
        g.setStroke(Color.rgb(30, 46, 63, .34));
        g.strokeOval(55, 55, 146, 146);
    }

    private void drawTicks() {
        var g = ticks.getGraphicsContext2D();
        g.clearRect(0, 0, 256, 256);
        var ink = app.isDark() ? Color.web("#edf4fc") : Color.web("#243448");
        for (int i = 0; i <= 54; i++) {
            boolean major = i % 6 == 0;
            double angle = Math.toRadians(-90 + i * 300.0 / 54 - position.get() * 300);
            double inner = major ? 85 : 91;
            double x = Math.cos(angle), y = Math.sin(angle);
            g.setStroke(major ? ink : ink.deriveColor(0, 1, 1, .54));
            g.setLineWidth(major ? 1.55 : .75);
            g.strokeLine(128 + inner * x, 128 + inner * y, 128 + 97 * x, 128 + 97 * y);
            if (major) {
                g.setFont(Font.font("System", 10));
                g.setFill(ink);
                g.setTextAlign(TextAlignment.CENTER);
                g.fillText(MARKS[i / 6], 128 + 69 * x, 132 + 69 * y);
            }
        }
        hub.setText(MARKS[(int)Math.round(position.get() * LAST)]);
    }

    private void openCalendar(Button anchor) {
        if (calendar != null && calendar.isShowing()) { calendar.hide(); return; }
        calendar = new Popup();
        calendar.setAutoHide(true);
        calendar.setHideOnEscape(true);
        var view = new SimpleObjectProperty<>(YearMonth.from(get().atZone(Capsule.LOCAL)));
        var days = new GridPane();
        days.setHgap(2);
        days.setVgap(2);
        var month = Ui.label("", "subhead");
        var previous = Ui.button("‹", () -> view.set(view.get().minusMonths(1)), "ghost");
        var next = Ui.button("›", () -> view.set(view.get().plusMonths(1)), "ghost");
        var left = get().atZone(Capsule.LOCAL);
        var hour = new Spinner<>(new SpinnerValueFactory.IntegerSpinnerValueFactory(0, 23, left.getHour()));
        var minute = new Spinner<>(new SpinnerValueFactory.IntegerSpinnerValueFactory(0, 59, left.getMinute()));
        hour.setPrefWidth(78);
        minute.setPrefWidth(78);
        hour.setAccessibleText("小时");
        minute.setAccessibleText("分钟");
        Runnable repaint = () -> {
            days.getChildren().clear();
            YearMonth shown = view.get();
            YearMonth min = YearMonth.now(Capsule.LOCAL);
            YearMonth max = YearMonth.from(Capsule.upperBound(Instant.now()).atZone(Capsule.LOCAL));
            previous.setDisable(!shown.isAfter(min));
            next.setDisable(!shown.isBefore(max));
            month.setText(shown.getYear() + " 年 " + shown.getMonthValue() + " 月");
            var week = List.of("一", "二", "三", "四", "五", "六", "日");
            for (int i = 0; i < 7; i++) {
                var label = Ui.label(week.get(i), "dim");
                GridPane.setHalignment(label, javafx.geometry.HPos.CENTER);
                days.add(label, i, 0);
            }
            int offset = shown.atDay(1).getDayOfWeek().getValue() - 1;
            for (int i = 1; i <= shown.lengthOfMonth(); i++) {
                LocalDate date = shown.atDay(i);
                boolean selected = date.equals(get().atZone(Capsule.LOCAL).toLocalDate());
                var cell = Ui.button(Integer.toString(i), () -> set(date.atTime(hour.getValue(), minute.getValue())
                        .atZone(Capsule.LOCAL).toInstant(), true), selected ? "primary" : "ghost");
                cell.setPadding(new Insets(4, 5, 4, 5));
                cell.setPrefWidth(39);
                cell.setDisable(date.isBefore(LocalDate.now(Capsule.LOCAL)) ||
                        date.isAfter(Capsule.upperBound(Instant.now()).atZone(Capsule.LOCAL).toLocalDate()));
                days.add(cell, (i + offset - 1) % 7, 1 + (i + offset - 1) / 7);
            }
        };
        view.addListener(ignored -> repaint.run());
        javafx.beans.value.ChangeListener<Instant> repaintOnChange = (obs, old, changed) -> repaint.run();
        value.addListener(repaintOnChange);
        calendar.setOnHidden(event -> value.removeListener(repaintOnChange));
        javafx.beans.value.ChangeListener<Integer> changeTime = (obs, old, changed) ->
                set(get().atZone(Capsule.LOCAL).toLocalDate().atTime(hour.getValue(), minute.getValue())
                        .atZone(Capsule.LOCAL).toInstant(), true);
        hour.valueProperty().addListener(changeTime);
        minute.valueProperty().addListener(changeTime);
        repaint.run();
        var panel = Ui.card(9, 12, Ui.row(6, previous, Ui.flex(), month, Ui.flex(), next), days,
                Ui.row(6, hour, Ui.label(":"), minute, Ui.flex(), Ui.button("就这一刻", () -> calendar.hide(), "primary")));
        panel.getStyleClass().add("dialog-pane");
        app.applyTheme(panel.getStylesheets());
        calendar.getContent().add(panel);
        var position = anchor.localToScreen(anchor.getBoundsInLocal());
        calendar.show(anchor, position.getMinX() - 55, position.getMaxY() + 6);
    }

    private final class Knob extends StackPane {
        @Override public Object queryAccessibleAttribute(AccessibleAttribute attribute, Object... parameters) {
            return switch (attribute) {
                case VALUE -> position.get() * 100;
                case MIN_VALUE -> 0.0;
                case MAX_VALUE -> 100.0;
                case TEXT -> get() == null ? "开启时间" : Capsule.full(get());
                default -> super.queryAccessibleAttribute(attribute, parameters);
            };
        }
    }
}
