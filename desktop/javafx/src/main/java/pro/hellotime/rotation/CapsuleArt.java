package pro.hellotime.rotation;

import javafx.animation.AnimationTimer;
import javafx.application.ConditionalFeature;
import javafx.application.Platform;
import javafx.geometry.Pos;
import javafx.scene.AmbientLight;
import javafx.scene.Group;
import javafx.scene.PerspectiveCamera;
import javafx.scene.PointLight;
import javafx.scene.Scene;
import javafx.scene.SceneAntialiasing;
import javafx.scene.SnapshotParameters;
import javafx.scene.SubScene;
import javafx.scene.canvas.Canvas;
import javafx.scene.image.Image;
import javafx.scene.image.ImageView;
import javafx.scene.image.WritableImage;
import javafx.scene.input.MouseButton;
import javafx.scene.layout.StackPane;
import javafx.scene.paint.Color;
import javafx.scene.paint.CycleMethod;
import javafx.scene.paint.LinearGradient;
import javafx.scene.paint.PhongMaterial;
import javafx.scene.paint.Stop;
import javafx.scene.shape.Box;
import javafx.scene.shape.CullFace;
import javafx.scene.shape.MeshView;
import javafx.scene.shape.TriangleMesh;
import javafx.scene.transform.Affine;
import javafx.scene.transform.Rotate;

import java.util.HashMap;
import java.util.Map;

final class CapsuleArt extends StackPane {
    private static final int SIDES = 64;
    private static final double R = 32;
    private static final double SHAFT = 67;
    private static final Color COOL = Color.web("#86c7ff");
    private static final Color WARM = Color.web("#ff957f");
    private static final Map<Integer, Image> SHOTS = new HashMap<>();
    private static final boolean THREE_D = Platform.isSupported(ConditionalFeature.SCENE3D);

    private final Group model = new Group();
    private final Group left = new Group();
    private final Group right = new Group();
    private final Affine pointerRotation = new Affine();
    private final Rotate yaw = new Rotate(-19, Rotate.Y_AXIS);
    private final Rotate pitch = new Rotate(15, Rotate.X_AXIS);
    private final Rotate tilt = new Rotate(-22, Rotate.Z_AXIS);
    private final MeshView seam;
    private final Box letter;
    private final PhongMaterial ring = new PhongMaterial();
    private final Canvas fallback;
    private final boolean reduced;
    private final AnimationTimer spin;
    private boolean running;
    private boolean locked;
    private double progress = .54;
    private boolean warm;
    private double split;
    private double twist;
    private double lastX, lastY, vx, vy;
    private boolean dragging;

    CapsuleArt(double height, boolean interactive, boolean reduced) {
        this(height, interactive, reduced, THREE_D);
    }

