import javafx.animation.PauseTransition;
import javafx.application.Application;
import javafx.application.Platform;
import javafx.scene.Group;
import javafx.scene.Scene;
import javafx.scene.paint.Color;
import javafx.scene.shape.Rectangle;
import javafx.stage.Stage;
import javafx.util.Duration;

// spec: docs/JAVAFX.md — observe the default display and render scales, without forcing either.
public final class FXRetina extends Application {
    private static native boolean checkBacking();

    @Override public void start(Stage stage) {
        System.load(System.getProperty("user.dir") + "/FXRetina.dylib");
        stage.setTitle("FXRetina");
        Rectangle right = new Rectangle(160, 0, 160, 120);
        right.setFill(Color.ORANGE);
        stage.setScene(new Scene(new Group(new Rectangle(160, 120, Color.BLUE), right), 320, 120));
        stage.show();
        var delay = new PauseTransition(Duration.seconds(1));
        delay.setOnFinished(event -> {
            System.out.printf("output %.1f x %.1f, render %.1f x %.1f%n",
                    stage.getOutputScaleX(), stage.getOutputScaleY(),
                    stage.getRenderScaleX(), stage.getRenderScaleY());
            if (!checkBacking() || stage.getOutputScaleX() != 2 || stage.getOutputScaleY() != 2
                    || stage.getRenderScaleX() != 2 || stage.getRenderScaleY() != 2) {
                System.err.println("FAIL FXRetina requires a native 2x window on a built-in display");
                System.exit(1);
            }
            System.out.println("PASS FXRetina");
            Platform.exit();
        });
        delay.play();
    }

    public static void main(String[] args) { launch(args); }
}
