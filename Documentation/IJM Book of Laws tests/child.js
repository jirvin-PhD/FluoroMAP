// IJM Book of Laws tests: run one macro in a fresh interpreter and return its error.
//
// run.ijm and lib.ijm put the macro's text in the system property
// ijmtest.child and evaluate this file with eval("script"). The value is the
// interpreter's own error message, or "" when the macro ran to its end.
//
// An error in the child changes the caller's state: Interpreter.instance goes
// null, batch mode goes off, the batch-mode image list is dropped, and
// IJ.macroInterpreter is left on the dead child (a later IJ.getImage() with
// no image then ends a headless JVM). All of it is put back. With an ImageJ
// instance the error's modal dialog, "Macro Error" or "No Image", is closed
// as it opens. ES5 only: the engine behind eval("script") differs by install.

var Interp = Packages.ij.macro.Interpreter;
var WM = Packages.ij.WindowManager;
var Sys = Packages.java.lang.System;

function field(owner, name) {
	try {
		var f = owner.getClass().getDeclaredField(name);
		f.setAccessible(true);
		return f;
	} catch (e) { return null; }
}

var probe = new Interp();
var kept = [[probe, 'instance'], [probe, 'batchMode'], [probe, 'imageTable'], [probe, 'imageActivations'], [new Packages.ij.IJ(), 'macroInterpreter']];
var fields = [];
var saved = [];
for (var k = 0; k < kept.length; k++) {
	fields[k] = field(kept[k][0], kept[k][1]);
	saved[k] = (fields[k] == null) ? null : fields[k].get(null);
}
var savedTemp = WM.getTempCurrentImage();

var toolkit = null;
var listener = null;
if (!Packages.java.awt.GraphicsEnvironment.isHeadless()) {
	toolkit = Packages.java.awt.Toolkit.getDefaultToolkit();
	listener = new Packages.java.awt.event.AWTEventListener({
		eventDispatched: function (ev) {
			if (ev.getID() != Packages.java.awt.event.WindowEvent.WINDOW_OPENED) return;
			var w = ev.getWindow();
			var title = '';
			try { title = String(w.getTitle()); } catch (e0) { title = ''; }
			if (title == 'Macro Error' || title == 'No Image') {
				Packages.java.awt.EventQueue.invokeLater(new Packages.java.lang.Runnable({ run: function () { w.dispose(); } }));
			}
		}
	});
	toolkit.addAWTEventListener(listener, Packages.java.awt.AWTEvent.WINDOW_EVENT_MASK);
}

// With ijmtest.capture set to 1, what the macro prints is kept in
// ijmtest.printed: the Log's new text, or standard output when there is no
// Log, which is where IJ.log writes without an ImageJ instance.
var capture = String(Sys.getProperty('ijmtest.capture', '')) == '1';
var realOut = Sys.out;
var buffer = null;
var logBefore = '';
if (capture) {
	buffer = new Packages.java.io.ByteArrayOutputStream();
	Sys.setOut(new Packages.java.io.PrintStream(buffer, true, 'UTF-8'));
	var log0 = Packages.ij.IJ.getLog();
	logBefore = (log0 == null) ? '' : String(log0);
}

var it = new Interp();
// With ijmtest.ignore set to 1 the macro runs with errors ignored, as some
// harnesses run one: the value is then the error it recorded, if any.
if (String(Sys.getProperty('ijmtest.ignore', '')) == '1') it.setIgnoreErrors(true);
var thrown = '';
try {
	it.run(String(Sys.getProperty('ijmtest.child')), '');
} catch (e1) {
	thrown = String(e1);
} finally {
	if (capture) {
		Sys.setOut(realOut);
		var printed = String(new Packages.java.lang.String(buffer.toByteArray(), 'UTF-8'));
		var log1 = Packages.ij.IJ.getLog();
		var logAfter = (log1 == null) ? '' : String(log1);
		if (logAfter.indexOf(logBefore) == 0) printed += logAfter.substring(logBefore.length);
		else printed += logAfter;
		Sys.setProperty('ijmtest.printed', printed.split(String.fromCharCode(13)).join(''));
	}
	if (listener != null) toolkit.removeAWTEventListener(listener);
	for (var j = 0; j < kept.length; j++) {
		if (fields[j] != null) fields[j].set(null, saved[j]);
	}
	WM.setTempCurrentImage(savedTemp);
}

var msg = it.getErrorMessage();
msg = (msg == null) ? '' : String(msg);
if (msg == '' && it.wasError()) msg = 'an error with no message';
if (msg == '' && thrown != '' && thrown.indexOf('Macro canceled') < 0) msg = 'exception ' + thrown;
msg;
