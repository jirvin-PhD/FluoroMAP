// IJM Book of Laws tests: run every check in this folder and write one report.
//
// Close any Fiji GUI first, then from a shell, one of:
//   <Fiji>/fiji-windows-x64.exe --headless --console -macro "<this folder>/run.ijm" "<report>"
//   <Fiji>/fiji-windows-x64.exe -batch "<this folder>/run.ijm" "<report>"
//   <Fiji>/fiji-windows-x64.exe -macro "<this folder>/run.ijm" "<report>"
// or, in a Fiji started normally, Plugins > Macros > Run... and choose this file.
// The four answer different checks; README.md says which and how to run all.
//
// The argument is optional: "<report>|<file filter>|<check filter>". The
// filters keep only chapter files, and checks, whose names contain them.
// The report is written as each check ends, and its last line is END: a
// report without it comes from a run that died. Under the Fiji launcher an
// error exits 0 and print() reaches nothing, so the file is the only output.
//
// A chapter file is a run of checks. "//// <id>" starts one; the id is the
// slug of the rulebook heading it tests. A flag after the id says what the check
// needs, and a run without it reports SKIP:
//   [headless]  a headless JVM, for a rule about headless runs
//   [display]   a JVM that is not headless
//   [windows]   an ImageJ instance, so that images and dialogs are put on screen
//   [gui]       the ImageJ window itself on screen: Fiji started normally
// Each check runs as a macro of its own, in a fresh interpreter, with lib.ijm
// appended. It PASSES when it reaches its end and every assertion held; a
// check that stops, or asserts nothing, FAILS.

var nPass = 0;
var nFail = 0;
var nSkip = 0;

args = split(getArgument(), "|");
report = "";
fileFilter = "";
checkFilter = "";
if (args.length > 0) report = args[0];
if (args.length > 1) fileFilter = args[1];
if (args.length > 2) checkFilter = args[2];

dir = File.getDirectory(getInfo("macro.filepath"));
if (!File.exists(dir + "lib.ijm")) dir = getDirectory("Choose the IJM Book of Laws tests folder");
lib = File.openAsString(dir + "lib.ijm");
childJs = File.openAsString(dir + "child.js");
old = call("java.lang.System.setProperty", "ijmtest.dir", dir);

env = eval("script", ""
	+ "var ij = Packages.ij.IJ.getInstance();"
	+ "Packages.java.awt.GraphicsEnvironment.isHeadless() ? 'headless'"
	+ " : (ij == null) ? 'display' : ij.isVisible() ? 'gui' : 'windows';");
if (report == "") report = dir + "report " + env + ".txt";
mode = "headless";
if (env == "display") mode = "a display, no ImageJ instance";
if (env == "windows") mode = "an ImageJ instance, its window hidden";
if (env == "gui") mode = "the ImageJ window on screen";

getDateAndTime(year, month, dayOfWeek, dayOfMonth, hour, minute, second, msec);
stamp = "" + year + "-" + IJ.pad(month + 1, 2) + "-" + IJ.pad(dayOfMonth, 2) + " " + IJ.pad(hour, 2) + ":" + IJ.pad(minute, 2);
File.saveString("IJM Book of Laws tests\n", report);
File.append("ImageJ " + getVersion() + ", Java " + call("java.lang.System.getProperty", "java.version")
	+ ", " + call("java.lang.System.getProperty", "os.name") + " " + call("java.lang.System.getProperty", "os.version")
	+ ", " + mode + ", " + stamp, report);

// The rig: known checks must come out as known verdicts, or nothing is reported.
rig = "";
v = Verdict("Same(1, 1);\n");
if (v != "") rig = rig + " a passing check gave [" + v + "];";
v = Verdict("Same(1, 2);\n");
if (indexOf(v, "want 2, got 1") < 0) rig = rig + " a failing assertion gave [" + v + "];";
v = Verdict("x = NeverDeclared;\n");
if (!startsWith(v, "stopped: Undefined variable")) rig = rig + " a stopping check gave [" + v + "];";
v = Verdict("Fails(\"x = NeverDeclared;\", \"Undefined variable\");\n");
if (v != "") rig = rig + " a child's expected error gave [" + v + "];";
if (rig != "") {
	File.append("RIG IS BROKEN:" + rig, report);
	File.append("END", report);
	exit;
}

