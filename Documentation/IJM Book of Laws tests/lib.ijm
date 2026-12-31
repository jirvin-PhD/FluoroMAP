// IJM Book of Laws tests: the assertions. run.ijm appends this file to every check.
//
//   Same(got, want)    got, the value the check produced, equals want, the
//                      value the rule predicts, compared as text and with case
//   Fails(code, part)  code, run as a macro of its own, stops with an error
//                      whose message contains part ("" accepts any error)
//   Runs(code)         code, run as a macro of its own, ends without an error
//   Ignoring(code)     code, run as a macro of its own with errors ignored
//                      (setIgnoreErrors), as some harnesses run one: the error
//                      it recorded, "" for none
//   Marks()            what the last child macro passed to Mark(s), in order
//   Printed(code)      code, run as a macro of its own: what it wrote to the
//                      Log (to standard output when there is no Log)
//   Watch(title, button)  from now on, answer each dialog whose title contains
//                      title by pressing button ("" closes it)
//   Watched()          stop answering; "<title>: <message>; " per dialog seen
//   Skip(reason)       ends the check, reported SKIP: what it needs is missing
//
// A child macro gets Mark(s) appended, so a check can tell which of its lines
// ran. Every other name here begins with t_, which no check uses, since a
// function that assigns a check's var would write the check's global.

function Same(got, want) {
	t_g = "" + got;
	t_w = "" + want;
	t_ok = 0;
	if (lengthOf(t_g) == lengthOf(t_w)) {
		if (startsWith(t_g, t_w)) t_ok = 1;
	}
	t_Record(t_ok, "want " + t_w + ", got " + t_g);
}

function Fails(code, part) {
	t_e = t_Child(code);
	t_ok = 0;
	if (lengthOf(t_e) > 0) {
		if (indexOf(t_e, part) >= 0) t_ok = 1;
	}
	t_Record(t_ok, "want an error containing [" + part + "], got [" + t_e + "]");
}

function Runs(code) {
	t_e = t_Child(code);
	t_ok = 0;
	if (lengthOf(t_e) == 0) t_ok = 1;
	t_Record(t_ok, "want no error, got [" + t_e + "]");
}

function Ignoring(t_code) {
	t_q = call("java.lang.System.setProperty", "ijmtest.ignore", "1");
	t_e = t_Child(t_code);
	t_q = call("java.lang.System.setProperty", "ijmtest.ignore", "");
	return t_e;
}

function Marks() {
	t_m = call("java.lang.System.getProperty", "ijmtest.mark");
	return t_m;
}

function Printed(t_code) {
	t_q = call("java.lang.System.setProperty", "ijmtest.capture", "1");
	t_e = t_Child(t_code);
	t_q = call("java.lang.System.setProperty", "ijmtest.capture", "");
	t_p = call("java.lang.System.getProperty", "ijmtest.printed");
	return t_p;
}

function Watch(t_title, t_button) {
	t_q = call("java.lang.System.setProperty", "ijmtest.watch.title", t_title);
	t_q = call("java.lang.System.setProperty", "ijmtest.watch.button", t_button);
	t_q = call("java.lang.System.setProperty", "ijmtest.watching", "1");
	t_d = call("java.lang.System.getProperty", "ijmtest.dir");
	t_q = eval("script", File.openAsString(t_d + "watch.js"));
}

function Watched() {
	t_q = eval("script", "var w = Packages.ij.IJ.getProperty('ijmtest.watcher');"
		+ "if (w != null) Packages.java.awt.Toolkit.getDefaultToolkit().removeAWTEventListener(w);"
		+ "Packages.ij.IJ.setProperty('ijmtest.watcher', null); '';");
	t_q = call("java.lang.System.setProperty", "ijmtest.watching", "");
	t_w = call("java.lang.System.getProperty", "ijmtest.watched");
	return t_w;
}

function Skip(reason) {
	t_q = call("java.lang.System.setProperty", "ijmtest.skip", reason);
	exit;
}

function t_Child(t_code) {
	t_mark = "function Mark(s) {\n"
		+ "\tt_m = call(\"java.lang.System.getProperty\", \"ijmtest.mark\");\n"
		+ "\tt_q = call(\"java.lang.System.setProperty\", \"ijmtest.mark\", t_m + s);\n"
		+ "}\n";
	t_q = call("java.lang.System.setProperty", "ijmtest.mark", "");
	t_q = call("java.lang.System.setProperty", "ijmtest.child", t_code + "\n" + t_mark);
	t_d = call("java.lang.System.getProperty", "ijmtest.dir");
	t_js = File.openAsString(t_d + "child.js");
	t_e = eval("script", t_js);
	return t_e;
}

function t_Record(t_ok, t_what) {
	t_n = parseInt(call("java.lang.System.getProperty", "ijmtest.n")) + 1;
	t_q = call("java.lang.System.setProperty", "ijmtest.n", "" + t_n);
	if (!t_ok) {
		t_f = call("java.lang.System.getProperty", "ijmtest.failed");
		t_q = call("java.lang.System.setProperty", "ijmtest.failed", t_f + "#" + t_n + " " + t_what + "; ");
	}
}

function t_End() {
	t_q = call("java.lang.System.setProperty", "ijmtest.end", "1");
}
