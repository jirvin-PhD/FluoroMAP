// IJM Book of Laws tests: answer dialogs unattended. lib.ijm's Watch(title, button)
// evaluates this with eval("script"); Watched() stops it.
//
// From then on, each dialog that opens with title containing the system
// property ijmtest.watch.title is noted in ijmtest.watched as
// "<title>: <its message>", with " (modal)" when it is, and then answered:
// the button labelled ijmtest.watch.button is pressed, or with no such button
// (or none named) the dialog is closed. ES5 only.

var J = Packages.java;
var Sys = J.lang.System;
var TITLE = String(Sys.getProperty('ijmtest.watch.title', ''));
var BUTTON = String(Sys.getProperty('ijmtest.watch.button', ''));
Sys.setProperty('ijmtest.watched', '');

function message(c) {
	var t = '';
	var kids = c.getComponents();
	for (var i = 0; i < kids.length; i++) {
		var k = kids[i];
		if (k instanceof J.awt.Label) t += ' ' + k.getText();
		else if (k instanceof Packages.ij.gui.MultiLineLabel) {
			var f = k.getClass().getDeclaredField('lines');
			f.setAccessible(true);
			var lines = f.get(k);
			for (var j = 0; j < lines.length; j++) t += ' ' + lines[j];
		} else if (k instanceof J.awt.Container) t += message(k);
	}
	return t;
}

function press(c, label) {
	var kids = c.getComponents();
	for (var i = 0; i < kids.length; i++) {
		var k = kids[i];
		// labels are compared trimmed: GenericDialog's OK is "  OK  "
		if (k instanceof J.awt.Button && String(k.getLabel()).trim() == label.trim()) {
			k.dispatchEvent(new J.awt.event.ActionEvent(k, J.awt.event.ActionEvent.ACTION_PERFORMED, label));
			return true;
		}
		if (k instanceof J.awt.Container && press(k, label)) return true;
	}
	return false;
}

var listener = new J.awt.event.AWTEventListener({
	eventDispatched: function (ev) {
		if (ev.getID() != J.awt.event.WindowEvent.WINDOW_OPENED) return;
		var w = ev.getWindow();
		if (!(w instanceof J.awt.Dialog)) return;
		var title = String(w.getTitle());
		if (title.indexOf(TITLE) < 0) return;
		var text = message(w).replace(/\s+/g, ' ').replace(/^ | $/g, '');
		Sys.setProperty('ijmtest.watched', Sys.getProperty('ijmtest.watched') + title + ': ' + text + (w.isModal() ? ' (modal)' : '') + '; ');
		J.awt.EventQueue.invokeLater(new J.lang.Runnable({ run: function () {
			if (BUTTON == '' || !press(w, BUTTON)) w.dispose();
		} }));
	}
});
J.awt.Toolkit.getDefaultToolkit().addAWTEventListener(listener, J.awt.AWTEvent.WINDOW_EVENT_MASK);
Packages.ij.IJ.setProperty('ijmtest.watcher', listener);
'';