    private CapsuleArt(double height, boolean interactive, boolean reduced, boolean use3D) {
        this.reduced = reduced;
        setMinHeight(height);
        setPrefHeight(height);
        setMinWidth(60);
        setAlignment(Pos.CENTER);
        setPickOnBounds(true);
        if (use3D) {
            fallback = null;
            var alloy = new PhongMaterial(Color.web("#c7d4df"));
            alloy.setDiffuseMap(alloyMap());
            alloy.setSpecularColor(Color.web("#f4f8ff"));
            alloy.setSpecularPower(52);
            var thread = new PhongMaterial(Color.web("#425266"));
            var rim = new PhongMaterial(Color.web("#879aad"));
            rim.setSpecularColor(Color.WHITE);
            left.getChildren().addAll(mesh(shell(-1), alloy), mesh(torus(-3, 30.8, 2.5), rim),
                    mesh(torus(-14, 31.7, .7), thread), mesh(torus(-18, 31.7, .6), thread),
                    mesh(torus(-58, 31.6, .65), thread));
            right.getChildren().addAll(mesh(shell(1), alloy), mesh(torus(3, 30.8, 2.5), rim),
                    mesh(torus(14, 31.7, .7), thread), mesh(torus(18, 31.7, .6), thread),
                    mesh(torus(58, 31.6, .65), thread));
            seam = mesh(torus(0, 30.5, 2.2), ring);
            var paper = new PhongMaterial(Color.web("#c96c55"));
            paper.setSelfIlluminationMap(solid(Color.web("#713322")));
            letter = new Box(81, 24, 13);
            letter.setMaterial(paper);
            letter.setVisible(false);
            model.getChildren().addAll(left, right, seam, letter);
            model.getTransforms().addAll(pointerRotation, tilt, yaw, pitch);
            var ambient = new AmbientLight(Color.web("#758399"));
            var key = light(Color.web("#edf4ff"), -125, -138, -145);
            var fill = light(Color.web("#a7c9f5"), 150, 112, -60);
            var rimLight = light(Color.web("#ffbca7"), 135, -42, 95);
            var scene = new SubScene(new Group(model, ambient, key, fill, rimLight), 320, height, true,
                    SceneAntialiasing.BALANCED);
            var camera = new PerspectiveCamera(true);
            camera.setFieldOfView(36);
            camera.setNearClip(.5);
            camera.setFarClip(3000);
            scene.setCamera(camera);
            scene.setFill(Color.TRANSPARENT);
            scene.widthProperty().bind(widthProperty());
            scene.heightProperty().bind(heightProperty());
            Runnable fit = () -> camera.setTranslateZ(-Math.max(300, 380 * getHeight() / Math.max(1, getWidth())));
            widthProperty().addListener(ignored -> fit.run());
            heightProperty().addListener(ignored -> fit.run());
            fit.run();
            getChildren().add(scene);
        } else {
            seam = null;
            letter = null;
            fallback = new Canvas(320, height);
            fallback.widthProperty().bind(widthProperty());
            fallback.heightProperty().bind(heightProperty());
            widthProperty().addListener(ignored -> paint());
            heightProperty().addListener(ignored -> paint());
            getChildren().add(fallback);
        }
        style(progress, false, 0, 0);
        spin = new AnimationTimer() {
            @Override public void handle(long now) {
                double t = now / 1e9;
                if (!dragging && !locked) {
                    pitch.setAngle(pitch.getAngle() + (warm ? .38 : .22));
                    if (Math.abs(vx) + Math.abs(vy) > .001) rotateWithPointer(vx, vy);
                    vx *= .94;
                    vy *= .94;
                    if (fallback != null) paint();
                    if (warm && seam != null) seam.setScaleY(1 + .016 * Math.sin(t * 6));
                }
            }
        };
        if (interactive) {
            setStyle("-fx-cursor: open-hand;");
            setOnMousePressed(event -> {
                if (locked || event.getButton() != MouseButton.PRIMARY) return;
                lastX = event.getSceneX();
                lastY = event.getSceneY();
                dragging = true;
                vx = vy = 0;
                setStyle("-fx-cursor: closed-hand;");
            });
            setOnMouseDragged(event -> {
                if (!dragging) return;
                vx = (event.getSceneX() - lastX) * .54;
                vy = (event.getSceneY() - lastY) * .64;
                rotateWithPointer(vx, vy);
                lastX = event.getSceneX();
                lastY = event.getSceneY();
                if (fallback != null) paint();
            });
            setOnMouseReleased(event -> {
                if (event.getButton() != MouseButton.PRIMARY) return;
                dragging = false;
                setStyle("-fx-cursor: open-hand;");
            });
        }
        sceneProperty().addListener((obs, old, scene) -> {
            if (scene != null && running && !reduced) spin.start();
            else spin.stop();
        });
    }

    void animate() {
        running = true;
        if (!reduced && getScene() != null) spin.start();
    }

    private void rotateWithPointer(double horizontal, double vertical) {
        if (fallback != null) {
            yaw.setAngle(yaw.getAngle() - horizontal);
            pitch.setAngle(pitch.getAngle() + vertical);
            return;
        }
        // 相机位于负 Z 侧，绕屏幕轴旋转，让靠近相机的表面跟着鼠标移动。
        pointerRotation.prependRotation(-horizontal, 0, 0, 0, Rotate.Y_AXIS);
        pointerRotation.prependRotation(vertical, 0, 0, 0, Rotate.X_AXIS);
    }

    void lockPose(double angle) {
        locked = true;
        pointerRotation.setToIdentity();
        yaw.setAngle(-14);
        pitch.setAngle(18);
        tilt.setAngle(angle);
        if (fallback != null) paint();
    }

