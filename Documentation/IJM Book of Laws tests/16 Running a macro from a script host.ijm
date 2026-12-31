// IJM Book of Laws tests: Running a macro from a script host. One check per [TESTED]
// entry, named by the slug of its heading. The format and the assertions:
// run.ijm, lib.ijm.
//
// The host is a script run by eval("script") inside the check. It calls
// IJ.runMacroFile on a child macro the check writes to the temp folder, and
// the child reports through system properties. A child that exits, fails or
// is aborted leaves Interpreter.instance null in the check (Interpreter.run
// puts it back only after a normal end); child.js restores it after the check.

//// ij-runmacrofile-is-synchronous-and-runs-the-macro-on-the-calling-thread
// the child writes its thread's name to a file; the host looks for the file as the call returns
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 thread";
File.saveString("t = call('java.lang.Thread.currentThread'); File.saveString(t, '" + p + ".txt');", p + ".ijm");
r = eval("script", "var me = '' + java.lang.Thread.currentThread();"
	+ "Packages.ij.IJ.runMacroFile('" + p + ".ijm', '');"
	+ "var f = new java.io.File('" + p + ".txt');"
	+ "var t = f.exists() ? ('' + Packages.ij.IJ.openAsString(f.getPath())).trim() : 'no file';"
	+ "t == me ? 'on disk, same thread' : 'child ' + t + ', host ' + me;");
Same(r, "on disk, same thread");
q = File.delete(p + ".ijm");
q = File.delete(p + ".txt");

//// a-child-s-exit-stops-the-child-and-returns-to-the-caller-it-does-not-propagate
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 exit ";
Def = "function M(s) { m = call('java.lang.System.getProperty', 'ijmtest16.m'); q = call('java.lang.System.setProperty', 'ijmtest16.m', m + s); }\n";
File.saveString(Def + "M('A'); exit(); M('B');", p + "1.ijm");
File.saveString(Def + "M('C'); M('D');", p + "2.ijm");
q = call("java.lang.System.setProperty", "ijmtest16.m", "");
r = eval("script", "var S = java.lang.System; var t0 = S.currentTimeMillis();"
	+ "Packages.ij.IJ.runMacroFile('" + p + "1.ijm', '');"
	+ "var el = S.currentTimeMillis() - t0;"
	+ "Packages.ij.IJ.runMacroFile('" + p + "2.ijm', '');"
	+ "S.getProperty('ijmtest16.m') + (el < 1000 ? ', back at once' : ', back after ' + el + ' ms');");
// A ran and B did not, the host ran on, and the next child ran to its end
Same(r, "ACD, back at once");
q = File.delete(p + "1.ijm");
q = File.delete(p + "2.ijm");

//// ij-runmacrofile-returns-aborted-for-exit-and-for-an-error-alike
// a return value, no return, exit(), a runtime error and a parse error, in that order
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 ends ";
File.saveString("return 'done';", p + "1.ijm");
File.saveString("x = 1;", p + "2.ijm");
File.saveString("exit();", p + "3.ijm");
File.saveString("x = NeverDeclared16;", p + "4.ijm");
File.saveString("x = ;", p + "5.ijm");
r = eval("script", "var o = [];"
	+ "for (var i = 1; i <= 5; i++) o.push('' + Packages.ij.IJ.runMacroFile('" + p + "' + i + '.ijm', ''));"
	+ "o.join(', ');");
Same(r, "done, null, [aborted], [aborted], [aborted]");
for (i = 1; i <= 5; i++) q = File.delete(p + i + ".ijm");

//// an-abort-interpreter-abort-what-escape-calls-returns-null-like-a-macro-that-returns-nothing
// the child waits 50 ms at a time for 5 s, as the entry's test did; a thread aborts it once it is
// running, as Escape would. (Aborted in a loop with no wait, it can run on, or spin for ever.)
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 abort ";
File.saveString("q = call('java.lang.System.setProperty', 'ijmtest16.m', 'A'); for (k = 0; k < 100; k++) wait(50); q = call('java.lang.System.setProperty', 'ijmtest16.m', 'AB');", p + "1.ijm");
File.saveString("x = 1;", p + "2.ijm");
q = call("java.lang.System.setProperty", "ijmtest16.m", "");
r = eval("script", "var S = java.lang.System; var I = Packages.ij.macro.Interpreter; var mine = I.getInstance();"
	+ "var th = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " for (var k = 0; k < 500 && S.getProperty('ijmtest16.m') != 'A'; k++) java.lang.Thread.sleep(10);"
	+ " java.lang.Thread.sleep(200);"
	+ " if (I.getInstance() != null && I.getInstance() != mine) I.abort(); } }));"
	+ "th.start(); var t0 = S.currentTimeMillis();"
	+ "var r1 = Packages.ij.IJ.runMacroFile('" + p + "1.ijm', ''); var el = S.currentTimeMillis() - t0; th.join();"
	+ "var r2 = Packages.ij.IJ.runMacroFile('" + p + "2.ijm', '');"
	+ "r1 + ', ' + S.getProperty('ijmtest16.m') + (el < 4000 ? ', cut short' : ', ran on') + '; no return: ' + r2;");
Same(r, "null, A, cut short; no return: null");
q = File.delete(p + "1.ijm");
q = File.delete(p + "2.ijm");

//// interpreter-getinstance-done-is-true-after-every-ending
// each child puts its interpreter, read in an eval on its own thread, in ImageJ's object
// store and notes done() as it starts; endings: a normal end, exit(), exit("message"), a
// runtime error, an abort (as in the check above)
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 done ";
Keep = "s = eval('script', 'var I = Packages.ij.macro.Interpreter.getInstance(); Packages.ij.IJ.setProperty(\"ijmtest16.it\", I); \"\" + I.done();'); q = call('java.lang.System.setProperty', 'ijmtest16.m', s);\n";
Ends = newArray("x = 1;", "exit();", "exit('ijmtest 16');", "x = NeverDeclared16;", "for (k = 0; k < 100; k++) wait(50);");
for (i = 0; i < 5; i++) File.saveString(Keep + Ends[i], p + i + ".ijm");
Watch("Macro", "");
r = eval("script", "var S = java.lang.System; var IJ = Packages.ij.IJ; var I = Packages.ij.macro.Interpreter; var mine = I.getInstance(); var o = [];"
	+ "var ab = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " for (var k = 0; k < 500 && S.getProperty('ijmtest16.m') == ''; k++) java.lang.Thread.sleep(10);"
	+ " java.lang.Thread.sleep(200); if (I.getInstance() != null && I.getInstance() != mine) I.abort(); } }));"
	+ "for (var i = 0; i < 5; i++) {"
	+ " S.setProperty('ijmtest16.m', ''); IJ.setProperty('ijmtest16.it', null);"
	+ " if (i == 4) ab.start();"
	+ " IJ.runMacroFile('" + p + "' + i + '.ijm', '');"
	+ " var it = IJ.getProperty('ijmtest16.it');"
	+ " o.push(S.getProperty('ijmtest16.m') + ' then ' + (it == null ? 'none' : it == mine ? 'the host' : it.done())); }"
	+ "ab.join(); IJ.setProperty('ijmtest16.it', null); o.join(', ');");
