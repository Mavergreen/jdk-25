// spec: PORT.md R63. Stop at the native loop's input. Never call print or submit a job.
import java.awt.print.PrinterException;
import java.awt.print.PrinterJob;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.nio.file.Path;
import javax.print.PrintService;
import javax.print.attribute.HashPrintRequestAttributeSet;
import javax.print.attribute.PrintRequestAttributeSet;
import javax.print.attribute.standard.Destination;

public class PrintDestination {
    public static void main(String[] args) throws Exception {
        var job = PrinterJob.getPrinterJob();
        var type = job.getClass();
        var service = type.getSuperclass().getDeclaredField("myService");
        var set = type.getDeclaredMethod("setAttributes", PrintRequestAttributeSet.class);
        var get = type.getDeclaredMethod("getDestinationFile");
        service.setAccessible(true);
        set.setAccessible(true);
        get.setAccessible(true);
        var path = Path.of("file with spaces.pdf").toAbsolutePath();
        var attrs = new HashPrintRequestAttributeSet();
        attrs.add(new Destination(path.toUri()));
        for (boolean supports : new boolean[]{true, false}) {
            var stub = Proxy.newProxyInstance(PrintService.class.getClassLoader(),
                    new Class<?>[]{PrintService.class}, (proxy, method, arguments) -> switch (method.getName()) {
                        case "isAttributeValueSupported" -> supports && arguments[0] instanceof Destination;
                        case "isAttributeCategorySupported" -> false;
                        case "createPrintJob" -> throw new AssertionError("attempted to print");
                        default -> null;
                    });
            service.set(job, stub);
            try {
                set.invoke(job, attrs);
                if (!supports) throw new AssertionError("unsupported destination silently discarded");
                if (!path.toString().equals(get.invoke(job))) throw new AssertionError("lost destination");
            } catch (InvocationTargetException e) {
                if (supports || !(e.getCause() instanceof PrinterException)) throw e;
            }
            set.invoke(job, new HashPrintRequestAttributeSet());
            if (get.invoke(job) != null) throw new AssertionError("destination leaked into next job");
        }
        System.out.println("PASS file destination retained or explicitly refused");
    }
}