    void style(double nextProgress, boolean nextWarm, double nextSplit, double nextTwist) {
        boolean updateRing = ring.getDiffuseMap() == null || (int)(progress * SIDES) != (int)(nextProgress * SIDES) || warm != nextWarm;
        progress = nextProgress;
        warm = nextWarm;
        split = nextSplit;
        twist = nextTwist;
        if (fallback != null) {
            paint();
            return;
        }
        if (updateRing) {
            Color glow = warm ? WARM : COOL;
            var base = new WritableImage(SIDES + 1, 2);
            var emission = new WritableImage(SIDES + 1, 2);
            for (int i = 0; i <= SIDES; i++) {
                boolean lit = (double)i / SIDES <= progress;
                for (int y = 0; y < 2; y++) {
                    base.getPixelWriter().setColor(i, y, lit ? glow : Color.web("#354352"));
                    emission.getPixelWriter().setColor(i, y, lit ? glow.deriveColor(0, 1, .56, 1) : Color.BLACK);
                }
            }
            ring.setDiffuseMap(base);
            ring.setSelfIlluminationMap(emission);
        }
        left.setTranslateX(-split * 49);
        right.setTranslateX(split * 49);
        left.setRotationAxis(Rotate.X_AXIS);
        right.setRotationAxis(Rotate.X_AXIS);
        left.setRotate(-twist * 128);
        right.setRotate(twist * 128);
        seam.setVisible(split < .23);
        letter.setVisible(split > .20);
        letter.setScaleX(.35 + split * .65);
        letter.setScaleZ(.4 + split * .6);
    }

    static ImageView shot(Capsule capsule, double width, double height) {
        boolean opened = capsule != null && capsule.opened();
        boolean near = capsule != null && capsule.near();
        double progress = capsule == null ? .65 : capsule.progress();
        int notch = (int)Math.round(progress * 12);
        int key = opened ? 100 : notch + (near ? 20 : 0);
        Image image = SHOTS.computeIfAbsent(key, ignored -> {
            var captured = photograph(notch, near, opened, THREE_D);
            if (THREE_D && captured.getPixelReader().getColor(290, 130).getOpacity() < .05
                    && captured.getPixelReader().getColor(228, 132).getOpacity() < .05) {
                return photograph(notch, near, opened, false);
            }
            return captured;
        });
        var view = new ImageView(image);
        view.setFitWidth(width);
        view.setFitHeight(height);
        view.setPreserveRatio(true);
        view.setSmooth(true);
        return view;
    }

    private static WritableImage photograph(int notch, boolean near, boolean opened, boolean use3D) {
        var stage = new CapsuleArt(130, false, true, use3D);
        var scene = new Scene(stage, 290, 130, use3D);
        scene.setFill(Color.TRANSPARENT);
        stage.setStyle("-fx-background-color: transparent;");
        stage.resize(290, 130);
        stage.layout();
        stage.lockPose(-19);
        stage.style(notch / 12.0, near || opened, opened ? .7 : 0, opened ? .55 : 0);
        var parameters = new SnapshotParameters();
        parameters.setFill(Color.TRANSPARENT);
        parameters.setDepthBuffer(use3D);
        parameters.setTransform(javafx.scene.transform.Transform.scale(2, 2));
        return stage.snapshot(parameters, new WritableImage(580, 260));
    }

