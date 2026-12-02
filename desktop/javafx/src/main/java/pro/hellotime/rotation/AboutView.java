package pro.hellotime.rotation;

import com.github.weisj.jsvg.parser.SVGLoader;
import com.github.weisj.jsvg.view.ViewBox;
import javafx.application.Platform;
import javafx.embed.swing.SwingFXUtils;
import javafx.geometry.VPos;
import javafx.scene.Node;
import javafx.scene.control.Label;
import javafx.scene.control.Separator;
import javafx.scene.image.Image;
import javafx.scene.image.ImageView;
import javafx.scene.layout.ColumnConstraints;
import javafx.scene.layout.GridPane;
import javafx.scene.layout.HBox;
import javafx.scene.layout.Priority;
import javafx.scene.layout.Region;
import javafx.scene.layout.StackPane;
import javafx.scene.layout.VBox;

import java.awt.EventQueue;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;
import java.util.function.IntUnaryOperator;

final class AboutView {
    private static final String SUMMARY =
            "基于 Java 和 OpenJFX 构建，窗口由系统装饰，FXML 声明菜单、导航与内容区域，JavaFX CSS 管理明暗配色和系统强调色。钛金属胶囊由三角网格、Phong 材质和灯光实时绘制，鼠标拖动沿屏幕坐标旋转。接缝进度由自发光贴图呈现，封存、倒计时与开启动画由 Timeline 编排，广场卡片复用缓存的胶囊快照。" +
            "业务数据以 Java record 表示，列表状态处理分页前移与去重。网络使用 JDK 的 HttpClient 和 CompletableFuture 异步执行，用 Jackson 解析 API 响应。访问令牌过期时，并发请求共享一次刷新，拿到新令牌后再重放。到达开启时间后，客户端以服务端确认的状态为准，再展开信件正文。" +
            "本机偏好保存在 Java Preferences，登录凭据保存在系统凭据库。应用接入系统菜单、快捷键、支持环境的托盘和原生保存框，可将胶囊导出为 JSON、Markdown 或 PNG。macOS 应用包由 jpackage 生成并内置运行时，通过本地反代连接仓库任一兼容后端。";
    private static final Map<String, String> ROLES = Map.ofEntries(
            Map.entry("language", "语言"), Map.entry("framework", "框架"), Map.entry("database", "数据库"),
            Map.entry("orm", "ORM"), Map.entry("runtime", "运行时"), Map.entry("ui", "界面"),
            Map.entry("styling", "样式"), Map.entry("build", "构建"), Map.entry("network", "网络"),
            Map.entry("state", "状态管理"));
    private static final Map<String, String> BACKEND_NOTES = Map.ofEntries(
            Map.entry("Python", "支持类型注解的动态通用语言"), Map.entry("FastAPI", "基于 Starlette 与 Pydantic 的异步框架"),
            Map.entry("PostgreSQL", "开源关系型数据库"), Map.entry("SQLite", "嵌入式关系型数据库"),
            Map.entry("Java", "运行在 JVM 上的静态类型语言"), Map.entry("Spring Boot", "以约定和自动配置搭建 Java 服务"),
            Map.entry("Go", "原生支持并发的编译型语言"), Map.entry("Gin", "Go 的 HTTP 路由与中间件框架"),
            Map.entry("Kotlin", "可与 Java 互操作的 JVM 语言"), Map.entry("Ktor", "基于 Kotlin 协程的 HTTP 框架"),
            Map.entry("Node.js", "基于 V8 的 JavaScript 运行时"), Map.entry("NestJS", "采用模块与依赖注入的服务端框架"),
            Map.entry("Bun", "JavaScript 运行时与工具链"), Map.entry("Elysia", "面向 Bun 的类型安全 HTTP 框架"),
            Map.entry("C#", ".NET 生态的静态类型语言"), Map.entry("ASP.NET Core", ".NET 的跨平台 Web 框架"),
            Map.entry("Swift", "支持静态类型与结构化并发的语言"), Map.entry("Vapor", "构建 Swift 服务的 Web 框架"),
            Map.entry("Rust", "采用所有权机制的系统语言"), Map.entry("Axum", "构建于 Tokio 与 Tower 之上的 Web 框架"),
            Map.entry("C++", "支持泛型与底层资源控制的语言"), Map.entry("Drogon", "C++ 异步 HTTP 框架"));

    private record Item(String name, String version, String role, String iconUrl, String note) {}
    private record Feature(String icon, String title, String copy) {}

