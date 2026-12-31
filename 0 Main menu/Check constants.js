//////////////////////////////////////////////////////////////////////////////
// FluoroMAP main menu - JAVA CONSTANT AUDIT
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Reads every Java constant and static the launcher touches and asserts that
// none of them come back `undefined`.
//
// ---------------------------------------------------------------------------
// WHY THIS EXISTS
//
// A constant a class only INHERITS from an interface does not resolve the same
// way on both script engines:
//
//     JFrame.DISPOSE_ON_CLOSE            Rhino: 2      Nashorn: undefined
//     WindowConstants.DISPOSE_ON_CLOSE   Rhino: 2      Nashorn: 2
//
// `undefined` reaches an int parameter as 0, and 0 is DO_NOTHING_ON_CLOSE - so
// setDefaultCloseOperation(JFrame.DISPOSE_ON_CLOSE) builds a window whose close
// button silently does nothing. No error. Compiles clean on both engines. It
// shipped, and it was found by clicking the X.
//
// Which engine answers a .js file is NOT fixed: Fiji
// ships Rhino and Nashorn both (Nashorn built into Java 8, and as the
// nashorn-core jar on Java 21), and Nashorn took the file. So this cannot be
// settled by picking an engine - it has to be checked
// against both. See IJM Book of Laws.md, "Running a macro from a script host".
//
// ---------------------------------------------------------------------------
// THE CONTROL IS NOT DECORATION
//
// The last thing checked is JFrame.DISPOSE_ON_CLOSE, which IS inherited-only and
// therefore MUST print `undefined` under Nashorn and `2` under Rhino. Without
// it, an audit that had stopped resolving anything at all would report a clean
// sweep - the failure and the pass both look like "nothing was undefined".
//
// ---------------------------------------------------------------------------
// RUN IT UNDER BOTH ENGINES after adding any new Java constant to the launcher,
// from 0 Main menu/. Fiji's Java 21 has no Nashorn of its own: the shell is the
// nashorn-core jar's org.openjdk.nashorn.tools.Shell, with the asm jars beside
// it (NCP), and FA must be in C:/ form for the two-path classpaths (verify.sh
// runs it this way, in its menu_checkers check):
//
//   FA=C:/path/to/Fiji; JRE=$FA/java/win64/<zulu...>/bin/java
//   NCP="$FA/jars/nashorn-core-15.6.jar;$FA/jars/asm-9.8.jar;$FA/jars/asm-commons-9.8.jar;$FA/jars/asm-tree-9.8.jar;$FA/jars/asm-util-9.8.jar;$FA/jars/asm-analysis-9.8.jar"
//   IJ=$FA/jars/ij-1.54p.jar        # the launcher touches ij.io.* too
//
//   "$JRE" -cp "$NCP;$IJ" org.openjdk.nashorn.tools.Shell "Check constants.js"
//   "$JRE" -cp "$FA/jars/rhino-1.7.14.jar;$IJ" \
//          org.mozilla.javascript.tools.shell.Main -f "Check constants.js"
//
// THIS FILE HAS TWO PASSES, BECAUSE ONE INSTRUMENT CANNOT ANSWER BOTH
// QUESTIONS.
//
//   Pass 1, `typeof value === "undefined"`, catches a CONSTANT a class only
//   INHERITS. That is the trap this file was built for and it still works.
//
//   Pass 2, `Class.forName`, catches a CLASS that is not on the classpath.
//   Pass 1 cannot: an unresolvable `Packages.a.b.C` comes back as a
//   JavaPackage OBJECT on both engines, not as undefined, and so does member
//   access on it.
//   Measured: run with
//   no ij.jar at all, this file reported `ok` for all four ij.* rows and
//   exited 0. Every pass-1 row naming a bare class is inert the same way, and
//   is kept only for the member it names.
//
// Add scijava-common, scijava-ui-swing and imagej-legacy to the classpath if
// you want pass 2 to find the console-silencing classes; without them it
// reports them absent, which is a tolerated state rather than a failure - the
// launcher silences the console inside try/catch precisely so that a build
// without them runs unchanged.
//
// Exits non-zero if a pass-1 value is undefined or a REQUIRED pass-2 class is
// absent, so it can be wired into a staging script - but note that a staging
// script can only run whichever engine it invokes, and the point is both.
//////////////////////////////////////////////////////////////////////////////

