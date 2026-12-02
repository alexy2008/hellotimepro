package pro.hellotime.rotation;

import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Group;
import javafx.scene.Node;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.control.TextFormatter;
import javafx.scene.control.TextInputControl;
import javafx.scene.image.Image;
import javafx.scene.image.ImageView;
import javafx.scene.layout.ColumnConstraints;
import javafx.scene.layout.FlowPane;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.HBox;
import javafx.scene.layout.Pane;
import javafx.scene.layout.Priority;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;
import javafx.scene.paint.Color;
import javafx.scene.shape.Circle;
import javafx.scene.shape.SVGPath;

import org.w3c.dom.Element;

import javax.xml.parsers.DocumentBuilderFactory;
import java.util.HashMap;
import java.util.Map;

final class Ui {
    static final Image ICON = new Image(Ui.class.getResourceAsStream("/branding/icon.png"));
    private record AvatarMark(String path, boolean fill, boolean stroke, double[] dash) {}
    private static final Map<String, AvatarMark[]> AVATAR_PATHS = new HashMap<>();

    static final String HOME = "M3 10L12 3l9 7v10H3z M9 20v-6h6v6";
    static final String PLAZA = "M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M14 14h6v6h-6z";
    static final String PEN = "M5 19l4-.8 10-10-3.2-3.2-10 10z M13.8 7l3.2 3.2";
    static final String KEY = "M11 12a4.5 4.5 0 1 1-9 0 4.5 4.5 0 0 1 9 0z M11 12h10m-3 0v4m3-4v2";
    static final String PILL = "M6 18a5 5 0 0 1 0-7l5-5a5 5 0 0 1 7 7l-5 5a5 5 0 0 1-7 0z M8.5 8.5l7 7";
    static final String HEART = "M12 20s-9-5.4-9-10.5A4.5 4.5 0 0 1 12 8a4.5 4.5 0 0 1 9 1.5C21 14.6 12 20 12 20z";
    static final String USER = "M15.5 8a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0z M5 20v-2a7 5 0 0 1 14 0v2";
    static final String INFO = "M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0z M12 11v5m0-8v.1";
    static final String MOON = "M20 15A8.5 8.5 0 0 1 9 4a8.5 8.5 0 1 0 11 11z";
    static final String PANEL = "M3 5h18v14H3z M9 5v14 M5 9h2m-2 3h2m-2 3h2";
    static final String ARROW = "M20 12H4m6-6-6 6 6 6";
    static final String SAVE = "M4 14v6h16v-6 M12 3v12m-4-4 4 4 4-4";

    private Ui() {}

    static Label label(String text, String... styles) {
        var label = new Label(text);
        label.getStyleClass().addAll(styles);
        return label;
    }

    static Label wrap(String text, String... styles) {
        var label = label(text, styles);
        label.setWrapText(true);
        label.setMinHeight(Region.USE_PREF_SIZE);
        return label;
    }

    static Button button(String text, Runnable action, String... styles) {
        var button = new Button(text);
        button.getStyleClass().addAll(styles);
        button.setOnAction(event -> action.run());
        return button;
    }

    static Button iconButton(String path, String title, Runnable action) {
        var button = button("", action, "ghost", "icon-button");
        button.setGraphic(icon(path));
        button.setTooltip(new javafx.scene.control.Tooltip(title));
        button.setAccessibleText(title);
        return button;
    }

    static Node icon(String path) {
        var glyph = new SVGPath();
        glyph.setContent(path);
        glyph.getStyleClass().add("glyph");
        var group = new Group(glyph);
        group.setScaleX(.9);
        group.setScaleY(.9);
        var frame = new StackPane(group);
        frame.setMinSize(21, 21);
        frame.setPrefSize(21, 21);
        frame.setMaxSize(21, 21);
        return frame;
    }

    static Node dot(boolean online) {
        var dot = new Circle(4);
        dot.getStyleClass().add(online ? "dot" : "offline");
        if (!online) dot.getStyleClass().add("dot");
        return dot;
    }