    private static final List<Feature> FEATURES = List.of(
            new Feature(Ui.USER, "账号与头像", "邮箱注册即登录。提供十个内置头像，昵称全站唯一。"),
            new Feature(Ui.PEN, "写一枚胶囊", "写下标题和正文，选好开启时间。AI 可以推荐主题，也可以代笔。"),
            new Feature("M6 3h12M6 21h12M8 3v4c0 2 2 4 4 5-2 1-4 3-4 5v4M16 3v4c0 2-2 4-4 5 2 1 4 3 4 5v4",
                    "倒计时与自动开启", "封存时显示倒计时，时间一到，胶囊自动开启。"),
            new Feature(Ui.PLAZA, "胶囊广场", "浏览公开胶囊，可搜索、筛选，并按最新封存或最多收藏排序。"),
            new Feature(Ui.HEART, "收藏与「我的」", "收藏想等的胶囊，也可以在「我的」里管理自己创建的每一枚。"),
            new Feature(Ui.MOON, "昼夜两色", "明暗配色默认跟随系统，也可以手动切换。"));

    private final App app;
    private final VBox backend = Ui.card(10, 16);
    private final Label health = Ui.label("", "small");
    private final Map<String, CompletableFuture<Optional<Image>>> icons = new HashMap<>();

    AboutView(App app) { this.app = app; }

    Node build() {
        var logo = Ui.logo(80);
        var title = Ui.flow(8, Ui.label("HelloTime Pro", "heading"), Ui.label("v2.0", "badge", "mono"));
        var intro = Ui.column(5, Ui.label("ABOUT", "about-eyebrow"), title,
                Ui.wrap("有些话，要等一等再说。", "warm", "section"),
                Ui.wrap("一款时间胶囊应用。写下一段话，设定一个未来的时刻，封存之后要等到那一刻才能读到。你可以把它发布到广场，也可以只把胶囊码交给一个人。", "lede"));
        HBox.setHgrow(intro, Priority.ALWAYS);
        intro.setMinWidth(0);
        var banner = Ui.card(0, 20, Ui.row(16, logo, intro));
        banner.widthProperty().addListener((obs, old, width) -> {
            int size = width.doubleValue() < 440 ? 52 : 80;
            logo.setFitWidth(size);
            logo.setFitHeight(size);
        });

        var frontend = Ui.card(10, 16);
        stack(frontend, "FRONTEND", "前端 · JavaFX", "desktop/javafx", SUMMARY, List.of(
                new Item("Java", System.getProperty("java.version"), "language", "/static/icons/java.svg", "JVM 语言，使用 record 表达业务数据"),
                new Item("OpenJFX", System.getProperty("javafx.runtime.version", "25"), "framework", "", "原生桌面控件、场景图与实时 3D"),
                new Item("FXML / JavaFX CSS", "", "ui", "", "声明界面布局，管理明暗主题和控件样式"),
                new Item("JDK HttpClient", "", "network", "", "异步请求、令牌刷新与请求重放")));
        refresh();
        app.getHealth();

        var features = FEATURES.stream().map(feature -> {
            var tile = Ui.card(6, 14, Ui.icon(feature.icon()), Ui.wrap(feature.title(), "subhead"),
                    Ui.wrap(feature.copy(), "small"));
            tile.setMinHeight(109);
            return (Node) tile;
        }).toList();
        var principles = List.<Node>of(
                principle("规范即唯一事实源", "业务契约放在 spec/，包括 OpenAPI、数据库结构与设计令牌。有歧义时先澄清规范。"),
                principle("栈内地道", "各实现采用对应技术栈的原生能力与惯用写法。"),
                principle("外部一致", "不同实现遵循相同的接口、响应格式、错误码与产品行为。"),
                principle("黑盒验证", "从外部运行接口契约与界面验证。后端同时覆盖 PostgreSQL 和 SQLite。"));

        var page = Ui.page(1080, banner,
                Ui.column(6, Ui.label("此刻运行的技术栈", "section"),
                        Ui.wrap("侧栏底部和此处的连接信息来自后端健康检查，切换后端时会随之更新。", "small"), health),
                grid(List.of(frontend, backend), 14, w -> w < 690 ? 1 : 2),
                section("FEATURES", "它能做什么"),
                grid(features, 12, w -> w < 455 ? 1 : w < 690 ? 2 : 3),
                Ui.column(4, section("PRINCIPLES", "四条原则"), Ui.wrap("这个仓库为什么长成现在的样子。", "small")),
                Ui.card(0, 16, grid(principles, 15, w -> w < 415 ? 1 : w < 655 ? 2 : 4)),
                Ui.wrap("源码位于 desktop/javafx 和 backends/。MIT License。本项目用于教学与研究。", "dim"));
        page.setId("about-page");
        return page;
    }

    void refresh() {
        health.setText((app.health == null ? "后端离线" : "后端在线") + " · GET /api/v1/health");
        health.setGraphic(Ui.dot(app.health != null));
        if (app.health == null) {
            stack(backend, "BACKEND", "后端离线", "", "无法连接后端。请确认服务已启动，再试一次。", List.of());
            backend.getChildren().add(Ui.button("重试", app::getHealth, "ghost"));
            return;
        }
        var info = app.health.path("stack");
        var items = info.path("items").valueStream().map(node -> {
            String name = node.path("name").asText("—");
            return new Item(name, node.path("version").asText(""), node.path("role").asText(""),
                    node.path("iconUrl").asText(""), BACKEND_NOTES.getOrDefault(name, ""));
        }).toList();
        stack(backend, "BACKEND", "后端 · " + app.backend, info.path("kind").asText("backend"),
                info.path("summary").asText(), items);
    }

