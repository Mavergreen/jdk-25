// spec: PORT.md R61. Exercise the controls through the AppKit accessibility API.
import java.awt.EventQueue;
import java.awt.GraphicsEnvironment;
import javax.swing.*;

public class SwingAX {
    private static native String probe(int phase);

    public static void main(String[] args) throws Exception {
        if (GraphicsEnvironment.isHeadless()) {
            System.err.println("SKIP SwingAX needs an Aqua session");
            System.exit(77);
        }
        boolean focus = !Boolean.getBoolean("swingax.locked");
        var frame = new JFrame("SwingAX");
        try {
            EventQueue.invokeAndWait(() -> {
                var panel = new JPanel();
                var field = new JTextField("Mavericks", 12);
                var label = new JLabel("Your name:");
                label.setLabelFor(field);
                var button = new JButton("Say hello");
                var result = new JLabel("Waiting");
                button.addActionListener(e -> result.setText("Hello, " + field.getText()));
                panel.add(label);
                panel.add(field);
                panel.add(button);
                panel.add(result);
                panel.add(new JPasswordField("hidden", 8));
                frame.add(panel);
                frame.pack();
                frame.setVisible(true);
                field.requestFocusInWindow();
            });
            System.load(args[0]);
            if (focus) java.awt.Desktop.getDesktop().requestForeground(true);
            for (int phase : focus ? new int[]{0, 1, 2} : new int[]{3, 2}) {
                long deadline = System.nanoTime() + 5_000_000_000L;
                String problem;
                while ((problem = probe(phase)) != null) {
                    if (System.nanoTime() >= deadline) throw new AssertionError(problem);
                    Thread.sleep(100);
                }
            }
            System.out.println("PASS: SwingAX labels, field, button, secure subrole, updated text"
                    + (focus ? ", focus" : " (focus skipped on locked desktop)"));
        } finally {
            EventQueue.invokeAndWait(frame::dispose);
        }
    }
}