w = Watched();
Same(r, "false then true, false then true, false then true, false then true, false then true");
for (i = 0; i < 5; i++) q = File.delete(p + i + ".ijm");

//// exit-inside-batch-mode-does-not-leak-batch-mode [windows]
// with no ImageJ instance every child starts in batch mode, so the rule needs one
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 batch.ijm";
File.saveString("setBatchMode(true); newImage('ijmtest 16', '8-bit black', 8, 8, 1); n = nImages; b = is('Batch Mode'); q = call('java.lang.System.setProperty', 'ijmtest16.m', 'batch ' + b + ', images ' + n); exit();", p);
q = call("java.lang.System.setProperty", "ijmtest16.m", "");
r = eval("script", "var I = Packages.ij.macro.Interpreter; var before = I.isBatchMode();"
	+ "Packages.ij.IJ.runMacroFile('" + p + "', '');"
	+ "'batch ' + before + ' then ' + I.isBatchMode() + ', images ' + Packages.ij.WindowManager.getImageCount() + ', hidden ' + I.getBatchModeImageCount();");
m = call("java.lang.System.getProperty", "ijmtest16.m");
Same(m, "batch 1, images 1");
Same(r, "batch false then false, images 0, hidden 0");
q = File.delete(p);

//// exit-message-blocks-on-its-dialog [windows]
// a watcher answers the child's message 1.5 s after it shows; a bare exit() is the control
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 message ";
File.saveString("exit('ijmtest 16: answered by the check');", p + "1.ijm");
File.saveString("exit();", p + "2.ijm");
r = eval("script", "var S = java.lang.System; var seen = 'no dialog';"
	+ "var w = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " for (var k = 0; k < 400 && seen == 'no dialog'; k++) { var ws = java.awt.Window.getWindows();"
	+ "  for (var j = 0; j < ws.length; j++) if (ws[j].isShowing() && ws[j] instanceof java.awt.Dialog && ws[j].getTitle() == 'Macro') {"
	+ "   seen = 'dialog Macro'; java.lang.Thread.sleep(1500); ws[j].dispose(); break; }"
	+ "  java.lang.Thread.sleep(25); } } }));"
	+ "w.start(); var t0 = S.currentTimeMillis();"
	+ "var r1 = Packages.ij.IJ.runMacroFile('" + p + "1.ijm', ''); var el1 = S.currentTimeMillis() - t0; w.join();"
	+ "t0 = S.currentTimeMillis(); Packages.ij.IJ.runMacroFile('" + p + "2.ijm', ''); var el2 = S.currentTimeMillis() - t0;"
	+ "r1 + ', ' + seen + (el1 >= 1400 ? ', held until answered' : ', back after ' + el1 + ' ms')"
	+ " + (el2 < 1000 ? ', bare exit at once' : ', bare exit after ' + el2 + ' ms');");
Same(r, "[aborted], dialog Macro, held until answered, bare exit at once");
q = File.delete(p + "1.ijm");
q = File.delete(p + "2.ijm");

//// eval-script-runs-on-the-calling-macro-s-thread
t = call("java.lang.Thread.currentThread");
s = eval("script", "'' + java.lang.Thread.currentThread();");
Same(s, t);
// a child macro's eval answers on its host's thread too
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 eval thread.ijm";
File.saveString("s = eval('script', 'java.lang.System.setProperty(\"ijmtest16.m\", \"\" + java.lang.Thread.currentThread());');", p);
r = eval("script", "Packages.ij.IJ.runMacroFile('" + p + "', ''); '' + java.lang.System.getProperty('ijmtest16.m');");
Same(r, t);
q = File.delete(p);

//// the-second-argument-of-ij-runmacrofile-path-arg-is-the-macro-s-getargument-and-nothing-else
// spaces, a pipe and an option-like key arrive whole, and become no dialog options
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 argument.ijm";
File.saveString("a = getArgument(); o = eval('script', '\"\" + Packages.ij.Macro.getOptions();'); q = call('java.lang.System.setProperty', 'ijmtest16.m', a + ' / ' + o);", p);
r = eval("script", "Packages.ij.Macro.setOptions(null);"
	+ "Packages.ij.IJ.runMacroFile('" + p + "', 'C:/a b/c  d.tif|x=1');"
	+ "'' + java.lang.System.getProperty('ijmtest16.m');");
Same(r, "C:/a b/c  d.tif|x=1 / null");
q = File.delete(p);

//// a-macro-started-from-a-swing-callback-must-go-on-its-own-thread [display]
// a 50 ms javax.swing.Timer counts on the event thread while a child runs from a button's
// callback, there and then on a thread of its own; the second child waits for a user,
// played by a watcher that closes the dialog 1.5 s after it shows
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 16 callback ";
File.saveString("t0 = getTime(); while (getTime() - t0 < 1500) x = 1;", p + "busy.ijm");
File.saveString("waitForUser('ijmtest 16', 'Closed by the check'); q = call('java.lang.System.setProperty', 'ijmtest16.m', 'past it');", p + "wait.ijm");
q = call("java.lang.System.setProperty", "ijmtest16.m", "");
r = eval("script", "var IJ = Packages.ij.IJ; var n = new java.util.concurrent.atomic.AtomicInteger(0);"
	+ "var timer = new javax.swing.Timer(50, new java.awt.event.ActionListener({ actionPerformed: function (e) { n.incrementAndGet(); } }));"
	+ "var during = -1; var b = new javax.swing.JButton('run');"
	+ "b.addActionListener(new java.awt.event.ActionListener({ actionPerformed: function (e) {"
	+ " var n0 = n.get(); IJ.runMacroFile('" + p + "busy.ijm', ''); during = n.get() - n0; } }));"
	+ "timer.start();"
	+ "javax.swing.SwingUtilities.invokeAndWait(new java.lang.Runnable({ run: function () { b.doClick(); } }));"
	+ "var w = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " for (var k = 0; k < 1200; k++) { var ws = java.awt.Window.getWindows();"
	+ "  for (var j = 0; j < ws.length; j++) if (ws[j].isShowing() && ws[j] instanceof Packages.ij.gui.WaitForUserDialog) {"
	+ "   java.lang.Thread.sleep(1500); ws[j].close(); return; }"
	+ "  java.lang.Thread.sleep(25); } } }));"
	+ "w.start(); var n1 = n.get();"
	+ "var m = new java.lang.Thread(new java.lang.Runnable({ run: function () { IJ.runMacroFile('" + p + "wait.ijm', ''); } }));"
	+ "m.start(); m.join(); var beside = n.get() - n1; timer.stop(); w.join();"
	+ "'on the event thread ' + during + ' ticks; beside it ' + (beside >= 10 ? 'ticking' : beside + ' ticks')"
	+ " + ', ' + java.lang.System.getProperty('ijmtest16.m');");
Same(r, "on the event thread 0 ticks; beside it ticking, past it");
q = File.delete(p + "busy.ijm");
q = File.delete(p + "wait.ijm");

//// a-script-host-window-is-a-swing-window-with-swing-s-rules [display]
// four of its rules; the viewport and resize advice and the focus rule (GUI) are not here
// HTML: a div wraps at its width and reports more; a table reports its width plus the insets
r = eval("script", "var txt = 'The quick brown fox jumps over the lazy dog and keeps on running far past the edge';"
	+ "function W(h) { var b = new javax.swing.JButton('<html>' + h + '</html>'); var i = b.getInsets(); var d = b.getPreferredSize();"
	+ " return [d.width - i.left - i.right, d.height]; }"
	+ "var plain = W(txt); var div = W(\"<div style='width:252px'>\" + txt + '</div>');"
	+ "var tab = W('<table width=252 cellpadding=0 cellspacing=0><tr><td>' + txt + '</td></tr></table>');"
	+ "(div[1] > plain[1] ? 'div wraps' : 'div one line') + (div[0] > 252 ? ' and reports more' : ' at ' + div[0]) + ', table ' + tab[0];");
Same(r, "div wraps and reports more, table 252");
// a script is not on the event dispatch thread
r = eval("script", "'' + javax.swing.SwingUtilities.isEventDispatchThread();");
Same(r, "false");
// setVisible(true) queues componentResized: shown on the event thread, it has not run by
// the next line, and has 300 ms later
r = eval("script", "var n = new java.util.concurrent.atomic.AtomicInteger(0); var EDT = javax.swing.SwingUtilities; var f = null; var next = -1;"
	+ "EDT.invokeAndWait(new java.lang.Runnable({ run: function () {"
	+ " f = new javax.swing.JFrame('ijmtest 16'); f.setFocusableWindowState(false); f.setAutoRequestFocus(false); f.setBounds(40, 40, 200, 80);"
	+ " f.addComponentListener(new java.awt.event.ComponentAdapter({ componentResized: function (e) { n.incrementAndGet(); } }));"
	+ " f.setVisible(true); next = n.get(); } }));"
	+ "java.lang.Thread.sleep(300); var later = n.get();"
	+ "EDT.invokeAndWait(new java.lang.Runnable({ run: function () { f.dispose(); } }));"
	+ "'at the next line ' + (next > 0 ? 'fired' : 'not yet') + ', later ' + (later > 0 ? 'fired' : 'never');");
Same(r, "at the next line not yet, later fired");
// shown from the script's own thread, which then spins 500 ms: the listener runs on the event
// thread while that code is still running (when within the 500 ms is not asserted)
r = eval("script", "var EDT = javax.swing.SwingUtilities, S = java.lang.System; var at = new java.util.concurrent.atomic.AtomicLong(-1); var where = 'not run';"
	+ "var f = new javax.swing.JFrame('ijmtest 16 off'); f.setFocusableWindowState(false); f.setAutoRequestFocus(false); f.setBounds(40, 40, 200, 80);"
	+ "f.addComponentListener(new java.awt.event.ComponentAdapter({ componentResized: function (e) {"
	+ " if (at.compareAndSet(-1, S.nanoTime())) where = EDT.isEventDispatchThread() ? 'on the event thread' : 'elsewhere'; } }));"
	+ "var t0 = S.nanoTime(); f.setVisible(true); while (S.nanoTime() - t0 < 500000000) {} var during = at.get();"
	+ "EDT.invokeAndWait(new java.lang.Runnable({ run: function () { f.dispose(); } }));"
	+ "(EDT.isEventDispatchThread() ? 'shown on' : 'shown off') + ' the event thread, ran ' + where + (during >= 0 ? ' within the 500 ms' : ', not within the 500 ms');");
Same(r, "shown off the event thread, ran on the event thread within the 500 ms");
// doClick runs the listeners at once, on the calling thread, with nothing shown
r = eval("script", "var th = 'not run'; var b = new javax.swing.JButton('x');"
	+ "b.addActionListener(new java.awt.event.ActionListener({ actionPerformed: function (e) { th = '' + java.lang.Thread.currentThread(); } }));"
	+ "b.doClick(); th == '' + java.lang.Thread.currentThread() ? 'ran here' : th;");
Same(r, "ran here");

//// a-dialog-a-macro-cannot-build-built-from-script-inside-the-macro [display]
// a NonBlockingGenericDialog with a Swing panel between ordinary fields; half a second after
// it shows, a watcher thread picks B, ticks the Swing box (its listener notes its thread) and presses OK
Build = "var gd = new Packages.ij.gui.NonBlockingGenericDialog('ijmtest 16 dialog');"
	+ "gd.addChoice('Method', ['A', 'B'], 'A');"
	+ "var box = new javax.swing.JCheckBox('Measure', false); var onEdt = 'listener not run';"
	+ "box.addActionListener(new java.awt.event.ActionListener({ actionPerformed: function (e) {"
	+ " onEdt = javax.swing.SwingUtilities.isEventDispatchThread() ? 'listener on the event thread' : 'listener elsewhere'; } }));"
	+ "var sw = new javax.swing.JPanel(); sw.add(box); var awt = new java.awt.Panel(); awt.add(sw); gd.addPanel(awt);"
	+ "gd.addMessage('below the panel');";
r = eval("script", Build + "var EDT = javax.swing.SwingUtilities;"
	+ "var w = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " for (var k = 0; k < 1200 && !gd.isShowing(); k++) java.lang.Thread.sleep(25);"
	+ " java.lang.Thread.sleep(500);"
	+ " EDT.invokeAndWait(new java.lang.Runnable({ run: function () { gd.getChoices().get(0).select('B'); box.doClick(); } }));"
	+ " var ok = gd.getButtons()[0];"
	+ " EDT.invokeLater(new java.lang.Runnable({ run: function () {"
	+ "  gd.actionPerformed(new java.awt.event.ActionEvent(ok, java.awt.event.ActionEvent.ACTION_PERFORMED, 'OK')); } })); } }));"
	+ "w.start(); var t0 = java.lang.System.currentTimeMillis(); gd.showDialog(); var el = java.lang.System.currentTimeMillis() - t0;"
	+ "(el >= 450 ? 'held' : 'back after ' + el + ' ms') + (gd.wasCanceled() ? ', canceled' : '') + ', choice ' + gd.getNextChoice() + ', box ' + box.isSelected() + ', ' + onEdt;");
Same(r, "held, choice B, box true, listener on the event thread");
// an option string answers the dialog's own field and never the script's component
q = call("ij.Macro.setOptions", "method=B measure");
r = eval("script", Build + "gd.showDialog(); 'choice ' + gd.getNextChoice() + ', box ' + box.isSelected();");
q = call("ij.Macro.setOptions", "");
Same(r, "choice B, box false");
// A modeless JDialog shown with invokeAndWait, the macro's thread parked on a CountDownLatch. While
// it is parked a helper runs work on the event thread, reads whether the image window is blocked
// by a modal dialog, and sends it a wheel event, which steps its slice; then it releases the latch.
// The image needs a window, so an ImageJ instance
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
if (inst == "true") {
	newImage("ijmtest 16 stack", "8-bit ramp", 160, 120, 4);
	id = getImageID();
	r = eval("script", "var EDT = javax.swing.SwingUtilities, S = java.lang.System, P = Packages.ij.Prefs; var imp = Packages.ij.WindowManager.getImage(" + id + "); var win = imp.getWindow();"
		+ "var scroll = P.mouseWheelStackScrolling; P.mouseWheelStackScrolling = true; var latch = new java.util.concurrent.CountDownLatch(1); var dlg = null; var seen = 'helper did not run';"
		+ "EDT.invokeAndWait(new java.lang.Runnable({ run: function () { dlg = new javax.swing.JDialog(); dlg.setTitle('ijmtest 16 latch'); dlg.setModal(false);"
		+ " dlg.setFocusableWindowState(false); dlg.setAutoRequestFocus(false); dlg.getContentPane().add(new javax.swing.JLabel('parked')); dlg.pack(); dlg.setLocation(60, 60); dlg.setVisible(true); } }));"
		+ "var helper = new java.lang.Thread(new java.lang.Runnable({ run: function () { try { java.lang.Thread.sleep(300); var before = imp.getCurrentSlice(), ran = 0, blocked = 'unreadable';"
		+ " try { var mb = java.lang.Class.forName('java.awt.Window').getDeclaredMethod('isModalBlocked'); mb.setAccessible(true); blocked = '' + mb.invoke(win); } catch (e) { }"
		+ " EDT.invokeAndWait(new java.lang.Runnable({ run: function () { ran = 1;"
		+ "  win.dispatchEvent(new java.awt.event.MouseWheelEvent(win, java.awt.event.MouseEvent.MOUSE_WHEEL, S.currentTimeMillis(), 0, 50, 50, 0, false, java.awt.event.MouseWheelEvent.WHEEL_UNIT_SCROLL, 1, 1)); } }));"
		+ " seen = (latch.getCount() == 1 ? 'parked' : 'not parked') + ', event thread ' + (ran == 1 ? 'ran' : 'did not run') + ', blocked ' + blocked + ', slice ' + before + ' to ' + imp.getCurrentSlice();"
		+ " } catch (e) { seen = 'helper threw ' + e; } finally { latch.countDown(); } } }));"
		+ "helper.start(); latch.await(); helper.join(); EDT.invokeAndWait(new java.lang.Runnable({ run: function () { dlg.dispose(); } })); P.mouseWheelStackScrolling = scroll; seen;");
	Same(r, "parked, event thread ran, blocked false, slice 1 to 2");
}

//// awt-components-do-not-paint-offscreen-swing-ones-do [display]
// a packed GenericDialog and a Swing panel of the same two items, printed into an image unshown
r = eval("script", "function Paint(c) { c.setSize(c.getPreferredSize()); c.doLayout(); var d = c.getSize();"
	+ " var bi = new java.awt.image.BufferedImage(d.width, d.height, java.awt.image.BufferedImage.TYPE_INT_RGB);"
	+ " var g = bi.createGraphics(); c.printAll(g); g.dispose(); var seen = new java.util.HashSet();"
	+ " for (var y = 0; y < d.height; y++) for (var x = 0; x < d.width; x++) seen.add(bi.getRGB(x, y) & 0xffffff);"
	+ " return seen.size() == 1 && seen.contains(0) ? 'solid black' : seen.size() + ' colours'; }"
	+ "var gd = new Packages.ij.gui.GenericDialog('ijmtest 16'); gd.addCheckbox('Measure', true); gd.addMessage('A line of text'); gd.pack();"
	+ "var awt = Paint(gd); gd.dispose();"
	+ "var p = new javax.swing.JPanel(new java.awt.GridLayout(2, 1));"
	+ "p.add(new javax.swing.JCheckBox('Measure', true)); p.add(new javax.swing.JLabel('A line of text'));"
	+ "var swing = Paint(p); 'dialog ' + awt + ', Swing ' + (swing == 'solid black' ? swing : 'painted');");
Same(r, "dialog solid black, Swing painted");

//// dispatchevent-delivers-a-key-event-to-its-own-component-focused-or-not-a-posted-one-goes-to-the-focus-owner [display]
// A 40 px canvas in a window that never takes focus, with a key listener that counts.
// The count after: the event dispatched, the same to a canvas beside it that is not
// focusable and to one that is disabled, the first event posted to the event queue, each
// listener called, and the event dispatched again once the window is hidden.
js = "var S = Packages.java.lang.System, A = Packages.java.awt, KE = Packages.java.awt.event.KeyEvent, n = 0, out = '';"
	+ "var kl = new A.event.KeyListener({ keyPressed: function (e) { n++; }, keyReleased: function (e) { n++; }, keyTyped: function (e) { n++; } });"
	+ "var f = new A.Frame('ijmtest 06 keys'), c = new A.Canvas(), u = new A.Canvas(), d = new A.Canvas();"
	+ "function edt(g) { A.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: g })); }"
	+ "function ev(src) { return new KE(src || c, KE.KEY_RELEASED, S.currentTimeMillis(), 0, KE.VK_F24, KE.CHAR_UNDEFINED); }"
	+ "try {"
	+ " edt(function () { f.setFocusableWindowState(false); f.setUndecorated(true); c.setSize(40, 40); c.addKeyListener(kl);"
	+ "  u.setPreferredSize(new A.Dimension(40, 40)); u.setFocusable(false); u.addKeyListener(kl);"
	+ "  d.setPreferredSize(new A.Dimension(40, 40)); d.setEnabled(false); d.addKeyListener(kl);"
	+ "  f.add(c); f.add(u, A.BorderLayout.EAST); f.add(d, A.BorderLayout.WEST); f.pack(); f.setLocation(0, 0); f.setVisible(true); });"
	+ " Packages.java.lang.Thread.sleep(300);"
	+ " out = 'showing ' + c.isShowing() + u.isShowing() + d.isShowing() + ', focus ' + c.isFocusOwner() + ';';"
	+ " edt(function () { c.dispatchEvent(ev()); });  out += ' dispatched ' + n + ';';"
	+ " edt(function () { u.dispatchEvent(ev(u)); });  out += ' unfocusable ' + n + ';';"
	+ " edt(function () { d.dispatchEvent(ev(d)); });  out += ' disabled ' + n + ';';"
	+ " A.Toolkit.getDefaultToolkit().getSystemEventQueue().postEvent(ev()); Packages.java.lang.Thread.sleep(200); edt(function () { });"
	+ " out += ' posted ' + n + ';';"
	+ " var ls = c.getKeyListeners(); for (var i = 0; i < ls.length; i++) ls[i].keyReleased(ev());  out += ' called ' + n + ';';"
	+ " edt(function () { f.setVisible(false); });  edt(function () { c.dispatchEvent(ev()); });  out += ' hidden ' + n;"
	+ "} finally { edt(function () { f.dispose(); }); }"
	+ "out;";
r = eval("script", js);
Same(r, "showing truetruetrue, focus false; dispatched 1; unfocusable 1; disabled 1; posted 1; called 2; hidden 2");

//// every-eval-script-starts-from-nothing-so-a-long-script-keeps-its-own-engine
q = eval("script", "var ijmtest16v = 5; function Ijmtest16F() { return 6; } 'defined';");
Same(q, "defined");
r = eval("script", "typeof ijmtest16v + ', ' + typeof Ijmtest16F;");
Same(r, "undefined, undefined");
// one engine kept in ImageJ's object store keeps what it was given, until let go
q = eval("script", "var e = new javax.script.ScriptEngineManager().getEngineByName('nashorn');"
	+ "e.eval('function Ijmtest16F() { return 6; }'); Packages.ij.IJ.setProperty('ijmtest16.engine', e); 'kept';");
Same(q, "kept");
r = eval("script", "'' + Packages.ij.IJ.getProperty('ijmtest16.engine').eval('Ijmtest16F() * 7');");
Same(r, "42");
r = eval("script", "Packages.ij.IJ.setProperty('ijmtest16.engine', null); '' + Packages.ij.IJ.getProperty('ijmtest16.engine');");
Same(r, "null");

//// what-an-eval-script-builds-outlives-it-a-window-a-javax-swing-timer-and-the-functions-they-call [display]
// one eval builds a frame and a 50 ms timer calling the script's own Tick(), which reads a
// system property; the macro then runs a pixel loop and a 32-bit blur in batch mode, posting two states
q = call("java.lang.System.setProperty", "ijmtest16.state", "");
q = eval("script", "var S = java.lang.System; var EDT = javax.swing.SwingUtilities; var keep = new java.util.HashMap();"
	+ "var ticks = new java.util.concurrent.atomic.AtomicInteger(0); var seen = new java.util.concurrent.ConcurrentSkipListSet();"
	+ "function Tick() { ticks.incrementAndGet(); if (!EDT.isEventDispatchThread()) seen.add('off the event thread');"
	+ " var s = S.getProperty('ijmtest16.state'); if (s != null && s != '') seen.add(s); }"
	+ "EDT.invokeAndWait(new java.lang.Runnable({ run: function () {"
	+ " var f = new javax.swing.JFrame('ijmtest 16 window'); f.setFocusableWindowState(false); f.setAutoRequestFocus(false);"
	+ " f.setBounds(40, 40, 220, 60); f.setVisible(true);"
	+ " var t = new javax.swing.Timer(50, new java.awt.event.ActionListener({ actionPerformed: function (e) { Tick(); } })); t.start();"
	+ " keep.put('frame', f); keep.put('timer', t); keep.put('ticks', ticks); keep.put('seen', seen); keep.put('array', [1, 2, 3]); } }));"
	+ "Packages.ij.IJ.setProperty('ijmtest16.window', keep); 'built';");
Same(q, "built");
setBatchMode(true);
t0 = getTime();
while (getTime() - t0 < 500) x = 1;
q = call("java.lang.System.setProperty", "ijmtest16.state", "one");
newImage("ijmtest 16", "32-bit ramp", 1000, 1000, 1);
run("Gaussian Blur...", "sigma=8");
t0 = getTime();
while (getTime() - t0 < 500) x = 1;
q = call("java.lang.System.setProperty", "ijmtest16.state", "two");
t0 = getTime();
while (getTime() - t0 < 500) x = 1;
// a later eval finds the window in the store; the script array kept there comes back as something else
r = eval("script", "var keep = Packages.ij.IJ.getProperty('ijmtest16.window'); var f = keep.get('frame'); var a = keep.get('array');"
	+ "keep.get('timer').stop(); var r = (keep.get('ticks').get() > 10 ? 'ticking' : 'ticks ' + keep.get('ticks').get())"
	+ " + ', saw ' + keep.get('seen') + ', ' + f.getTitle() + (f.isShowing() ? ' showing' : ' gone')"
	+ " + ', array ' + (a instanceof Array ? 'an Array' : 'something else');"
	+ "javax.swing.SwingUtilities.invokeAndWait(new java.lang.Runnable({ run: function () { f.dispose(); } }));"
	+ "Packages.ij.IJ.setProperty('ijmtest16.window', null); r;");
Same(r, "ticking, saw [one, two], ijmtest 16 window showing, array something else");

//// fiji-s-version-is-its-app-class-s-found-by-name-getversion-answers-imagej-s
known = eval("script", "try { java.lang.Class.forName('sc.fiji.app.FijiApp'); 'yes'; } catch (e) { 'no'; }");
if (known != "yes") Skip("not Fiji: no sc.fiji.app.FijiApp");
// getVersion() answers ImageJ 2's and ImageJ 1's
v = getVersion();
parts = split(v, "/");
n = parts.length;  Same(n, 2);
ij1 = startsWith(parts[1], "1.");
Same(ij1, 1);
// the Fiji release, found by name, is neither of them
fiji = eval("script", "'' + org.scijava.util.VersionUtils.getVersion(java.lang.Class.forName('sc.fiji.app.FijiApp'));");
some = lengthOf(fiji) > 0;
Same(some, 1);
other = 0;
if (fiji != parts[0]) other = 1;
Same(other, 1);
// reached through Packages, the same class gives "", the script failing silently
viaPackages = eval("script", "'' + org.scijava.util.VersionUtils.getVersion(Packages.sc.fiji.app.FijiApp);");
Same(viaPackages, "");
viaPackages = eval("script", "'' + org.scijava.util.VersionUtils.getVersion(Packages.net.imagej.ImageJ);");
Same(viaPackages, "");
byName = eval("script", "'' + org.scijava.util.VersionUtils.getVersion(java.lang.Class.forName('net.imagej.ImageJ'));");
Same(byName, parts[0]);

//// getinfo-version-reads-an-image-property-and-aborts-when-no-image-is-open
// a key with no dot is looked up on the active image, headless or not
Fails('close("*"); Mark(1); v = getInfo("version"); Mark(2);', "There are no images open");
m = Marks();  Same(m, "1");
Runs('close("*"); if (0) v = getInfo("version");');
// getVersion() gives the version with nothing open
close("*");
v = getVersion();
w = call("ij.IJ.getVersion");
ok = endsWith(v, w);  Same(ok, 1);
newImage("i", "8-bit black", 4, 4, 1);
v = getInfo("version");  Same(v, "");
setMetadata("Info", "version: 7");
v = getInfo("version");  Same(v, "7");

//// eval-script-returns-when-the-script-fails-and-the-macro-carries-on
r = eval("script", "'ok ' + (1 + 2);");
Same(r, "ok 3");
// both standard streams are captured while the failing scripts run; stderr gets a control line
q = eval("script", "var S = java.lang.System; var keep = new java.util.HashMap();"
	+ "keep.put('out', S.out); keep.put('err', S.err);"
	+ "keep.put('o', new java.io.ByteArrayOutputStream()); keep.put('e', new java.io.ByteArrayOutputStream());"
	+ "S.setOut(new java.io.PrintStream(keep.get('o'), true)); S.setErr(new java.io.PrintStream(keep.get('e'), true));"
	+ "S.err.println('ijmtest 16 control'); Packages.ij.IJ.setProperty('ijmtest16.streams', keep); 'captured';");
Same(q, "captured");
r1 = eval("script", "var s = 'abc;");
r2 = eval("script", "throw new Error('ijmtest 16 boom');");
r3 = eval("script", "null.foo;");
r4 = eval("script", "var u;");
r5 = eval("script", "var v = 1;\nthrow new Error('ijmtest 16 line two');");
Same(r1, "");
Same(r2, "");
Same(r3, "");
Same(r4, "");
q = eval("script", "var S = java.lang.System; var keep = Packages.ij.IJ.getProperty('ijmtest16.streams');"
	+ "S.setOut(keep.get('out')); S.setErr(keep.get('err')); Packages.ij.IJ.setProperty('ijmtest16.streams', null);"
	+ "S.setProperty('ijmtest16.out', '' + keep.get('o')); S.setProperty('ijmtest16.err', '' + keep.get('e')); 'restored';");
Same(q, "restored");
out = call("java.lang.System.getProperty", "ijmtest16.out");
err = call("java.lang.System.getProperty", "ijmtest16.err");
lg = "";
if (isOpen("Log")) lg = getInfo("log");
// the message's column on line 1 counts ImageJ's prefix of about 700 characters; a line number is not shifted
txt = out + err + lg;
i = indexOf(txt, "<eval>:1:");
col = 0;
if (i >= 0) col = parseInt(substring(txt, i + 9, i + 12));
ok = col > 600;
Same(ok, 1);
ok = indexOf(txt, "ijmtest 16 line two in <eval> at line number 2") >= 0;
Same(ok, 1);
ok = indexOf(err, "ijmtest 16 control") >= 0;
Same(ok, 1);
// the entry: the error goes to IJ.log, so to the Log with an ImageJ instance and
// to stdout without one
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
where = "to";
if (indexOf(err, "ijmtest 16 boom") >= 0) where = where + " stderr";
if (indexOf(out, "ijmtest 16 boom") >= 0) where = where + " stdout";
if (indexOf(lg, "ijmtest 16 boom") >= 0) where = where + " the Log";
if (inst == "true") Same(where, "to the Log");
else Same(where, "to stdout");

//// which-javascript-engine-answers-is-not-fixed
// eval("script") answers with Nashorn, which has Java, while Rhino's jar is on the class path
r = eval("script", "typeof Java + ', Rhino ' + (java.lang.Class.forName('org.mozilla.javascript.Context') != null ? 'present' : 'absent');");
Same(r, "object, Rhino present");
// one set of expressions, run by Nashorn (the eval) and by Rhino (a Context opened from an eval)
Probes = "function T(f) { try { return '' + f(); } catch (e) { var m = '' + (e.message ? e.message : e); return m.indexOf('mbiguous') >= 0 ? 'ambiguous' : 'threw'; } }"
	+ "function Arr(type, v) { var a = java.lang.reflect.Array.newInstance(type, 1); a[0] = v; return a[0]; }"
	+ "function Pane() { var p = new javax.swing.JLayeredPane(); p.add(new javax.swing.JLabel('a')); p.add(new javax.swing.JLabel('b')); return p; }"
	+ "var g = new java.awt.image.BufferedImage(8, 8, java.awt.image.BufferedImage.TYPE_INT_RGB).createGraphics(); var y = 0.5 * 2 + 16;"
	+ "[T(function () { return javax.swing.JFrame.DISPOSE_ON_CLOSE; }),"
	+ " T(function () { return javax.swing.WindowConstants.DISPOSE_ON_CLOSE; }),"
	+ " T(function () { return new java.awt.Color(0, 90, 0).getGreen(); }),"
	+ " T(function () { g.drawString('x', 12, y); return 'drawn'; }),"
	+ " T(function () { g.drawString('x', 12, y | 0); return 'drawn'; }),"
	+ " T(function () { return Arr(java.lang.Short.TYPE, 40000); }),"
	+ " T(function () { return Arr(java.lang.Short.TYPE, 70000); }),"
	+ " T(function () { return Arr(java.lang.Byte.TYPE, 200); }),"
	+ " T(function () { return Arr(java.lang.Short.TYPE, -25536); }),"
	+ " T(function () { return new javax.swing.JDialog(null, 'title', true); }),"
	+ " T(function () { var p = new javax.swing.JLayeredPane(); var c = new javax.swing.JLabel('c');"
	+ "  p.add(new javax.swing.JLabel('a')); p.add(c, javax.swing.JLayeredPane.PALETTE_LAYER); return p.getLayer(c); }),"
	+ " T(function () { var p = new javax.swing.JLayeredPane(); var c = new javax.swing.JLabel('c'); p.setLayer(c, 100); p.add(c); return p.getLayer(c); }),"
	+ " T(function () { var f = java.io.File.createTempFile('ijmtest 16 ', '.txt'); f['delete'](); return f.exists() ? 'kept' : 'deleted'; }),"
	+ " T(function () { var f = java.io.File.createTempFile('ijmtest 16 ', '.txt'); eval('f.delete()'); return f.exists() ? 'kept' : 'deleted'; }),"
	+ " T(function () { var p = Pane(), c = new javax.swing.JLabel('c'); p['add(java.awt.Component,java.lang.Object)'](c, javax.swing.JLayeredPane.PALETTE_LAYER); return p.getLayer(c) + ' at ' + p.getIndexOf(c); }),"
	+ " T(function () { var p = Pane(), c = new javax.swing.JLabel('c'); p['add(java.awt.Component,int)'](c, 100); return p.getLayer(c) + ' at ' + p.getIndexOf(c); }),"
	+ " T(function () { var p = Pane(), c = new javax.swing.JLabel('c'); p['add(java.awt.Component,java.lang.Object)'](c, 100); return p.getLayer(c) + ' at ' + p.getIndexOf(c); }),"
	+ " T(function () { var p = new javax.swing.JPanel(); p.add(new javax.swing.JLabel('a')); p['add(java.awt.Component,int)'](new javax.swing.JLabel('c'), 100); return 'added'; }),"
	+ " T(function () { return typeof javax.swing.JLayeredPane.PALETTE_LAYER; }),"
	+ " T(function () { var p = Pane(), c = new javax.swing.JLabel('c'); p.add(c, java.lang.Integer.valueOf(100)); return p.getLayer(c); })"
	+ "].join('|');";
q = call("java.lang.System.setProperty", "ijmtest16.src", Probes);
nas = eval("script", Probes);
rhi = eval("script", "var C = Packages.org.mozilla.javascript.Context; var cx = C.enter(); var r;"
	+ "try { r = '' + C.toString(cx.evaluateString(cx.initStandardObjects(), java.lang.System.getProperty('ijmtest16.src'), 'rhino', 1, null)); }"
	+ "catch (e) { r = 'Rhino did not run: ' + e; } finally { C.exit(); } r;");
n = split(nas, "|");
h = split(rhi, "|");
// a constant read through a class that only inherits it: Nashorn undefined, Rhino 2; read off its interface, 2 on both
Same(n[0], "undefined");
Same(h[0], "2");
Same(n[1], "2");
Same(h[1], "2");
// Color(0, 90, 0) is Color(int, int, int) on Nashorn, the float overload on Rhino, which throws
Same(n[2], "90");
Same(h[2], "threw");
// an Integer and a Double where (int, int) and (float, float) overloads exist: Nashorn refuses, Rhino runs; x | 0 passes both
Same(n[3], "ambiguous");
Same(h[3], "drawn");
Same(n[4], "drawn");
Same(h[4], "drawn");
// into a short[] or byte[]: Nashorn wraps, Rhino throws; the signed value with the same bits passes both
Same(n[5], -25536);
Same(h[5], "threw");
Same(n[6], 4464);
Same(h[6], "threw");
Same(n[7], -56);
Same(h[7], "threw");
Same(n[8], -25536);
Same(h[8], -25536);
// a null owner makes JDialog's constructor ambiguous (Nashorn; Rhino not claimed)
Same(n[9], "ambiguous");
// add(c, PALETTE_LAYER) leaves c on layer 0 on Nashorn and puts it on 100 on Rhino; setLayer then add gives 100.
// Nashorn hands the Integer field over as a number, and an Integer made in the script too; Rhino keeps both
Same(n[10], 0);
Same(h[10], 100);
Same(n[11], 100);
Same(h[11], 100);
Same(n[18], "number");
Same(h[18], "object");
Same(n[19], 0);
Same(h[19], 100);
// a method named by a reserved word, in brackets and dotted, on both
Same(n[12], "deleted");
Same(h[12], "deleted");
Same(n[13], "deleted");
Same(h[13], "deleted");
// each add overload named: (Component, Object) with the Integer field sets the layer, on both;
// (Component, int) reads 100 as a position, which the pane brings into range (a JPanel throws);
// (Component, Object) with a bare 100 gets an Integer on Nashorn and a Double on Rhino, which sets no layer
Same(n[14], "100 at 0");
Same(h[14], "100 at 0");
Same(n[15], "0 at 2");
Same(h[15], "0 at 2");
Same(n[17], "threw");
Same(h[17], "threw");
Same(n[16], "100 at 0");
Same(h[16], "0 at 2");
// An object of n keys built 20 times with the same keys, each case in a fresh engine, "how" done with
// each key before it is set: the key kind, the order the keys are set in ("" the same each build, "rev"
// reversed from the second build, "new" a new order each build), and a garbage collection before each
// build or not. The fault comes and goes with the JVM's collections, so how many builds go wrong is not
// asserted, only what held on every build: "some" or "none" of the 19 after the first wrong, the first
// build right (and the first reversed one), and the shape, kept when every build loses no key or one
// more than the build before, the run of keys from the 512th set, each reading the next key's value,
// for-in short by as many, and a lookup finding them early.
Big = "function Build(n, how, kind, ord, gc) {"
	+ " function key(i) { return kind == 'num' ? i + 1 : (kind == 'numstr' ? '' + (i + 1) : 'k' + i); }"
	+ " var later = 0, first = 'right', second = 'right', shape = 'kept', prev = 0;"
	+ " for (var r = 0; r < 20; r++) { if (gc) java.lang.System.gc();"
	+ "  var idx = []; for (var i = 0; i < n; i++) idx.push(i);"
	+ "  if (ord == 'rev' && r > 0) idx.reverse();"
	+ "  if (ord == 'new') { var s = 7 + 13 * r; for (var i2 = n - 1; i2 > 0; i2--) {"
	+ "   s = (s * 1103515245 + 12345) % 2147483648; var x = s % (i2 + 1), t = idx[i2]; idx[i2] = idx[x]; idx[x] = t; } }"
	+ "  var o = how == 'map' ? new java.util.HashMap() : {}, e = 0;"
	+ "  for (var p = 0; p < n; p++) { var k = key(idx[p]), v = 'v' + idx[p];"
	+ "   if (how == 'read') { if (o[k] !== undefined) e++; }"
	+ "   if (how == 'truthy') { if (o[k]) { e++; continue; } }"
	+ "   if (how == 'has') { if (o.hasOwnProperty(k)) e++; }"
	+ "   if (how == 'callhas') { if (Object.prototype.hasOwnProperty.call(o, k)) { e++; continue; } }"
	+ "   if (how == 'in') { if (k in o) e++; }"
	+ "   if (how == 'map') { if (!o.containsKey(k)) o.put(k, v); } else o[k] = v; }"
	+ "  var c = 0; if (how == 'map') c = o.size(); else for (var q in o) c++;"
	+ "  var m = 0, from = -1, to = -1, reads = '';"
	+ "  for (var p2 = 0; p2 < n; p2++) { var got = '' + (how == 'map' ? o.get(key(idx[p2])) : o[key(idx[p2])]);"
	+ "   if (got != 'v' + idx[p2]) { m++; if (from < 0) from = p2; to = p2; if (reads == '') reads = got; else if (reads != got) reads = '?'; } }"
	+ "  var lost = Math.max(m, n - c, e);"
	+ "  if (lost > 0) { if (r == 0) first = 'wrong'; else later++; if (ord == 'rev' && r == 1) second = 'wrong';"
	+ "   var early = how == 'truthy' ? m - 1 : (how == 'read' || how == 'has' ? m : 0);"
	+ "   if (m != prev + 1 || from != 511 || to != 510 + m || c != n - m || e != early || reads != 'v' + idx[511 + m])"
	+ "    if (shape == 'kept') shape = 'broken at build ' + r + ': ' + m + ' wrong from ' + from + ' to ' + to + ' reading ' + reads + ', for-in ' + c + ', early ' + e; }"
	+ "  prev = m; }"
	+ " return 'wrong: ' + (later > 0 ? 'some' : 'none') + ', first ' + first + (ord == 'rev' ? ', first reversed ' + second : '') + ', shape ' + shape; }";
Fault = "wrong: some, first right, shape kept | wrong: none, first right, shape kept";
Right = "wrong: none, first right, shape kept | wrong: none, first right, shape kept";
r = Engines(Big + "Build(600, 'read', 'str', '', false);");      Same(r, Fault);
r = Engines(Big + "Build(600, 'truthy', 'str', '', false);");    Same(r, Fault);
r = Engines(Big + "Build(600, 'has', 'str', '', false);");       Same(r, Fault);
r = Engines(Big + "Build(600, 'callhas', 'str', '', false);");   Same(r, Right);
r = Engines(Big + "Build(600, 'in', 'str', '', false);");        Same(r, Right);
r = Engines(Big + "Build(600, 'set', 'str', '', false);");       Same(r, Right);
r = Engines(Big + "Build(600, 'read', 'num', '', false);");      Same(r, Right);
r = Engines(Big + "Build(600, 'read', 'numstr', '', false);");   Same(r, Right);
r = Engines(Big + "Build(511, 'read', 'str', '', false);");      Same(r, Right);
r = Engines(Big + "Build(600, 'read', 'str', 'new', false);");   Same(r, Right);
r = Engines(Big + "Build(600, 'read', 'str', '', true);");       Same(r, Right);
r = Engines(Big + "Build(600, 'map', 'str', '', false);");       Same(r, Right);
r = Engines(Big + "Build(600, 'read', 'str', 'rev', false);");
Same(r, "wrong: some, first right, first reversed right, shape kept | wrong: none, first right, first reversed right, shape kept");
// the script eSrc run by Nashorn (the eval) and by Rhino (a Context opened from an eval), each fresh: "Nashorn's | Rhino's"
function Engines(eSrc) {
	eQ = call("java.lang.System.setProperty", "ijmtest16.src", eSrc);
	eN = eval("script", eSrc);
	eR = eval("script", "var C = Packages.org.mozilla.javascript.Context; var cx = C.enter(); var r;"
		+ "try { r = '' + C.toString(cx.evaluateString(cx.initStandardObjects(), java.lang.System.getProperty('ijmtest16.src'), 'rhino', 1, null)); }"
		+ "catch (e) { r = 'Rhino did not run: ' + e; } finally { C.exit(); } r;");
	return eN + " | " + eR;
}