    private void paint() {
        var g = fallback.getGraphicsContext2D();
        double w = fallback.getWidth(), h = fallback.getHeight();
        if (w < 1 || h < 1) return;
        g.clearRect(0, 0, w, h);
        var light = warm ? WARM : COOL;
        double s = Math.min(w / 330, h / 172);
        g.save();
        g.translate(w * .5, h * .49);
        g.scale(s, s);
        g.rotate(tilt.getAngle() - Math.sin(Math.toRadians(yaw.getAngle())) * 12);
        g.scale(.78 + .22 * Math.abs(Math.cos(Math.toRadians(yaw.getAngle()))), 1);
        var shadow = Color.rgb(20, 30, 50, .27);
        g.setFill(new LinearGradient(0, 0, 0, 1, true, CycleMethod.NO_CYCLE,
                new Stop(0, shadow), new Stop(1, Color.TRANSPARENT)));
        g.fillOval(-94, 49, 194, 18);
        if (split > .15) {
            g.setFill(new LinearGradient(0, 0, 0, 1, true, CycleMethod.NO_CYCLE,
                    new Stop(0, Color.web("#fff1d6")), new Stop(.47, light), new Stop(1, Color.web("#ab5038"))));
            g.fillRoundRect(-41, -13, 82, 26, 18, 18);
        }
        double gap = split * 49;
        for (int sign : new int[]{-1, 1}) {
            double x = sign == -1 ? -112 - gap : gap + 3;
            g.setFill(new LinearGradient(0, 0, 0, 1, true, CycleMethod.NO_CYCLE, new Stop(0, Color.web("#2d3b52")),
                    new Stop(.20, Color.web("#8fa4b7")), new Stop(.37, Color.web("#e3edf5")),
                    new Stop(.50, Color.web("#aabccd")), new Stop(.83, Color.web("#4d6279")),
                    new Stop(1, Color.web("#293749"))));
            g.fillRoundRect(x, -31, 109, 62, 58, 58);
            g.fillRect(sign == -1 ? -56 - gap : gap + 3, -31, 53, 62);
            g.setStroke(Color.rgb(42, 54, 70, .45));
            for (int groove : new int[]{11, 16, 57}) {
                double gx = sign * (gap + groove);
                g.strokeLine(gx, -29, gx, 29);
            }
        }
        if (split < .23) {
            g.setStroke(Color.web("#344759"));
            g.setLineWidth(6);
            g.strokeLine(0, -28, 0, 28);
            g.setStroke(light);
            g.setLineWidth(3);
            g.strokeLine(0, 28, 0, 28 - progress * 56);
        }
        g.restore();
    }

    private static Image alloyMap() {
        var image = new WritableImage(96, 96);
        var random = new java.util.Random(67);
        for (int y = 0; y < 96; y++) {
            double brushed = random.nextDouble() * .071;
            for (int x = 0; x < 96; x++) {
                double tone = .48 + brushed + .035 * Math.cos(y * .49) + random.nextDouble() * .028;
                image.getPixelWriter().setColor(x, y, Color.color(tone, tone + .039, tone + .075));
            }
        }
        return image;
    }

    private static Image solid(Color color) {
        var image = new WritableImage(1, 1);
        image.getPixelWriter().setColor(0, 0, color);
        return image;
    }

    private static PointLight light(Color color, double x, double y, double z) {
        var light = new PointLight(color);
        light.setTranslateX(x);
        light.setTranslateY(y);
        light.setTranslateZ(z);
        return light;
    }

    private static MeshView mesh(TriangleMesh geometry, PhongMaterial material) {
        var view = new MeshView(geometry);
        view.setCullFace(CullFace.NONE);
        view.setMaterial(material);
        return view;
    }

    private static TriangleMesh shell(int sign) {
        int segments = 22;
        return lathe(segments, (row, angle) -> {
            double cap = Math.max(0, row - 5) * Math.PI / (2 * (segments - 5));
            double x = row <= 5 ? 4 + (SHAFT - 4) * row / 5 : SHAFT + R * Math.sin(cap);
            double r = Math.max(.035, R * Math.cos(cap));
            return new double[]{x * sign, r * Math.cos(angle), r * Math.sin(angle)};
        }, sign < 0);
    }

    private static TriangleMesh torus(double x, double radius, double width) {
        return lathe(12, (row, angle) -> {
            double turn = row * 2 * Math.PI / 12;
            double r = radius + width * Math.cos(turn);
            return new double[]{x + width * Math.sin(turn), r * Math.cos(angle), r * Math.sin(angle)};
        }, false);
    }

    private interface RingPoint { double[] at(int row, double angle); }

    private static TriangleMesh lathe(int segments, RingPoint point, boolean reverse) {
        var mesh = new TriangleMesh();
        for (int row = 0; row <= segments; row++) {
            for (int side = 0; side <= SIDES; side++) {
                var p = point.at(row, side * 2 * Math.PI / SIDES);
                mesh.getPoints().addAll((float)p[0], (float)p[1], (float)p[2]);
                mesh.getTexCoords().addAll((float)side / SIDES, (float)row / segments);
            }
        }
        int stride = SIDES + 1;
        for (int row = 0; row < segments; row++) {
            for (int side = 0; side < SIDES; side++) {
                int a = row * stride + side, b = a + 1, c = a + stride, d = c + 1;
                if (reverse) mesh.getFaces().addAll(a, a, c, c, b, b, b, b, c, c, d, d);
                else mesh.getFaces().addAll(a, a, b, b, c, c, b, b, d, d, c, c);
            }
        }
        return mesh;
    }
}