var Swing = Packages.javax.swing;
var Awt   = Packages.java.awt;

// Kept in the same order the launcher introduces them, so adding a widget and
// forgetting to add its constants here is visible as a gap rather than invisible.
var checks = [
	["Swing.WindowConstants.DISPOSE_ON_CLOSE", Swing.WindowConstants.DISPOSE_ON_CLOSE],
	["Swing.SwingConstants.LEFT",              Swing.SwingConstants.LEFT],
	["Swing.BoxLayout.Y_AXIS",                 Swing.BoxLayout.Y_AXIS],
	["Awt.BorderLayout.NORTH",                 Awt.BorderLayout.NORTH],
	["Awt.BorderLayout.CENTER",                Awt.BorderLayout.CENTER],
	["Awt.BorderLayout.SOUTH",                 Awt.BorderLayout.SOUTH],
	["Awt.BorderLayout.WEST",                  Awt.BorderLayout.WEST],
	["Awt.BorderLayout.EAST",                  Awt.BorderLayout.EAST],
	["Awt.Component.LEFT_ALIGNMENT",           Awt.Component.LEFT_ALIGNMENT],
	["Awt.Font.PLAIN",                         Awt.Font.PLAIN],
	["Awt.Cursor.WAIT_CURSOR",                 Awt.Cursor.WAIT_CURSOR],
	["Awt.Cursor.DEFAULT_CURSOR",              Awt.Cursor.DEFAULT_CURSOR],
	["Awt.Cursor.HAND_CURSOR",                 Awt.Cursor.HAND_CURSOR],
	["java.lang.Integer.MAX_VALUE",            Packages.java.lang.Integer.MAX_VALUE],
	["Awt.event.ActionListener",               Awt.event.ActionListener],
	["Swing.Box.createVerticalStrut",          Swing.Box.createVerticalStrut],
	// The drawn icons' constants (InfoIcon, GlyphIcon, MarkIcon, GutterIcon).
	// Swing.Icon is the interface the object-literal adapter implements; the
	// other three are what paintIcon draws with.
	["Swing.Icon",                             Swing.Icon],
	["Awt.RenderingHints.KEY_ANTIALIASING",    Awt.RenderingHints.KEY_ANTIALIASING],
	["Awt.RenderingHints.VALUE_ANTIALIAS_ON",  Awt.RenderingHints.VALUE_ANTIALIAS_ON],
	["Awt.BasicStroke",                        Awt.BasicStroke],
	["Swing.BorderFactory.createEmptyBorder",  Swing.BorderFactory.createEmptyBorder],
	["Awt.Cursor.getPredefinedCursor",         Awt.Cursor.getPredefinedCursor],
	["java.nio.charset.StandardCharsets.ISO_8859_1", Packages.java.nio.charset.StandardCharsets.ISO_8859_1],
	["java.lang.ProcessBuilder",               Packages.java.lang.ProcessBuilder],
	["java.nio.file.Files.readAllBytes",       Packages.java.nio.file.Files.readAllBytes],
	["java.util.ArrayList",                    Packages.java.util.ArrayList],
	["java.io.BufferedReader",                 Packages.java.io.BufferedReader],
	["java.io.InputStreamReader",              Packages.java.io.InputStreamReader],
	["Awt.Image.SCALE_SMOOTH",                 Awt.Image.SCALE_SMOOTH],
	["Swing.ImageIcon",                        Swing.ImageIcon],
	["Swing.SwingConstants.TOP",                Swing.SwingConstants.TOP],
	["Awt.GraphicsEnvironment",                Awt.GraphicsEnvironment],
	["Awt.GraphicsEnvironment.getLocalGraphicsEnvironment", Awt.GraphicsEnvironment.getLocalGraphicsEnvironment],
	["Swing.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER", Swing.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER],
	["Swing.ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED", Swing.ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED],
	["Awt.event.ComponentListener",             Awt.event.ComponentListener],
	["ij.io.DirectoryChooser",                 Packages.ij.io.DirectoryChooser],
	["ij.io.OpenDialog",                       Packages.ij.io.OpenDialog],
	["ij.io.OpenDialog.setDefaultDirectory",   Packages.ij.io.OpenDialog.setDefaultDirectory],
	["IJ.saveString",                          Packages.ij.IJ.saveString],
	/* The crash-marker prompt. Both are declared ON JOptionPane rather than
	 * inherited from an interface, which is what makes them safe to name this way
	 * - but that is a claim about the JDK, not something the launcher can check,
	 * so it is checked here like everything else.
	 *
	 * YES_OPTION is 0. A constant that resolved to `undefined` would compare
	 * unequal to every real answer and the resume would simply never fire - no
	 * error, and indistinguishable from an operator declining.
	 */
	["Swing.JOptionPane.YES_NO_OPTION",        Swing.JOptionPane.YES_NO_OPTION],
	["Swing.JOptionPane.YES_OPTION",           Swing.JOptionPane.YES_OPTION],
	["Swing.JOptionPane.showConfirmDialog",    Swing.JOptionPane.showConfirmDialog],
	["Swing.JOptionPane.showOptionDialog",     Swing.JOptionPane.showOptionDialog],
	["java.lang.reflect.Array.newInstance",    Packages.java.lang.reflect.Array.newInstance],
	["java.security.MessageDigest.getInstance", Packages.java.security.MessageDigest.getInstance],
	/* The "now run Setup" message raised after an experiment is chosen. Declared
	 * on JOptionPane too. A missing INFORMATION_MESSAGE would reach the int
	 * parameter as 0, which is ERROR_MESSAGE - the message would still appear,
	 * wearing the wrong icon, so nothing but this would catch it.
	 */
	["Swing.JOptionPane.INFORMATION_MESSAGE",  Swing.JOptionPane.INFORMATION_MESSAGE],
	["Swing.JOptionPane.showMessageDialog",    Swing.JOptionPane.showMessageDialog],
	/* Console silencing - see ConsoleSilence() in the launcher. The CLASSES
	 * these sit on are checked in pass 2; these rows catch only a member
	 * renamed on a class that IS present. */
	["Awt.Window.getWindows",                  Awt.Window.getWindows],
	["Swing.SwingUtilities.getWindowAncestor", Swing.SwingUtilities.getWindowAncestor],
	["Awt.event.WindowListener",               Awt.event.WindowListener],
	/* The cover a running step puts over the window - see BuildCover() */
	["Awt.event.MouseListener",                Awt.event.MouseListener],
	["Awt.event.MouseMotionListener",          Awt.event.MouseMotionListener],
	["java.lang.Class.forName",                Packages.java.lang.Class.forName],
	/* App server.js, which the launcher evaluates when an app link is clicked.
	 * File.separator is a static FIELD declared on File itself; the rest are
	 * statics its classes are reached through. The classes are in pass 2. */
	["java.io.File.separator",                 Packages.java.io.File.separator],
	["java.lang.System.getProperties",         Packages.java.lang.System.getProperties],
	["java.net.InetAddress.getByName",         Packages.java.net.InetAddress.getByName],
	["java.util.concurrent.Executors.newCachedThreadPool", Packages.java.util.concurrent.Executors.newCachedThreadPool],
	["java.util.concurrent.TimeUnit.SECONDS",  Packages.java.util.concurrent.TimeUnit.SECONDS],
	["java.util.concurrent.TimeUnit.MILLISECONDS", Packages.java.util.concurrent.TimeUnit.MILLISECONDS],
	["java.util.concurrent.TimeUnit.NANOSECONDS", Packages.java.util.concurrent.TimeUnit.NANOSECONDS],
	["java.lang.System.nanoTime",              Packages.java.lang.System.nanoTime],
	["java.nio.file.Files.copy",               Packages.java.nio.file.Files.copy],
	["com.sun.net.httpserver.HttpServer.create", Packages.com.sun.net.httpserver.HttpServer.create],
	/* Its save door: the token, the constant-time compare, the folder name read
	 * from the query, the byte buffer, and the grants' clock. TYPE is a static
	 * field declared on Byte itself. */
	["java.lang.reflect.Array.newInstance",    Packages.java.lang.reflect.Array.newInstance],
	["java.lang.Byte.TYPE",                    Packages.java.lang.Byte.TYPE],
	["java.security.MessageDigest.isEqual",    Packages.java.security.MessageDigest.isEqual],
	["java.net.URLDecoder.decode",             Packages.java.net.URLDecoder.decode],
	["java.lang.System.currentTimeMillis",     Packages.java.lang.System.currentTimeMillis],
	/* Its load door: a results file that is a link is not read. */
	["java.nio.file.Files.isSymbolicLink",    Packages.java.nio.file.Files.isSymbolicLink],
	/* The widgets drawn in Setup's materials. Every constant here
	 * is declared on the class it is read from - SwingConstants.CENTER on the
	 * interface itself, the stroke caps on BasicStroke, LEFT on FlowLayout -
	 * which is the claim these rows check. The bare classes and interfaces are
	 * in pass 2, where a missing one would actually show.
	 */
	["Awt.Font.BOLD",                          Awt.Font.BOLD],
	["Swing.SwingConstants.CENTER",            Swing.SwingConstants.CENTER],
	["Swing.BoxLayout.X_AXIS",                 Swing.BoxLayout.X_AXIS],
	["Awt.FlowLayout.LEFT",                    Awt.FlowLayout.LEFT],
	["Awt.BasicStroke.CAP_ROUND",              Awt.BasicStroke.CAP_ROUND],
	["Awt.BasicStroke.JOIN_ROUND",             Awt.BasicStroke.JOIN_ROUND],
	["Swing.BorderFactory.createLineBorder",   Swing.BorderFactory.createLineBorder],
	["Swing.BorderFactory.createTitledBorder", Swing.BorderFactory.createTitledBorder],
	["Swing.BorderFactory.createCompoundBorder", Swing.BorderFactory.createCompoundBorder],
	["Swing.Box.createHorizontalStrut",        Swing.Box.createHorizontalStrut],
	["Swing.Box.createVerticalGlue",           Swing.Box.createVerticalGlue],
	["Swing.Box.createHorizontalGlue",         Swing.Box.createHorizontalGlue],
	/* StartNewExperiment's warning, and Repeat analysis.js's messages. Declared
	 * on JOptionPane, like INFORMATION_MESSAGE above. */
	["Swing.JOptionPane.WARNING_MESSAGE",      Swing.JOptionPane.WARNING_MESSAGE],
	/* Repeat analysis.js, which the launcher evaluates when its card is pressed
	 * or its crash marker is found. The rename that makes each write whole:
	 * both options are constants of the StandardCopyOption enum itself. */
	["java.nio.file.Files.move",               Packages.java.nio.file.Files.move],
	["java.nio.file.StandardCopyOption.ATOMIC_MOVE", Packages.java.nio.file.StandardCopyOption.ATOMIC_MOVE],
	["java.nio.file.StandardCopyOption.REPLACE_EXISTING", Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING],
	["java.nio.charset.StandardCharsets.UTF_8", Packages.java.nio.charset.StandardCharsets.UTF_8],
	["java.lang.System.getProperty",           Packages.java.lang.System.getProperty],
	["java.lang.System.clearProperty",         Packages.java.lang.System.clearProperty],
	/* Its progress window, a copy of the step list's (Options sheet.js): never
	 * closed by its own button, drawn into an image, raised by the focus
	 * manager. DO_NOTHING_ON_CLOSE is read off WindowConstants, its declaring
	 * interface, for the reason the header gives. */
	["Swing.WindowConstants.DO_NOTHING_ON_CLOSE", Swing.WindowConstants.DO_NOTHING_ON_CLOSE],
	["Awt.image.BufferedImage.TYPE_INT_RGB",   Awt.image.BufferedImage.TYPE_INT_RGB],
	["Awt.RenderingHints.KEY_TEXT_ANTIALIASING", Awt.RenderingHints.KEY_TEXT_ANTIALIASING],
	["Awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON", Awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON],
	["Awt.KeyboardFocusManager.getCurrentKeyboardFocusManager", Awt.KeyboardFocusManager.getCurrentKeyboardFocusManager],
	["Awt.GraphicsEnvironment.isHeadless",     Awt.GraphicsEnvironment.isHeadless],
	["Swing.SwingUtilities.invokeLater",       Swing.SwingUtilities.invokeLater],
	["Swing.SwingUtilities.invokeAndWait",     Swing.SwingUtilities.invokeAndWait]
];

