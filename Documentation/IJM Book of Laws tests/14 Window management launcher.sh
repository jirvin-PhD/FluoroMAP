#!/usr/bin/env bash
# IJM Book of Laws tests: the Window management entries about how Fiji is started,
# which no check inside a run can see: the [gui] run shows the toolbar itself
# before any check runs, and a build with no script engine is not the build the
# runs use. run all.sh runs this after its four runs.
#
#   bash "14 Window management launcher.sh" <Fiji folder> <report>
#
# Each case writes a tiny macro, starts one process on it with its output to a
# file, and stops that process by its own ID if it outlives its limit. The
# -macro case builds the ImageJ window and, for its control, shows it for a
# moment. The macro is given a file to write its marks to; a check reads the
# marks, the exit code ("alive" when stopped) and the output.
# "#### <id>" before a check names the rulebook entry it tests.

win() { cygpath -m "$1"; }
fiji="$(win "$1")"
report="$2"
exe="$fiji/fiji-windows-x64.exe"
java="$(ls "$fiji"/java/win64/*/bin/java.exe | head -n 1)"
cp="$fiji/jars/*;$fiji/plugins/*"
ijjar="$(ls "$fiji"/jars/ij-*.jar | head -n 1)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# The ways in: the Fiji launcher with -macro (M), ImageJ's own main class on
# Fiji's jars (J), and on ImageJ's jar alone (I): a build with no script engine,
# since Java 21 has none of its own. I runs in the case's own folder with no
# plugins folder there, so nothing from Fiji is on its class path.
mkdir -p "$tmp/home"
M=("$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true "-Duser.home=$(win "$tmp/home")" --heap=2g -macro)
J=("$java" -Xmx2g "-Dplugins.dir=$fiji" -cp "$cp" ij.ImageJ -batch)
I=("$java" -Xmx2g -cp "$ijjar" ij.ImageJ -batch)

declare -A pid code
# start <case> <macro> <command...>: runs <command> <macro file> <marks file>
# in the case's own folder; the macro's first line is m = getArgument();
start() {
	local c="$1" d="$tmp/$1"
	mkdir -p "$d"
	printf 'm = getArgument();\n%s\n' "$2" > "$d/case.ijm"
	shift 2
	( cd "$d" && exec "$@" "$(win "$d/case.ijm")" "$(win "$d/marks.txt")" ) > "$d/out.txt" 2>&1 &
	pid[$c]=$!
}
# finish <case> [END]: waits for it to exit, and stops it once it has marked
# nothing for 15 s (120 s, if it marks nothing at all), or with END, once it
# has marked END: a -macro run outlives its macro
finish() {
	local c="$1" t0=$SECONDS f="$tmp/$1/marks.txt"
	while kill -0 "${pid[$c]}" 2> /dev/null; do
		if { [ "$2" = END ] && grep -q -x END "$f" 2> /dev/null; } \
			|| { [ -s "$f" ] && [ $(($(date +%s) - $(stat -c %Y "$f"))) -ge 15 ]; } || [ $((SECONDS - t0)) -ge 120 ]; then
			taskkill //F //T //PID "$(cat "/proc/${pid[$c]}/winpid")" > /dev/null 2>&1
			kill "${pid[$c]}" 2> /dev/null
			wait "${pid[$c]}" 2> /dev/null
			code[$c]=alive
			return
		fi
		sleep 0.5
	done
	wait "${pid[$c]}"
	code[$c]=$?
}

marked() { grep -q -x -F -- "$2" "$tmp/$1/marks.txt" 2> /dev/null; }
# ok <what went wrong> <test...>: notes what went wrong when the test fails
ok() { "${@:2}" || why="$why$1; "; }
is() { [ "$1" = "$2" ]; }
not() { ! "$@"; }
body=""
npass=0; nfail=0; nskip=0
verdict() { # <id>, after the tests
	if [ -z "$why" ]; then body="${body}PASS	$1"$'\n'; npass=$((npass + 1))
	else body="${body}FAIL	$1	${why%; }"$'\n'; nfail=$((nfail + 1)); fi
	why=""
}

#### fiji-started-from-a-command-line-with-macro-keeps-the-toolbar-hidden
# the frame's toString: name, x, y, WIDTHxHEIGHT, then its state; read again
# after a wait, and, the control, after showing it as a normal start does
Show="var c = Packages.net.imagej.legacy.IJ1Helper.getLegacyContext(), loader = c.getClass().getClassLoader();
var ui = c.service(Packages.java.lang.Class.forName('org.scijava.ui.UIService', true, loader)).getDefaultUI();
Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () { ui.show(); } }));
var ij = Packages.ij.IJ.getInstance(), t0 = Packages.java.lang.System.currentTimeMillis();
while (!ij.isShowing() && Packages.java.lang.System.currentTimeMillis() - t0 < 5000) Packages.java.lang.Thread.sleep(50); '';"
Toolbar='File.append("version " + getVersion(), m);
s = call("ij.IJ.getInstance"); File.append("at start " + s, m);
v = eval("script", "\"\" + IJ.getInstance().isVisible();"); File.append("visible " + v, m);
wait(2000); s = call("ij.IJ.getInstance"); File.append("later " + s, m);
q = eval("script", File.openAsString(File.getDirectory(m) + "show.js"));
s = call("ij.IJ.getInstance"); File.append("shown " + s, m); File.append("END", m);'
mkdir -p "$tmp/hiddenM"
printf '%s\n' "$Show" > "$tmp/hiddenM/show.js"
start hiddenM "$Toolbar" "${M[@]}"
finish hiddenM END
version="$(sed -n 's/^version //p' "$tmp/hiddenM/marks.txt")"
ok "the macro did not run" marked hiddenM END
ok "isVisible() did not read false" marked hiddenM "visible false"
ok "at the start the toolbar did not read 0x0,invalid,hidden" grep -q '^at start .*,0x0,invalid,hidden,' "$tmp/hiddenM/marks.txt"
ok "2 s later the toolbar was no longer hidden" grep -q '^later .*,hidden,' "$tmp/hiddenM/marks.txt"
ok "the control: shown, the toolbar still read hidden" not grep -q '^shown .*,hidden,' "$tmp/hiddenM/marks.txt"
ok "the control: shown, the toolbar still read 0x0" not grep -q '^shown .*,0x0,' "$tmp/hiddenM/marks.txt"
verdict fiji-started-from-a-command-line-with-macro-keeps-the-toolbar-hidden

