import java.io.ByteArrayInputStream;
import java.io.File;
import javax.sound.sampled.AudioFileFormat;
import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioInputStream;
import javax.sound.sampled.AudioSystem;
import javafx.application.Application;
import javafx.application.Platform;
import javafx.concurrent.Worker;
import javafx.scene.media.Media;
import javafx.scene.media.MediaPlayer;
import javafx.scene.web.WebView;
import javafx.stage.Stage;

public class OptionalFX extends Application {
    private MediaPlayer player;
    private WebView view;
    private boolean playing;

    @Override public void start(Stage stage) throws Exception {
        Platform.setImplicitExit(false);
        switch (getParameters().getRaw().getFirst()) {
            case "media" -> media();
            case "web" -> web();
            default -> throw new IllegalArgumentException();
        }
    }

    private static void fail(Throwable error) {
        if (error != null) error.printStackTrace();
        System.exit(1);
    }

    private void media() throws Exception {
        File wave = new File("silence.wav");
        int rate = 44100;
        var format = new AudioFormat(rate, 16, 1, true, false);
        try (var audio = new AudioInputStream(
                new ByteArrayInputStream(new byte[2 * rate]), format, rate)) {
            AudioSystem.write(audio, AudioFileFormat.Type.WAVE, wave);
        }
        Media media = new Media(wave.toURI().toString());
        media.setOnError(() -> fail(media.getError()));
        player = new MediaPlayer(media);
        player.setOnError(() -> fail(player.getError()));
        player.setMute(true);
        player.setOnPlaying(() -> playing = true);
        player.setOnEndOfMedia(() -> {
            double ms = player.getCurrentTime().toMillis();
            if (!playing || !(ms >= 900 && ms <= 1100)) {
                fail(new AssertionError("playing=" + playing + ", position=" + ms));
            }
            player.dispose();
            System.out.println("PASS media played muted WAV to end at " + ms + " ms");
            Platform.exit();
        });
        player.play();
    }

    private void web() {
        view = new WebView();
        var engine = view.getEngine();
        var worker = engine.getLoadWorker();
        worker.stateProperty().addListener((property, before, state) -> {
            if (state == Worker.State.FAILED || state == Worker.State.CANCELLED) {
                fail(worker.getException());
            }
            if (state == Worker.State.SUCCEEDED) {
                Object text = engine.executeScript("document.getElementById('probe').textContent");
                if (!"42".equals(text)) fail(new AssertionError(text));
                System.out.println("PASS web JavaScript updated the DOM to " + text);
                Platform.exit();
            }
        });
        engine.loadContent("<p id='probe'>0</p><script>"
                + "document.getElementById('probe').textContent = 6 * 7;</script>");
    }
}