var bad = 0;
for (var i = 0; i < checks.length; i++) {
	var name = checks[i][0], value = checks[i][1];
	if (typeof value === "undefined" || value === null) {
		print("  UNDEFINED  " + name);
		bad++;
	} else {
		print("  ok         " + name);
	}
}

/* ---------------------------------------------------------------------------
 * PASS 2 - DOES THE CLASS EXIST AT ALL
 *
 * THE PASS ABOVE CANNOT ANSWER THIS, AND USED TO CLAIM IT COULD. An
 * unresolvable `Packages.a.b.C` is not undefined and is not null: BOTH engines
 * hand back a JavaPackage object, and so does member access on it.
 *
 *     typeof Packages.no.such.pkg.Klass            -> "object"   both engines
 *     typeof Packages.no.such.pkg.Klass.someStatic -> "object"   both engines
 *
 * The consequence was demonstrated on this very file:
 * run with NO ij.jar on the classpath it reported `ok` for all four ij.* rows
 * and exited 0, while its own header promised "a wall of failures". Every row
 * in pass 1 that names a bare CLASS rather than a constant is inert in the
 * same way. Pass 1 still does the job it was built for - a constant a class
 * only INHERITS really does come back undefined - but "the class is present"
 * is a different question and needs a different instrument.
 *
 * Class.forName is that instrument: it throws when the class is absent, which
 * is a fact neither engine can paper over.
 * ------------------------------------------------------------------------ */

