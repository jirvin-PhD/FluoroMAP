#!/usr/bin/env bash
# IJM Book of Laws tests: the Headless entries about the launched process itself,
# its exit code, its console, a run that ends early, which no check inside a
# run can see. run all.sh runs this after its four runs.
#
#   bash "15 Headless launcher.sh" <Fiji folder> <report>
#
# Each case writes a tiny macro, starts one process on it with its output to a
# file, and stops that process by its own ID if it outlives its limit. No case
# starts the Fiji GUI, but each -batch case shows the launcher's splash unless
# the main class is named. The macro is given a file to write its marks to; a check
# reads the marks, the exit code ("alive" when stopped) and the output.
# "#### <id>" before a check names the rulebook entry it tests.

win() { cygpath -m "$1"; }
fiji="$(win "$1")"
report="$2"
exe="$fiji/fiji-windows-x64.exe"
java="$(ls "$fiji"/java/win64/*/bin/java.exe | head -n 1)"
cp="$fiji/jars/*;$fiji/plugins/*"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# The ways in: the Fiji launcher with -batch (L) and headless (H), ImageJ's
# own main class on Fiji's jars (J), as the rulebook runs ij.ImageJ -batch, and
# net.imagej.Main --headless straight from java with the launcher's flags (N).
# The launcher, a Windows GUI program, keeps a redirect of its output when its
# parent process is bash; started from cmd or PowerShell it writes to their
# console instead, and a redirect gets nothing. Here bash starts it, whatever
# started bash, so its output file gets what the macro prints.
L=("$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true --heap=2g -batch)
H=("$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true --heap=2g --headless --console -macro)
J=("$java" -Xmx2g "-Dplugins.dir=$fiji" -cp "$cp" ij.ImageJ -batch)
Opens=(--add-opens=java.base/java.lang=ALL-UNNAMED)
Main=(-Dscijava.app.unlock-modules=true -Dscijava.context.strict=false -Djava.awt.headless=true
	"-Dplugins.dir=$fiji" "-Dscijava.app.directory=$fiji" -cp "$cp"
	org.scijava.launcher.ClassLauncher net.imagej.Main --headless -macro)
N=("$java" -Xmx2g ${IJMTEST_JVM:-} "${Opens[@]}" "${Main[@]}")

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
# finish <case>: waits for it to exit, and stops it once it has marked nothing
# for 15 s (120 s, if it marks nothing at all)
finish() {
	local c="$1" t0=$SECONDS f="$tmp/$1/marks.txt"
	while kill -0 "${pid[$c]}" 2> /dev/null; do
		if { [ -s "$f" ] && [ $(($(date +%s) - $(stat -c %Y "$f"))) -ge 15 ]; } || [ $((SECONDS - t0)) -ge 120 ]; then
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
said() { grep -q -F -- "$2" "$tmp/$1/out.txt"; }
# ok <what went wrong> <test...>: notes what went wrong when the test fails
ok() { "${@:2}" || why="$why$1; "; }
is() { [ "$1" = "$2" ]; }
not() { ! "$@"; }
exists() { compgen -G "$1" > /dev/null; }
body=""
npass=0; nfail=0; nskip=0
verdict() { # <id>, after the tests
	if [ -z "$why" ]; then body="${body}PASS	$1"$'\n'; npass=$((npass + 1))
	else body="${body}FAIL	$1	${why%; }"$'\n'; nfail=$((nfail + 1)); fi
	why=""
}

#### an-unattended-run-s-silence-is-not-success-end-every-run-by-writing-a-marker
End='File.append("version " + getVersion() + ", Java " + call("java.lang.System.getProperty", "java.version") + ", " + call("java.lang.System.getProperty", "os.name") + " " + call("java.lang.System.getProperty", "os.version"), m);'
Error='File.append("start", m); x = NeverDeclared; File.append("END", m);'
Say='File.append("start", m); print("printed text"); q = eval("script", "throw new Error(\"script text\");"); showMessage("shown text"); File.append("shown", m); exit("exit text");'
Show='setBatchMode(true); newImage("shown", "8-bit black", 8, 8, 1); setBatchMode("exit and display"); File.append("start", m); selectImage("shown"); File.append("selected", m);'
# under the launcher, by its ID and then by its title: the title finds it on some runs only
ShowL='setBatchMode(true); newImage("shown", "8-bit black", 8, 8, 1); id = getImageID(); setBatchMode("exit and display"); File.append("start", m); selectImage(id); File.append("selected by ID", m); selectImage("shown"); File.append("selected", m);'
start endL "$End" "${L[@]}";  start endJ "$End" "${J[@]}"
start errorL "$Error" "${L[@]}";  start errorJ "$Error" "${J[@]}"
start sayL "$Say" "${L[@]}";  start sayJ "$Say" "${J[@]}"
start showL "$ShowL" "${L[@]}";  start showJ "$Show" "${J[@]}"
for c in endL endJ errorL errorJ sayL sayJ showL showJ; do finish $c; done
version="$(sed -n 's/^version //p' "$tmp/endL/marks.txt")"
ok "a clean end: the launcher exited ${code[endL]}" is "${code[endL]}" 0
ok "a clean end: ij.ImageJ -batch exited ${code[endJ]}" is "${code[endJ]}" 0
ok "an error: the launcher exited ${code[errorL]}, not 0" is "${code[errorL]}" 0
ok "an error: ij.ImageJ -batch exited ${code[errorJ]} rather than wait" is "${code[errorJ]}" alive
ok "an error: ij.ImageJ -batch's output named it" not said errorJ "NeverDeclared"
ok "an error: a line after it ran" not marked errorL END
carried=""
said errorL "NeverDeclared" && carried="$carried [the error]"
for t in "printed text" "script text" "shown text" "exit text"; do
	said sayL "$t" && carried="$carried [$t]"
	ok "ij.ImageJ -batch's output did not carry [$t]" said sayJ "$t"
done
ok "started from bash, the launcher's output carried only$carried" is "$carried" " [the error] [printed text] [script text] [shown text] [exit text]"
# the same macro started from cmd, which redirects the launcher's output itself
d="$tmp/sayC"
mkdir -p "$d"
printf 'm = getArgument();\n%s\n' "$Say" > "$d/case.ijm"
printf '@"%s" --heap=2g -batch "%s" "%s" > "%s" 2>&1\r\n' "$(cygpath -w "$exe")" "$(cygpath -w "$d/case.ijm")" \
	"$(cygpath -w "$d/marks.txt")" "$(cygpath -w "$d/out.txt")" > "$d/run.bat"
cmd //c "$(cygpath -w "$d/run.bat")" > /dev/null 2>&1 &
pid[sayC]=$!
finish sayC
for s in $(seq 1 30); do marked sayC shown && break; sleep 1; done
sleep 2
ok "started from cmd, the macro did not run" marked sayC shown
ok "started from cmd, the redirect got the macro's text" not said sayC "printed text"
ok "showMessage stopped the launcher's macro" marked sayL shown
ok "showMessage stopped ij.ImageJ -batch's macro" marked sayJ shown
ok "exit(message): the launcher exited ${code[sayL]}" is "${code[sayL]}" 0
ok "exit(message): ij.ImageJ -batch exited ${code[sayJ]}" is "${code[sayJ]}" 0
ok "selectImage by ID after exit and display: the launcher did not get past it" marked showL "selected by ID"
byTitle() { marked showL selected || said showL '"shown" not found'; }
ok "selectImage by title after exit and display: the launcher neither got past it nor stopped on \"not found\"" byTitle
ok "exit and display: the launcher exited ${code[showL]}" is "${code[showL]}" 0
ok "selectImage after exit and display: ij.ImageJ -batch got past it" not marked showJ selected
ok "selectImage after exit and display: ij.ImageJ -batch exited ${code[showJ]}" is "${code[showJ]}" alive
verdict an-unattended-run-s-silence-is-not-success-end-every-run-by-writing-a-marker

#### under-ij-imagej-batch-macro-setoptions-answers-no-dialog-until-the-thread-is-renamed
Ask='File.append("start", m); q = call("ij.Macro.setOptions", "width=7 "); Dialog.create("Size"); Dialog.addNumber("Width", 3); Dialog.show(); n = Dialog.getNumber(); File.append("width " + n, m); File.append("END", m);'
Name='q = eval("script", "Packages.java.lang.Thread.currentThread().setName('"'"'Run$_main'"'"'); '"'"'ok'"'"';"); '
start askL "$Ask" "${L[@]}";  start askJ "$Ask" "${J[@]}"
start namedJ "$Name$Ask" "${J[@]}";  start askN "$Ask" "${N[@]}"
for c in askL askJ namedJ askN; do finish $c; done
ok "under the launcher's -batch the options did not answer the dialog" marked askL "width 7"
ok "headless the options did not answer the dialog" marked askN "width 7"
ok "under ij.ImageJ -batch the macro did not start" marked askJ start
ok "under ij.ImageJ -batch the dialog was answered with the thread not renamed" not grep -q '^width' "$tmp/askJ/marks.txt"
ok "under ij.ImageJ -batch the macro exited ${code[askJ]} rather than wait" is "${code[askJ]}" alive
ok "the thread renamed, the options did not answer the dialog" marked namedJ "width 7"
ok "the thread renamed, the macro did not end" marked namedJ END
verdict under-ij-imagej-batch-macro-setoptions-answers-no-dialog-until-the-thread-is-renamed

#### the-fiji-2-18-launcher-s-output-reaches-a-redirect-only-from-bash-and-a-macro-error-exits-0
# headless: the launcher (H), and net.imagej.Main --headless straight from java (N)
Log='print("printed text"); File.append("start", m); s = getInfo("log"); File.append("log [" + s + "]", m);'
start logH "$Log" "${H[@]}"
start errorH "$Error" "${H[@]}";  start errorN "$Error" "${N[@]}"
for c in logH errorH errorN; do finish $c; done
ok "getInfo(\"log\") after a print did not return \"\"" marked logH "log []"
ok "started from bash, print reached no redirect" said logH "printed text"
ok "an error: the launcher exited ${code[errorH]}" is "${code[errorH]}" 0
ok "an error: the line before it did not run" marked errorH start
ok "an error: a line after it ran" not marked errorH END
ok "an error: started from bash, its text reached no redirect" said errorH "NeverDeclared"
ok "an error: net.imagej.Main --headless exited ${code[errorN]}" is "${code[errorN]}" 0
ok "an error: under net.imagej.Main --headless a line after it ran" not marked errorN END
verdict the-fiji-2-18-launcher-s-output-reaches-a-redirect-only-from-bash-and-a-macro-error-exits-0

#### a-headless-process-can-outlive-its-macro-decide-finished-from-the-marker-and-kill-by-process-id
# under ij.ImageJ -batch these errors wait
start ceilJ 'File.append("start", m); x = ceil(2.3); File.append("END", m);' "${J[@]}"
start varJ 'var a = 0; File.append("start", m); x = a[1]; File.append("END", m);' "${J[@]}"
# headless, nothing calls System.exit after the macro, so the process lasts as
# long as a thread that is not a daemon, whether the macro ended or failed;
# under -batch the legacy layer calls System.exit(0) after the macro
Thread='q = eval("script", "var t = new java.lang.Thread(function () { java.lang.Thread.sleep(600000); }); t.setDaemon(DAEMON); t.start(); \"\";"); File.append("start", m);'
start threadH "${Thread/DAEMON/false} File.append(\"END\", m);" "${H[@]}"
start threadErrorH "${Thread/DAEMON/false} x = NeverDeclared; File.append(\"END\", m);" "${H[@]}"
start daemonH "${Thread/DAEMON/true} File.append(\"END\", m);" "${H[@]}"
start threadL "${Thread/DAEMON/false} File.append(\"END\", m);" "${L[@]}"
# an idle thread counts: a thread pool whose one task has finished
start poolH 'q = eval("script", "var p = java.util.concurrent.Executors.newFixedThreadPool(1); p.execute(function () {}); \"\";"); File.append("END", m);' "${H[@]}"
for c in ceilJ varJ threadH threadErrorH daemonH threadL poolH; do finish $c; done
ok "ceil(): exited ${code[ceilJ]} rather than wait" is "${code[ceilJ]}" alive
ok "an index into a var holding no array: exited ${code[varJ]} rather than wait" is "${code[varJ]}" alive
ok "a line after an error ran" not marked ceilJ END
ok "a line after an error ran" not marked varJ END
ok "a thread left running: the macro did not end" marked threadH END
ok "a thread left running: the headless launcher exited ${code[threadH]} after the macro ended" is "${code[threadH]}" alive
ok "a thread left running, then an error: the line before it did not run" marked threadErrorH start
ok "a thread left running, then an error: a line after it ran" not marked threadErrorH END
ok "a thread left running, then an error: the headless launcher exited ${code[threadErrorH]}" is "${code[threadErrorH]}" alive
ok "a daemon thread (the control): the headless launcher did not exit" is "${code[daemonH]}" 0
ok "a thread left running: the launcher's -batch did not exit" is "${code[threadL]}" 0
ok "a thread pool, idle: the macro did not end" marked poolH END
ok "a thread pool, idle: the headless launcher exited ${code[poolH]} after the macro ended" is "${code[poolH]}" alive
verdict a-headless-process-can-outlive-its-macro-decide-finished-from-the-marker-and-kill-by-process-id

#### exit-message-is-a-deliberate-end-headless-not-a-death
start exitH 'File.append("start", m); exit("a deliberate refusal"); File.append("after", m);' "${H[@]}"
finish exitH
ok "the process exited ${code[exitH]}" is "${code[exitH]}" 0
ok "the line after exit ran" not marked exitH after
ok "the message reached neither stdout nor stderr" said exitH "a deliberate refusal"
verdict exit-message-is-a-deliberate-end-headless-not-a-death

#### under-the-launcher-s-batch-registering-macro-extensions-can-end-the-run
# which way a launch goes is a matter of its timing, so no count of either is
# asserted: the interpreter read half a second in says how the run must end
Ext='File.append("start", m); wait(500); s = eval("script", "Packages.ij.macro.Interpreter.getInstance() == null ? '"'"'none'"'"' : '"'"'set'"'"';"); File.append("interpreter " + s, m); run("Bio-Formats Macro Extensions"); Ext.getVersionNumber(v); File.append("registered " + v, m);'
for c in extL1 extL2 extL3 extL4; do start $c "$Ext" "${L[@]}"; finish $c; done
start extJ "$Ext" "${J[@]}"; start extN "$Ext" "${N[@]}"
for c in extJ extN; do finish $c; done
for c in extL1 extL2 extL3 extL4; do
	ok "the launcher exited ${code[$c]}" is "${code[$c]}" 0
	if marked $c "interpreter none"; then
		ok "with no current interpreter the macro ran past the registration" not grep -q registered "$tmp/$c/marks.txt"
	else
		ok "the macro never read the interpreter" marked $c "interpreter set"
		ok "with a current interpreter it did not register" grep -q "registered [0-9]" "$tmp/$c/marks.txt"
	fi
done
ok "under ij.ImageJ -batch it did not register" grep -q "registered [0-9]" "$tmp/extJ/marks.txt"
ok "headless it did not register" grep -q "registered [0-9]" "$tmp/extN/marks.txt"
verdict under-the-launcher-s-batch-registering-macro-extensions-can-end-the-run

#### the-adaptivethr-plugin-kills-the-jvm-headless
start adaptiveH 'List.setCommands; c = List.get("adaptiveThr "); if (c == "") { File.append("absent", m); exit; }
newImage("t", "8-bit ramp", 64, 64, 1); File.append("start", m);
run("adaptiveThr ", "using=[Weighted mean] from=23 then=-10"); File.append("after", m);' "${H[@]}"
finish adaptiveH
if marked adaptiveH absent; then
	body="${body}SKIP	the-adaptivethr-plugin-kills-the-jvm-headless	the adaptiveThr plugin is not installed"$'\n'; nskip=$((nskip + 1))
else
	ok "the macro never reached the plugin" marked adaptiveH start
	ok "the macro ran on after it" not marked adaptiveH after
	ok "no hs_err_pid log in the working folder" exists "$tmp/adaptiveH/hs_err_pid*.log"
	verdict the-adaptivethr-plugin-kills-the-jvm-headless
fi

#### headless-does-not-write-ij-prefs-txt
# its own home folder; the control saves the preferences explicitly, to show
# where they would have gone
Prefs='run("Conversions...", " "); s = call("ij.process.ImageConverter.getDoScaling"); File.append("scaling " + s, m);'
for c in prefsH prefsSavedH; do mkdir -p "$tmp/$c/home"; done
start prefsH "$Prefs" "$exe" "-Duser.home=$(win "$tmp/prefsH/home")" "${H[@]:1}"
start prefsSavedH "$Prefs"' q = call("ij.Prefs.savePreferences");' "$exe" "-Duser.home=$(win "$tmp/prefsSavedH/home")" "${H[@]:1}"
for c in prefsH prefsSavedH; do finish $c; done
ok "the options did not apply in the run" marked prefsH "scaling false"
ok "IJ_Prefs.txt was written" not exists "$tmp/prefsH/home/.imagej/IJ_Prefs.txt"
ok "the control found no IJ_Prefs.txt where it saved one" exists "$tmp/prefsSavedH/home/.imagej/IJ_Prefs.txt"
verdict headless-does-not-write-ij-prefs-txt

#### in-a-headless-jvm-start-net-imagej-main-headless-not-ij-imagej-batch
Run='File.append("start", m); newImage("t", "8-bit black", 4, 4, 1); run("Invert"); v = getPixel(0, 0); File.append("inverted " + v, m); print("printed text"); File.append("temp " + getDirectory("temp"), m);'
mkdir -p "$tmp/mainN/home" "$tmp/mainN/tmp"
start batchJ "$Run" "$java" -Xmx2g -Djava.awt.headless=true "-Dplugins.dir=$fiji" -cp "$cp" ij.ImageJ -batch
start mainN "$Run" "$java" -Xmx2g "${Opens[@]}" "-Duser.home=$(win "$tmp/mainN/home")" "-Djava.io.tmpdir=$(win "$tmp/mainN/tmp")" "${Main[@]}"
start noOpensN "$Run" "$java" -Xmx2g "${Main[@]}"
for c in batchJ mainN noOpensN; do finish $c; done
ok "ij.ImageJ -batch headless ran past run()" not grep -q inverted "$tmp/batchJ/marks.txt"
ok "ij.ImageJ -batch headless did not throw HeadlessException" said batchJ "HeadlessException"
ok "ij.ImageJ -batch headless: the exception was not building the menu bar" said batchJ "ij.Menus.addMenuBar"
ok "net.imagej.Main --headless did not run the macro's run()" marked mainN "inverted 255"
ok "net.imagej.Main --headless: print did not reach standard output" said mainN "printed text"
ok "net.imagej.Main --headless: the temp folder is not the one given" marked mainN "temp $(win "$tmp/mainN/tmp")/"
ok "without --add-opens the macro ran" not exists "$tmp/noOpensN/marks.txt"
ok "without --add-opens no Invalid service" said noOpensN "Invalid service: net.imagej.legacy.LegacyService"
verdict in-a-headless-jvm-start-net-imagej-main-headless-not-ij-imagej-batch

#### every-launch-reads-every-update-site-turn-the-check-off-for-unattended-runs
# the launcher's configurator prints the Java command it would run, and starts nothing
jaunch="$fiji/config/jaunch/jaunch-windows-x64.exe"
if [ -x "$jaunch" ]; then
	plan() { ( cd "$fiji" && "$jaunch" fiji-windows-x64 "$@" 2>&1 ) | tr -d '\r'; }
	has() { printf '%s\n' "$1" | grep -q -x -F -- "$2"; }
	good="$(plan -Dimagej.updater.disableAutocheck=true --headless --console -macro x.ijm)"
	dashes="$(plan -Dimagej.updater.disableAutocheck=true -- --headless -macro x.ijm)"
	after="$(plan --headless -Dimagej.updater.disableAutocheck=true -macro x.ijm)"
	ok "the plain line does not make the JVM headless" has "$good" "-Djava.awt.headless=true"
	ok "the plain line does not pass the updater property" has "$good" "-Dimagej.updater.disableAutocheck=true"
	ok "after --, --headless still made the JVM headless" not has "$dashes" "-Djava.awt.headless=true"
	ok "after --, --headless did not reach ImageJ's main class unread" has "$dashes" "--headless"
	ok "a -D after --headless did not reach the JVM" has "$after" "-Dimagej.updater.disableAutocheck=true"
	verdict every-launch-reads-every-update-site-turn-the-check-off-for-unattended-runs
else
	body="${body}SKIP	every-launch-reads-every-update-site-turn-the-check-off-for-unattended-runs	no jaunch configurator in config/jaunch"$'\n'; nskip=$((nskip + 1))
fi

#### under-the-launcher-s-batch-a-splash-stays-on-screen-until-another-window-opens-name-the-main-class
# the windows each launch shows, read from inside its macro; then, under the main class
# named, the commands the entry names
Shown='q = eval("script", "var w = java.awt.Window.getWindows(), n = 0, s = \"\"; for (var i = 0; i < w.length; i++) if (w[i].isVisible()) { n++; s = s + w[i].getWidth() + \"x\" + w[i].getHeight() + \" \"; } n + \" \" + s;"); File.append("visible " + q, m);'
Skeleton='newImage("s", "8-bit black", 32, 32, 1); setColor(255); drawLine(4, 16, 28, 16); drawLine(16, 4, 16, 28); run("Skeletonize (2D/3D)"); run("Analyze Skeleton (2D/3D)", "prune=none"); File.append("skeleton " + nImages, m); r = eval("script", "\"script ran\""); File.append(r, m);'
start splashL "$Shown" "${L[@]}"
finish splashL
start noSplashL "$Shown" "$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true --heap=2g --no-splash -batch
finish noSplashL
start mainL "$Shown $Skeleton" "$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true --heap=2g --main-class=net.imagej.Main -batch
finish mainL
seen() { sed -n 's/^visible \([0-9]*\).*/\1/p' "$tmp/$1/marks.txt" 2> /dev/null; }
ok "the plain -batch launch showed no window ($(seen splashL))" not is "$(seen splashL)" 0
ok "the plain -batch launch did not run" not is "$(seen splashL)" ""
ok "--no-splash showed no window ($(seen noSplashL))" not is "$(seen noSplashL)" 0
ok "--main-class=net.imagej.Main showed a window: $(grep visible "$tmp/mainL/marks.txt" 2> /dev/null)" is "$(seen mainL)" 0
ok "under the main class named, Analyze Skeleton did not make its image" marked mainL "skeleton 2"
ok "under the main class named, eval(\"script\") did not run" marked mainL "script ran"
verdict under-the-launcher-s-batch-a-splash-stays-on-screen-until-another-window-opens-name-the-main-class

{
	echo "IJM Book of Laws tests"
	echo "ImageJ $version, launcher, $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "## 15 Headless (launcher)"
	printf '%s' "$body"
	echo
	echo "$npass PASS, $nfail FAIL, $nskip SKIP"
	echo "END"
} > "$report"
