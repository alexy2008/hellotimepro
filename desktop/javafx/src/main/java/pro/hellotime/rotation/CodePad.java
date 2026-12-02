package pro.hellotime.rotation;

import javafx.animation.KeyFrame;
import javafx.animation.KeyValue;
import javafx.animation.Timeline;
import javafx.geometry.Pos;
import javafx.scene.control.TextField;
import javafx.scene.control.TextFormatter;
import javafx.scene.input.Clipboard;
import javafx.scene.input.KeyCode;
import javafx.scene.input.KeyEvent;
import javafx.scene.layout.HBox;
import javafx.util.Duration;

final class CodePad extends HBox {
    private final TextField[] cells = new TextField[8];
    private final Runnable enter;
    private final Runnable edit;
    private boolean filling;

    CodePad(boolean compact, Runnable enter, Runnable edit) {
        super(compact ? 4 : 6);
        setAlignment(compact ? Pos.CENTER_LEFT : Pos.CENTER);
        this.enter = enter;
        this.edit = edit;
        for (int i = 0; i < cells.length; i++) {
            final int index = i;
            var field = new TextField();
            cells[i] = field;
            field.setId((compact ? "quick-code-" : "capsule-code-") + (i + 1));
            field.setAccessibleText("胶囊码第 " + (i + 1) + " 位");
            field.setPrefSize(compact ? 29 : 46, compact ? 36 : 55);
            field.setMinWidth(compact ? 25 : 30);
            field.getStyleClass().add("code-cell");
            if (compact) field.getStyleClass().add("compact");
            field.setTextFormatter(new TextFormatter<String>(change -> {
                if (filling || !change.isContentChange()) return change;
                String text = Capsule.code(change.getText());
                if (text.length() > 1) {
                    javafx.application.Platform.runLater(() -> paste(index, text));
                    return null;
                }
                if (text.isEmpty() && !change.getText().isEmpty()) return null;
                if (!text.isEmpty()) change.setRange(0, change.getControlText().length());
                change.setText(text);
                return change;
            }));
            field.focusedProperty().addListener((obs, old, focused) -> { if (focused) field.selectAll(); });
            field.textProperty().addListener((obs, old, value) -> {
                if (filling) return;
                clearError();
                edit.run();
                if (!value.isEmpty() && index < 7) focus(index + 1);
                if (!value.isEmpty() && code().length() == 8) enter.run();
            });
            field.addEventFilter(KeyEvent.KEY_PRESSED, event -> {
                var key = event.getCode();
                if (event.isShortcutDown() && key == KeyCode.V) {
                    var text = Clipboard.getSystemClipboard().getString();
                    if (text != null) paste(index, Capsule.code(text));
                } else if (key == KeyCode.LEFT) focus(index - 1);
                else if (key == KeyCode.RIGHT) focus(index + 1);
                else if (key == KeyCode.BACK_SPACE && field.getText().isEmpty() && index > 0) {
                    cells[index - 1].clear();
                    focus(index - 1);
                } else if (key == KeyCode.ENTER) enter.run();
                else return;
                event.consume();
            });
            getChildren().add(field);
        }
    }

    String code() {
        var result = new StringBuilder(8);
        for (var cell : cells) result.append(cell.getText());
        return result.toString();
    }

    void focus(int index) {
        var field = cells[Math.clamp(index, 0, 7)];
        field.requestFocus();
        field.selectAll();
    }

    private void paste(int index, String text) {
        if (text.isEmpty()) return;
        int start = text.length() == 8 ? 0 : index;
        filling = true;
        int count = Math.min(text.length(), 8 - start);
        for (int i = 0; i < count; i++) cells[start + i].setText(text.substring(i, i + 1));
        filling = false;
        clearError();
        edit.run();
        focus(start + count);
        if (code().length() == 8) enter.run();
    }

    void error(boolean reduced) {
        for (var cell : cells) if (!cell.getStyleClass().contains("invalid")) cell.getStyleClass().add("invalid");
        if (!reduced) {
            new Timeline(new KeyFrame(Duration.ZERO, new KeyValue(translateXProperty(), 0)),
                    new KeyFrame(Duration.millis(45), new KeyValue(translateXProperty(), 6)),
                    new KeyFrame(Duration.millis(100), new KeyValue(translateXProperty(), -5)),
                    new KeyFrame(Duration.millis(150), new KeyValue(translateXProperty(), 3)),
                    new KeyFrame(Duration.millis(205), new KeyValue(translateXProperty(), 0))).play();
        }
    }

    private void clearError() {
        for (var cell : cells) if (cell != null) cell.getStyleClass().remove("invalid");
    }
}