#### eval-script-depends-on-the-installation-and-a-build-without-an-engine-returns-and-carries-on
Eval='File.append("start", m);
r = eval("script", "\"ok \" + (1 + 2);"); File.append("script [" + r + "]", m);
r = eval("js", "\"ok \" + (1 + 2);"); File.append("js [" + r + "]", m);
File.append("END", m);'
# the same eval in a macro run as ImageJ runs one from its menus: Macro_Runner
# renames the thread it runs on to end in "_Macro$", which Macro.abort looks for
Menu='p = File.getDirectory(m) + "inner.ijm";
q = call("ij.IJ.runPlugIn", "ij.plugin.Macro_Runner", p); File.append("returned", m);'
for c in menuI menuJ; do
	mkdir -p "$tmp/$c"
	printf 'm = "%s";\nFile.append("inner start", m);\nr = eval("script", "\\"ok \\" + (1 + 2);");\nFile.append("inner script [" + r + "]", m);\n' \
		"$(win "$tmp/$c/marks.txt")" > "$tmp/$c/inner.ijm"
done
start evalI "$Eval" "${I[@]}";  start evalJ "$Eval" "${J[@]}"
start menuI "$Menu" "${I[@]}";  start menuJ "$Menu" "${J[@]}"
for c in evalI evalJ menuI menuJ; do finish $c; done
ok "the control: on Fiji's jars eval(\"script\") did not return its value" marked evalJ "script [ok 3]"
ok "the control: on Fiji's jars eval(\"js\") did not return its value" marked evalJ "js [ok 3]"
ok "the control: on Fiji's jars the menu-run macro's eval did not return its value" marked menuJ "inner script [ok 3]"
ok "on ImageJ's jar alone eval(\"script\") did not return \"\"" marked evalI "script []"
ok "on ImageJ's jar alone eval(\"js\") did not return \"\"" marked evalI "js []"
ok "on ImageJ's jar alone the macro did not reach its end" marked evalI END
ok "on ImageJ's jar alone the process exited ${code[evalI]}" is "${code[evalI]}" 0
n="$(grep -c -F "Could not find JavaScript engine" "$tmp/evalI/out.txt")"
ok "on ImageJ's jar alone the output said Could not find JavaScript engine $n times, not once per call" is "$n" 2
ok "on ImageJ's jar alone the menu-run macro's eval did not return \"\"" marked menuI "inner script []"
ok "on ImageJ's jar alone the menu-run macro did not return to its caller" marked menuI returned
verdict eval-script-depends-on-the-installation-and-a-build-without-an-engine-returns-and-carries-on

{
	echo "IJM Book of Laws tests"
	echo "ImageJ $version, launcher, $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "## 14 Window management (launcher)"
	printf '%s' "$body"
	echo
	echo "$npass PASS, $nfail FAIL, $nskip SKIP"
	echo "END"
} > "$report"