    static ImageView logo(int size) {
        var logo = new ImageView(ICON);
        logo.setFitWidth(size);
        logo.setFitHeight(size);
        return logo;
    }

    static Node avatar(String id, int size) {
        String safe = id.matches("[a-z-]+") ? id : "glyph";
        var back = new Circle(size / 2.0, Color.web(switch (safe) {
            case "neo" -> "#4a7c59";
            case "specter" -> "#56677b";
            case "pulse" -> "#b24a5c";
            case "circuit" -> "#3b7c76";
            case "nova" -> "#9c6b22";
            case "oracle" -> "#444f92";
            case "drift" -> "#66757f";
            case "echo" -> "#a3613a";
            case "void" -> "#3a4149";
            default -> "#2f607f";
        }));
        var drawings = new Group();
        for (AvatarMark value : AVATAR_PATHS.computeIfAbsent(safe, Ui::readAvatar)) {
            var path = new SVGPath();
            path.setContent(value.path());
            path.setFill(value.fill() ? Color.WHITE : Color.TRANSPARENT);
            path.setStroke(value.stroke() ? Color.WHITE : Color.TRANSPARENT);
            for (double dash : value.dash()) path.getStrokeDashArray().add(dash);
            path.setStrokeWidth(1.65);
            path.setStrokeLineCap(javafx.scene.shape.StrokeLineCap.ROUND);
            path.setStrokeLineJoin(javafx.scene.shape.StrokeLineJoin.ROUND);
            drawings.getChildren().add(path);
        }
        double scale = size * .69 / 24;
        drawings.setScaleX(scale);
        drawings.setScaleY(scale);
        var visual = new StackPane(back, drawings);
        visual.setMinSize(size, size);
        visual.setPrefSize(size, size);
        visual.setMaxSize(size, size);
        return visual;
    }

    private static AvatarMark[] readAvatar(String id) {
        var fallback = new AvatarMark[]{new AvatarMark(INFO, false, true, new double[0])};
        try (var input = Ui.class.getResourceAsStream("/avatars/" + id + ".svg")) {
            if (input == null) return fallback;
            var factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            var elements = factory.newDocumentBuilder().parse(input).getDocumentElement().getChildNodes();
            var marks = new java.util.ArrayList<AvatarMark>();
            for (int i = 0; i < elements.getLength(); i++) {
                if (!(elements.item(i) instanceof Element element)) continue;
                String data = switch (element.getTagName()) {
                    case "path" -> element.getAttribute("d");
                    case "circle" -> circlePath(element);
                    case "rect" -> rectanglePath(element);
                    default -> "";
                };
                if (data.isBlank()) continue;
                String dash = element.getAttribute("stroke-dasharray").strip();
                double[] pattern = dash.isEmpty() ? new double[0] : java.util.Arrays.stream(dash.split("[ ,]+"))
                        .mapToDouble(Double::parseDouble).toArray();
                marks.add(new AvatarMark(data, "currentColor".equals(element.getAttribute("fill")),
                        !"none".equals(element.getAttribute("stroke")), pattern));
            }
            return marks.isEmpty() ? fallback : marks.toArray(AvatarMark[]::new);
        } catch (Exception error) {
            return fallback;
        }
    }

    private static String circlePath(Element element) {
        double x = Double.parseDouble(element.getAttribute("cx"));
        double y = Double.parseDouble(element.getAttribute("cy"));
        double r = Double.parseDouble(element.getAttribute("r"));
        return "M " + (x - r) + " " + y + " a " + r + " " + r + " 0 1 1 " + (2*r)
                + " 0 a " + r + " " + r + " 0 1 1 " + (-2*r) + " 0 z";
    }