// [name, required]. Required classes count toward the exit code. The console
// ones do not: the launcher silences the console inside try/catch and is meant
// to run unchanged on a build that has no SciJava context at all, so their
// absence is a supported state rather than a fault. They are still printed,
// because "absent" and "present" are different worlds to debug in.
var classes = [
	["java.awt.Window",                          true],
	["java.awt.Frame",                           true],
	["java.awt.event.WindowListener",            true],
	["java.awt.event.ActionListener",            true],
	["java.awt.event.ComponentListener",         true],
	["javax.swing.JFrame",                       true],
	["javax.swing.Icon",                         true],
	// The UI every button is drawn with, the two
	// interfaces built from object literals, and what they hand back
	["javax.swing.plaf.basic.BasicButtonUI",     true],
	["javax.swing.border.Border",                true],
	["javax.swing.border.TitledBorder",          true],
	["java.awt.event.MouseListener",             true],
	["java.awt.event.MouseMotionListener",       true],
	["java.awt.Insets",                          true],
	["java.awt.FlowLayout",                      true],
	["javax.swing.ImageIcon",                    true],
	["java.awt.BasicStroke",                     true],
	["java.awt.Polygon",                         true],
	["java.awt.GraphicsEnvironment",             true],
	["java.lang.ProcessBuilder",                 true],
	["java.util.ArrayList",                      true],
	["java.io.BufferedReader",                   true],
	["java.io.InputStreamReader",                true],
	["ij.IJ",                                    true],
	["ij.io.DirectoryChooser",                   true],
	["ij.io.OpenDialog",                         true],
	/* App server.js. The HTTP server is in rt.jar on Java 8 and in the
	 * jdk.httpserver module from Java 9, which a full JDK carries and a JRE
	 * trimmed by jlink need not. Required: without it neither app opens. */
	["com.sun.net.httpserver.HttpServer",        true],
	["com.sun.net.httpserver.HttpHandler",       true],
	["java.net.InetSocketAddress",               true],
	["java.util.concurrent.ThreadFactory",       true],
	["java.util.HashMap",                        true],
	// Its save door. Required: without them Measurement processing could not
	// open, since AppUrl evaluates the whole file.
	["java.util.concurrent.ConcurrentHashMap",   true],
	["java.security.SecureRandom",               true],
	["java.security.MessageDigest",              true],
	["java.util.zip.ZipInputStream",             true],
	["java.io.FileOutputStream",                 true],
	["java.net.URLDecoder",                      true],
	["java.util.concurrent.ThreadPoolExecutor",  true],
	["java.util.concurrent.LinkedBlockingQueue", true],
	["java.util.concurrent.locks.ReentrantLock", true],
	// Its load door, which reads a results file. Required, as above.
	["java.io.FileInputStream",                 true],
	/* Repeat analysis.js: the rename and copy (CopyOption is built as an array
	 * by name), its progress window and closing report, and the classes
	 * Options sheet.js, which it evaluates for the start window and the
	 * checkpoint, waits with. Required: without them the button cannot run. */
	["java.nio.file.CopyOption",                 true],
	["java.nio.file.StandardCopyOption",         true],
	["javax.swing.Timer",                        true],
	["javax.swing.JTextArea",                    true],
	["java.awt.Toolkit",                         true],
	["java.awt.datatransfer.StringSelection",    true],
	["javax.swing.JScrollPane",                  true],
	["java.awt.image.BufferedImage",             true],
	["java.awt.KeyboardFocusManager",            true],
	["java.util.concurrent.CountDownLatch",      true],
	["java.util.concurrent.atomic.AtomicReference", true],
	// Console silencing. Absent outside Fiji, and that is fine.
	["net.imagej.legacy.IJ1Helper",              false],
	["org.scijava.ui.UIService",                 false],
	["org.scijava.ui.swing.console.SwingConsolePane", false]
];

