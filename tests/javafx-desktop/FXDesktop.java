import java.io.File;
import java.util.List;
import javafx.animation.PauseTransition;
import javafx.application.Application;
import javafx.application.ConditionalFeature;
import javafx.application.Platform;
import javafx.geometry.Point2D;
import javafx.scene.Scene;
import javafx.scene.SnapshotParameters;
import javafx.scene.transform.Scale;
import javafx.scene.input.*;
import javafx.scene.layout.HBox;
import javafx.scene.paint.Color;
import javafx.scene.robot.Robot;
import javafx.scene.shape.Rectangle;
import javafx.stage.Stage;
import javafx.stage.StageStyle;
import javafx.util.Duration;

// Clipboard writers and readers run in different JVMs. Input belongs in a disposable VM.
public class FXDesktop extends Application {
    private static native boolean hasType(boolean drag, boolean file);
    private static native double backingScale(boolean unified);

    private static final String URL = "https://example.invalid/a%20b?q=1#test";
    private boolean dropped, completed;

    private static void require(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }

    private static void later(int ms, Runnable action) {
        PauseTransition pause = new PauseTransition(Duration.millis(ms));
        pause.setOnFinished(e -> action.run());
        pause.play();
    }

    private static ClipboardContent payload(String kind) {
        ClipboardContent content = new ClipboardContent();
        if (kind.equals("url")) content.putUrl(URL);
        else content.putFiles(List.of(file()));
        return content;
    }

    private static File file() {
        return new File("space é.txt").getAbsoluteFile();
    }

    private static void verify(Clipboard board, String kind) throws Exception {
        require(hasType(board instanceof Dragboard, kind.equals("file")), "missing native URL type");
        System.out.println(kind + " types=" + board.getContentTypes());
        if (kind.equals("url")) {
            require(URL.equals(board.getUrl()), "URL changed: " + board.getUrl());
        } else {
            require(board.hasFiles() && board.getFiles().size() == 1 &&
                    file().getCanonicalFile().equals(board.getFiles().get(0).getCanonicalFile()),
                    "file changed: " + board.getFiles());
        }
    }

    private static void pass(String mode) {
        System.out.println("PASS FXDesktop " + mode);
        Platform.exit();
    }

    @Override public void start(Stage stage) throws Exception {
        Thread.currentThread().setUncaughtExceptionHandler((thread, error) -> {
            error.printStackTrace();
            System.exit(1);
        });
        require("1".equals(System.getenv("JAVAFX_DISPOSABLE_GUEST")), "requires disposable guest");
        System.load(new File("FXDesktop.dylib").getAbsolutePath());
        String mode = getParameters().getRaw().get(0);
        require(mode.matches("UNIFIED|EXTENDED|(write|read|drag)-(url|file)"), "unknown test");
        String kind = mode.substring(mode.indexOf('-') + 1);
        if (mode.startsWith("write-") || mode.startsWith("read-")) {
            Clipboard board = Clipboard.getSystemClipboard();
            if (mode.startsWith("write-")) require(board.setContent(payload(kind)), "write refused");
            else verify(board, kind);
            pass(mode);
            return;
        }
        Rectangle from = new Rectangle(180, 140, Color.DODGERBLUE);
        Rectangle to = new Rectangle(180, 140, Color.ORANGE);
        Scene scene = new Scene(new HBox(from, to));
        boolean drag = mode.startsWith("drag-");
        if (!drag) {
            require(Platform.isSupported(ConditionalFeature.valueOf(mode + "_WINDOW")), "unsupported " + mode);
            stage.initStyle(StageStyle.valueOf(mode));
        }
        stage.setTitle("JavaFX " + mode);
        stage.setScene(scene);
        stage.show();
        if (drag) {
            drag(mode, kind, from, to);
            return;
        }
        new Robot().mouseMove(stage.getX() - 25, stage.getY());
        later(500, () -> {
            require(stage.isShowing() && stage.getStyle().name().equals(mode), "stage not shown");
            double output = stage.getOutputScaleX();
            require(output == backingScale(mode.equals("UNIFIED")) && stage.getOutputScaleY() == output, "native output scale");
            System.out.println(mode + " output=" + output + "x" + stage.getOutputScaleY()
                    + " render=" + stage.getRenderScaleX() + "x" + stage.getRenderScaleY());
            stage.setRenderScaleX(2);
            stage.setRenderScaleY(2);
            later(500, () -> {
                require(stage.getRenderScaleX() == 2 && stage.getRenderScaleY() == 2, "2x render");
                SnapshotParameters params = new SnapshotParameters();
                params.setTransform(new Scale(2, 2));
                var image = scene.getRoot().snapshot(params, null);
                require(image.getWidth() == 720 && image.getHeight() == 280, "2x snapshot size");
                require(image.getPixelReader().getColor(540, 140).equals(Color.ORANGE), "2x snapshot pixel");
                checkPixels(from, to);
                stage.setRenderScaleX(output);
                stage.setRenderScaleY(stage.getOutputScaleY());
                later(300, () -> {
                    checkPixels(from, to);
                    pass(mode);
                });
            });
        });
    }

    private static void checkPixels(Rectangle... areas) {
        Robot robot = new Robot();
        for (Rectangle area : areas) {
            Color actual = robot.getPixelColor(area.localToScreen(90, 70));
            Color expected = (Color) area.getFill();
            require(Math.abs(actual.getRed() - expected.getRed()) < 0.1 &&
                    Math.abs(actual.getGreen() - expected.getGreen()) < 0.1 &&
                    Math.abs(actual.getBlue() - expected.getBlue()) < 0.1, "screen pixel " + actual);
        }
    }

    private void drag(String mode, String kind, Rectangle from, Rectangle to) {
        from.setOnDragDetected(e -> {
            Dragboard board = from.startDragAndDrop(TransferMode.COPY);
            require(board.setContent(payload(kind)), "drag refused");
            e.consume();
        });
        to.setOnDragOver(e -> {
            e.acceptTransferModes(TransferMode.COPY);
            e.consume();
        });
        to.setOnDragDropped(e -> {
            try { verify(e.getDragboard(), kind); }
            catch (Exception ex) { throw new AssertionError(ex); }
            dropped = true;
            e.setDropCompleted(true);
            e.consume();
        });
        from.setOnDragDone(e -> completed = e.getTransferMode() == TransferMode.COPY);
        Robot robot = new Robot();
        later(700, () -> {
            Point2D p = from.localToScreen(90, 70);
            Point2D q = to.localToScreen(90, 70);
            robot.mouseMove(p);
            later(200, () -> {
                require(from.getScene().getWindow().isFocused(), "drag window lost focus");
                robot.mousePress(MouseButton.PRIMARY);
            });
            for (int i = 1; i <= 15; i++) {
                Point2D step = p.add(q.subtract(p).multiply(i / 15.0));
                later(350 + 90 * i, () -> robot.mouseMove(step));
            }
            later(2000, () -> robot.mouseRelease(MouseButton.PRIMARY));
            later(2800, () -> {
                require(dropped && completed, "drop=" + dropped + " copy=" + completed);
                pass(mode);
            });
        });
    }

    public static void main(String[] args) { launch(args); }
}