    private static String rectanglePath(Element element) {
        double x = Double.parseDouble(element.getAttribute("x")), y = Double.parseDouble(element.getAttribute("y"));
        double w = Double.parseDouble(element.getAttribute("width")), h = Double.parseDouble(element.getAttribute("height"));
        double r = element.hasAttribute("rx") ? Double.parseDouble(element.getAttribute("rx")) : 0;
        return "M " + (x + r) + " " + y + " H " + (x + w - r) + " Q " + (x + w) + " " + y + " " + (x + w) + " " + (y + r)
                + " V " + (y + h - r) + " Q " + (x + w) + " " + (y + h) + " " + (x + w - r) + " " + (y + h)
                + " H " + (x + r) + " Q " + x + " " + (y + h) + " " + x + " " + (y + h - r)
                + " V " + (y + r) + " Q " + x + " " + y + " " + (x + r) + " " + y + " z";
    }

    static HBox row(double gap, Node... children) {
        var row = new HBox(gap, children);
        row.setAlignment(Pos.CENTER_LEFT);
        return row;
    }

    static VBox column(double gap, Node... children) {
        var column = new VBox(gap, children);
        column.setFillWidth(true);
        return column;
    }

    static VBox card(double gap, int pad, Node... children) {
        var box = column(gap, children);
        box.getStyleClass().add("card");
        box.setPadding(new Insets(pad));
        return box;
    }

    static VBox page(double max, Node... children) {
        var page = column(17, children);
        page.setPadding(new Insets(22, 28, 35, 28));
        page.setMaxWidth(max);
        return page;
    }

    static FlowPane flow(double gap, Node... children) {
        var pane = new FlowPane(gap, gap, children);
        pane.setAlignment(Pos.CENTER_LEFT);
        return pane;
    }

    static Region flex() {
        var spacer = new Region();
        HBox.setHgrow(spacer, Priority.ALWAYS);
        VBox.setVgrow(spacer, Priority.ALWAYS);
        return spacer;
    }

    static Pane split(Node left, Node right, double breakpoint, double leftFraction) {
        var grid = new GridPane();
        grid.setHgap(20);
        grid.setVgap(18);
        GridPane.setFillWidth(left, true);
        GridPane.setFillWidth(right, true);
        GridPane.setFillHeight(left, false);
        GridPane.setFillHeight(right, false);
        GridPane.setValignment(left, javafx.geometry.VPos.TOP);
        GridPane.setValignment(right, javafx.geometry.VPos.TOP);
        Runnable layout = () -> {
            boolean stacked = grid.getWidth() > 0 && grid.getWidth() < breakpoint;
            int targetRow = stacked ? 1 : 0;
            if (!grid.getChildren().isEmpty() && java.util.Objects.equals(GridPane.getRowIndex(right), targetRow)) return;
            grid.getChildren().clear();
            var first = new ColumnConstraints();
            first.setPercentWidth(stacked ? 100 : leftFraction * 100);
            grid.getColumnConstraints().setAll(first);
            if (!stacked) {
                var second = new ColumnConstraints();
                second.setPercentWidth((1 - leftFraction) * 100);
                grid.getColumnConstraints().add(second);
            }
            grid.add(left, 0, 0);
            grid.add(right, stacked ? 0 : 1, targetRow);
        };
        layout.run();
        grid.widthProperty().addListener(ignored -> layout.run());
        return grid;
    }

    static void limit(TextInputControl field, int maximum) {
        field.setTextFormatter(new TextFormatter<String>(change ->
                length(change.getControlNewText()) <= maximum ? change : null));
    }

    static int length(String value) { return value.codePointCount(0, value.length()); }

    static boolean nickname(String value) { return value.matches("[\\p{L}\\p{N}_-]{2,20}"); }

    static boolean password(String value) {
        int length = length(value);
        return length >= 8 && length <= 128 && value.codePoints().anyMatch(c -> c >= '0' && c <= '9')
                && value.codePoints().anyMatch(c -> c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z');
    }

    static String shortText(String value, int limit) {
        return length(value) <= limit ? value : value.substring(0, value.offsetByCodePoints(0, limit)) + "…";
    }
}
