import javafx.animation.PauseTransition;
import javafx.application.Application;
import javafx.application.Platform;
import javafx.scene.Scene;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.control.PasswordField;
import javafx.scene.control.TextField;
import javafx.scene.layout.VBox;
import javafx.stage.Stage;
import javafx.util.Duration;

public class FXAX extends Application {
    private static native String probe(int phase);

    @Override
    public void start(Stage stage) {
        if (Boolean.getBoolean("fxax.loadCocoa")) {
            System.load("/System/Library/Frameworks/Cocoa.framework/Versions/A/Cocoa");
            System.out.println("FXAX explicitly loaded Cocoa");
        }
        var field = new TextField("Mavericks");
        var password = new PasswordField();
        password.setText("sentinel");
        var label = new Label("Your name");
        label.setLabelFor(field);
        var button = new Button("Say hello");
        button.setOnAction(e -> label.setText("Hello, " + field.getText()));
        stage.setTitle("FXAX");
        stage.setScene(new Scene(new VBox(label, field, password, button), 300, 150));
        stage.show();
        field.requestFocus();
        if (!getParameters().getRaw().contains("--listen")) {
            System.load(System.getProperty("user.dir") + "/FXAX.dylib");
            check(0);
        }
    }

    private void check(int phase) {
        var pause = new PauseTransition(Duration.millis(500));
        pause.setOnFinished(e -> {
            String error = probe(phase);
            if (error != null) {
                System.err.println("FAIL FXAX: " + error);
                System.exit(1);
            } else if (phase < 2) {
                check(phase + 1);
            } else {
                System.out.println("PASS FXAX label, value, masked password, secure subrole, focus, AXPress, updated label");
                Platform.exit();
            }
        });
        pause.play();
    }
}