files = getFileList(dir);
Array.sort(files);
t0 = getTime();
for (f = 0; f < files.length; f++) {
	name = files[f];
	if (!endsWith(name, ".ijm")) continue;
	if (name == "run.ijm") continue;
	if (name == "lib.ijm") continue;
	if (indexOf(name, fileFilter) < 0) continue;
	File.append("\n## " + replace(name, ".ijm", ""), report);
	lines = split(File.openAsString(dir + name), "\n");
	head = "";
	code = "";
	for (i = 0; i <= lines.length; i++) {
		line = "//// ";
		if (i < lines.length) line = replace(lines[i], "\r", "");
		if (startsWith(line, "//// ")) {
			if (head != "") RunCheck(head, code);
			head = substring(line, 5);
			code = "";
		} else {
			code = code + line + "\n";
		}
	}
}
File.append("\n" + nPass + " PASS, " + nFail + " FAIL, " + nSkip + " SKIP, in " + d2s((getTime() - t0) / 1000, 1) + " s", report);
File.append("END", report);

function RunCheck(head, text) {
	if (indexOf(head, checkFilter) < 0) return;
	cid = head;
	need = "";
	if (indexOf(head, " [") > 0) {
		cid = substring(head, 0, indexOf(head, " ["));
		need = substring(head, indexOf(head, " [") + 2, lengthOf(head) - 1);
	}
	skip = "";
	if (need == "headless") { if (env != "headless") skip = "needs a headless JVM"; }
	if (need == "display") { if (env == "headless") skip = "needs a JVM that is not headless"; }
	if (need == "windows") { if (env == "headless" || env == "display") skip = "needs an ImageJ instance"; }
	if (need == "gui") { if (env != "gui") skip = "needs the ImageJ window on screen"; }
	if (skip != "") {
		nSkip++;
		File.append("SKIP\t" + cid + "\t" + skip, report);
		return;
	}
	detail = Verdict(text);
	if (startsWith(detail, "SKIP ")) {
		nSkip++;
		File.append("SKIP\t" + cid + "\t" + substring(detail, 5), report);
	} else if (detail == "") {
		nPass++;
		File.append("PASS\t" + cid, report);
	} else {
		nFail++;
		File.append("FAIL\t" + cid + "\t" + replace(replace(detail, "\n", " "), "\t", " "), report);
	}
}

// Runs one check and returns "" when it passed, or what went wrong.
function Verdict(text) {
	ResetState();
	q = call("java.lang.System.setProperty", "ijmtest.n", "0");
	q = call("java.lang.System.setProperty", "ijmtest.failed", "");
	q = call("java.lang.System.setProperty", "ijmtest.end", "");
	q = call("java.lang.System.setProperty", "ijmtest.mark", "");
	q = call("java.lang.System.setProperty", "ijmtest.skip", "");
	q = call("java.lang.System.setProperty", "ijmtest.capture", "");
	q = call("java.lang.System.setProperty", "ijmtest.child", text + "t_End();\n" + lib);
	err = eval("script", childJs);
	n = parseInt(call("java.lang.System.getProperty", "ijmtest.n"));
	failed = call("java.lang.System.getProperty", "ijmtest.failed");
	ended = call("java.lang.System.getProperty", "ijmtest.end");
	skipped = call("java.lang.System.getProperty", "ijmtest.skip");
	// a check that stopped while watching for dialogs leaves its watcher behind
	watching = call("java.lang.System.getProperty", "ijmtest.watching");
	if (watching == "1") {
		q = eval("script", "var w = Packages.ij.IJ.getProperty('ijmtest.watcher');"
			+ "if (w != null) Packages.java.awt.Toolkit.getDefaultToolkit().removeAWTEventListener(w);"
			+ "Packages.ij.IJ.setProperty('ijmtest.watcher', null); '';");
		q = call("java.lang.System.setProperty", "ijmtest.watching", "");
	}
	ResetState();
	if (lengthOf(err) > 0) return "stopped: " + err;
	if (lengthOf(skipped) > 0) return "SKIP " + skipped;
	if (ended != "1") return "did not reach its end";
	if (n == 0) return "asserted nothing";
	if (endsWith(failed, "; ")) failed = substring(failed, 0, lengthOf(failed) - 2);
	return failed;
}

function ResetState() {
	close("*");
	if (is("Batch Mode")) setBatchMode(false);
	run("Clear Results");
}