    private void stack(VBox card, String heading, String title, String path, String summary, List<Item> items) {
        String kind = heading.toLowerCase(java.util.Locale.ROOT);
        var summaryText = Ui.wrap(summary, "lede", "about-summary");
        summaryText.setId("about-" + kind + "-summary");
        var meta = Ui.flow(7, Ui.wrap(title, "section"), Ui.wrap(path, "mono", "dim"));
        card.setId("about-" + kind + "-stack");
        card.getChildren().setAll(Ui.label(heading, "about-eyebrow"), meta, summaryText);
        for (var item : items) card.getChildren().addAll(new Separator(), techRow(item));
    }

    private Node techRow(Item item) {
        var name = Ui.flow(6, Ui.wrap(item.name(), "subhead"));
        if (!item.version().isBlank()) name.getChildren().add(Ui.wrap(item.version(), "mono", "dim"));
        var description = Ui.column(2, name);
        description.setMinWidth(0);
        HBox.setHgrow(description, Priority.ALWAYS);
        if (!item.note().isBlank()) description.getChildren().add(Ui.wrap(item.note(), "dim"));
        var role = Ui.label(ROLES.getOrDefault(item.role(), item.role()), "dim");
        role.setMinWidth(Region.USE_PREF_SIZE);
        return Ui.row(8, techIcon(item), description, role);
    }

    private Node techIcon(Item item) {
        var tile = new StackPane();
        tile.getStyleClass().add("tech-icon");
        tile.setMinSize(30, 30);
        tile.setPrefSize(30, 30);
        tile.setMaxSize(30, 30);
        tile.getChildren().add(Ui.label(item.name().substring(0, Math.min(2, item.name().length())), "cold", "dim"));
        icons.computeIfAbsent(item.iconUrl(), AboutView::loadIcon).thenAccept(result -> result.ifPresent(icon -> Platform.runLater(() -> {
            var image = new ImageView(icon);
            image.setFitWidth(23);
            image.setFitHeight(23);
            tile.getChildren().setAll(image);
        })));
        return tile;
    }

    private static CompletableFuture<Optional<Image>> loadIcon(String iconUrl) {
        String prefix = "/static/icons/";
        if (!iconUrl.matches("/static/icons/[a-z0-9-]+\\.svg")) {
            return CompletableFuture.completedFuture(Optional.empty());
        }
        var resource = AboutView.class.getResource("/tech-icons/" + iconUrl.substring(prefix.length()));
        if (resource == null) return CompletableFuture.completedFuture(Optional.empty());
        var result = new CompletableFuture<Optional<Image>>();
        // Java2D 和托盘都由 AWT 事件线程初始化，JavaFX 线程只接收最终图片。
        EventQueue.invokeLater(() -> {
            try {
                result.complete(rasterize(resource));
            } catch (RuntimeException error) {
                result.complete(Optional.empty());
            }
        });
        return result;
    }

    private static Optional<Image> rasterize(java.net.URL resource) {
        var svg = new SVGLoader().load(resource);
        if (svg == null) return Optional.empty();
        var pixels = new BufferedImage(48, 48, BufferedImage.TYPE_INT_ARGB);
        var graphics = pixels.createGraphics();
        try {
            graphics.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            svg.render(null, graphics, new ViewBox(48, 48));
        } finally {
            graphics.dispose();
        }
        return Optional.of(SwingFXUtils.toFXImage(pixels, null));
    }

    private static VBox section(String label, String title) {
        return Ui.column(3, Ui.label(label, "about-eyebrow"), Ui.label(title, "section"));
    }

    private static VBox principle(String title, String copy) {
        return Ui.column(5, Ui.wrap(title, "subhead"), Ui.wrap(copy, "small"));
    }

    private static GridPane grid(List<Node> tiles, int gap, IntUnaryOperator columnCount) {
        var grid = new GridPane();
        grid.setHgap(gap);
        grid.setVgap(gap);
        Runnable arrange = () -> {
            int columns = columnCount.applyAsInt(grid.getWidth() > 0 ? (int) grid.getWidth() : 900);
            if (grid.getColumnConstraints().size() == columns) return;
            grid.getChildren().clear();
            grid.getColumnConstraints().clear();
            for (int i = 0; i < columns; i++) {
                var column = new ColumnConstraints();
                column.setPercentWidth(100.0 / columns);
                grid.getColumnConstraints().add(column);
            }
            for (int i = 0; i < tiles.size(); i++) {
                var tile = tiles.get(i);
                GridPane.setValignment(tile, VPos.TOP);
                grid.add(tile, i % columns, i / columns);
            }
        };
        grid.widthProperty().addListener(ignored -> arrange.run());
        arrange.run();
        return grid;
    }
}