print("");
print("PASS 2 - class existence, via Class.forName");
var missing = 0;
for (var c = 0; c < classes.length; c++) {
	var cname = classes[c][0], required = classes[c][1];
	var found = true;
	try { java.lang.Class.forName(cname); } catch (e) { found = false; }
	if (found)          print("  present    " + cname);
	else if (required) { print("  ABSENT     " + cname + "   (required)"); missing++; }
	else                print("  absent     " + cname + "   (install-dependent, tolerated)");
}

/* The control for pass 2, and it is not decoration either. A Class.forName that
 * had stopped throwing - a security manager swallowing it, a classloader that
 * answers everything - would report every class present, and a clean sweep and
 * a broken instrument would look identical.
 */
var bogusThrew = false;
try { java.lang.Class.forName("no.such.pkg.DefinitelyNotAClass"); }
catch (e) { bogusThrew = true; }
print("");
print("control - Class.forName on a class that cannot exist threw: " + bogusThrew);
print("          MUST be true. False means pass 2 is not testing anything.");
if (!bogusThrew) missing++;

print("");
print(missing + " required classes absent of " + classes.length + " checked");

var control = Swing.JFrame.DISPOSE_ON_CLOSE;
print("");
print("control - JFrame.DISPOSE_ON_CLOSE, inherited-only: " + control);
print("          expect `undefined` on Nashorn, `2` on Rhino.");
print("          Anything else means this audit is not testing what it claims.");
print("");
print(bad + " undefined of " + checks.length);
if (bad > 0 || missing > 0) quit(1);
