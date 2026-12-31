#!/usr/bin/env bash
# IJM Book of Laws tests: the Thresholding entry about a preference carried from one
# session to the next, which no check inside a run can see. run all.sh runs
# this after its four runs.
#
#   bash "10 Thresholding and binary images launcher.sh" <Fiji folder> <report>
#
# Each session is ImageJ's own main class on Fiji's jars, ij.ImageJ -batch,
# started one after another with a scratch home folder, so the preferences it
# reads and writes are <scratch>/.imagej/IJ_Prefs.txt and never the user's own.
# A session saves its preferences as quitting does, with Prefs.savePreferences,
# since -batch exits without saving, and only when ImageJ's preferences folder
# is that scratch one: ImageJ takes the current folder or its own folder instead
# when either holds an IJ_Prefs.txt. "#### <id>" before a check names the rulebook
# entry it tests.

win() { cygpath -m "$1"; }
fiji="$(win "$1")"
report="$2"
java="$(ls "$fiji"/java/win64/*/bin/java.exe | head -n 1)"
cp="$fiji/jars/*;$fiji/plugins/*"
tmp="$(mktemp -d)"
# a session still running when this script ends is stopped before the cleanup
spid=""
stop() { taskkill //F //T //PID "$(cat "/proc/$1/winpid" 2> /dev/null)" > /dev/null 2>&1; kill "$1" 2> /dev/null; }
trap '[ -n "$spid" ] && stop "$spid"; wait 2> /dev/null; rm -rf "$tmp"' EXIT
trap 'exit 1' INT TERM
home="$tmp/home"
mkdir -p "$home"
J=("$java" -Xmx2g "-Duser.home=$(win "$home")" "-Dplugins.dir=$fiji" -cp "$cp" ij.ImageJ -batch)

# session <case> <macro>: runs it to the end in its own folder, with the
# macro's first line m = getArgument(), the file it writes its marks to;
# stops it by its own ID if it outlives 120 s
session() {
	local d="$tmp/$1"
	mkdir -p "$d"
	printf 'm = getArgument();\n%s\n' "$2" > "$d/case.ijm"
	( cd "$d" && exec "${J[@]}" "$(win "$d/case.ijm")" "$(win "$d/marks.txt")" ) > "$d/out.txt" 2>&1 &
	spid=$!
	local t0=$SECONDS
	while kill -0 "$spid" 2> /dev/null; do
		if [ $((SECONDS - t0)) -ge 120 ]; then
			stop "$spid"
			break
		fi
		sleep 0.5
	done
	wait "$spid" 2> /dev/null
	spid=""
}

marked() { grep -q -x -F -- "$2" "$tmp/$1/marks.txt" 2> /dev/null; }
# ok <what went wrong> <test...>: notes what went wrong when the test fails
ok() { "${@:2}" || why="$why$1; "; }
is() { [ "$1" = "$2" ]; }
body=""
npass=0; nfail=0; nskip=0
verdict() { # <id>, after the tests
	if [ -z "$why" ]; then body="${body}PASS	$1"$'\n'; npass=$((npass + 1))
	else body="${body}FAIL	$1	${why%; }"$'\n'; nfail=$((nfail + 1)); fi
	why=""
}
# the black-background bit of prefs.options in the scratch preferences, or "none"
bit() {
	local v
	v="$(sed -n 's/^prefs\.options=\([0-9]*\).*/\1/p' "$home/.imagej/IJ_Prefs.txt" 2> /dev/null)"
	if [ -z "$v" ]; then echo none; else echo $(((v >> 4) & 1)); fi
}

#### binary-polarity-comes-from-binary-options-persisted-from-earlier-sessions-unless-set
# A mask's polarity: Convert to Mask of a patch of 200 on 0 at a cut of 100.
# "black" is a normal LUT (white objects on black), "white" an inverting one,
# then the pixel values of the patch and of the background.
Mask='function Polarity() { newImage("p", "8-bit black", 10, 10, 1); setColor(200); fillRect(0, 0, 4, 10); setThreshold(100, 255); run("Convert to Mask"); s = "white"; if (!is("Inverting LUT")) s = "black"; s = s + " " + getPixel(0, 0) + "/" + getPixel(9, 0); close("p"); return s; }
function Save() { d = call("ij.Prefs.getPrefsDir"); h = call("java.lang.System.getProperty", "user.home"); if (!startsWith(d, h)) return "not saved, the preferences folder is " + d; q = call("ij.Prefs.savePreferences"); return "saved"; }'
# the user's own preferences file, to show it was not touched
own="$HOME/.imagej/IJ_Prefs.txt"
before="$(cksum "$own" 2> /dev/null)"
# The first session starts from no preferences file, so on ImageJ's default
# (black), and turns the option off with the Binary Options command; the next
# starts white, from the file, and turns it on again with setOption.
session s1 "$Mask"'
File.append("version " + getVersion(), m);
File.append("fresh " + Polarity(), m);
run("Options...", "iterations=1 count=1");
File.append("set " + Polarity(), m);
r = Save();
File.append(r, m);
File.append("END", m);'
bit1="$(bit)"
session s2 "$Mask"'
File.append("read " + Polarity(), m);
setOption("BlackBackground", true);
File.append("set " + Polarity(), m);
r = Save();
File.append(r, m);
File.append("END", m);'
bit2="$(bit)"
session s3 "$Mask"'
File.append("read " + Polarity(), m);
File.append("END", m);'
version="$(sed -n 's/^version //p' "$tmp/s1/marks.txt")"
ok "the first session did not finish" marked s1 END
ok "the second session did not finish" marked s2 END
ok "the third session did not finish" marked s3 END
ok "the first session did not save, or not into the scratch home" marked s1 saved
ok "the second session did not save, or not into the scratch home" marked s2 saved
ok "with no preferences file the first mask was not black, 255 on 0" marked s1 "fresh black 255/0"
ok "Binary Options without black did not make the next mask white, 255 on 0" marked s1 "set white 255/0"
ok "it saved prefs.options with the black bit [$bit1], not 0" is "$bit1" 0
ok "the next session's first mask was not white, 255 on 0" marked s2 "read white 255/0"
ok "setOption(\"BlackBackground\", true) did not make the next mask black, 255 on 0" marked s2 "set black 255/0"
ok "setOption saved prefs.options with the black bit [$bit2], not 1" is "$bit2" 1
ok "the session after a macro's setOption did not start black, 255 on 0" marked s3 "read black 255/0"
ok "the user's own IJ_Prefs.txt changed" is "$(cksum "$own" 2> /dev/null)" "$before"
verdict binary-polarity-comes-from-binary-options-persisted-from-earlier-sessions-unless-set

{
	echo "IJM Book of Laws tests"
	echo "ImageJ $version, launcher, $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "## 10 Thresholding and binary images (launcher)"
	printf '%s' "$body"
	echo
	echo "$npass PASS, $nfail FAIL, $nskip SKIP"
	echo "END"
} > "$report"
