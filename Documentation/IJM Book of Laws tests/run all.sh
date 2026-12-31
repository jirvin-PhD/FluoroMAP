#!/usr/bin/env bash
# IJM Book of Laws tests: run the suite every way Fiji runs a macro unattended, then
# merge the reports into one.
#
#   bash "run all.sh" <Fiji folder> [report] [file filter] [check filter]
#
# Close any Fiji first. Four runs, one after another, since a Fiji that is
# running can capture the next launch:
#   headless   --headless --console -macro run.ijm   unflagged checks, [headless]
#   display    -batch run.ijm                        [display]
#   windows    -macro run.ijm                        [windows]
#   shown      -macro gui.ijm                        [gui]
# then each chapter's launcher script, for rules about the launcher itself.
# A run ends when its report's last line is END, or after 30 minutes; its
# process is then stopped by its own ID, since a -macro run outlives its macro.
# IJMTEST_RUNS names the runs to make, of "headless display windows shown
# launcher" (all of them by default); only headless puts nothing on screen.
# Each run has the updater's start-up check off and a home folder of its own.
# IJMTEST_JVM, when set, is passed to every Fiji the suite starts: more JVM
# arguments, split at spaces (a java.util.prefs factory, say, so that ImageJ2's
# preferences, which live in the Windows registry, are not written).
#
# The [gui] run shows the ImageJ window the way a normal start does. To run
# the suite in a Fiji started normally instead (Plugins > Macros > Run...,
# run.ijm, which writes "report gui.txt"), merge that report in by hand:
#   bash "run all.sh" --merge <merged report> <reports...>
#
# The merged report gives each check once: the verdict of the first run that
# did not skip it, in the order above. An unflagged check runs in all four,
# and any check whose verdicts differ between runs is listed at the end.

here="$(cd "$(dirname "$0")" && pwd)"

merge() {
	out="$1"; shift
	gawk -v out="$out" '
	FNR == 1 {
		run++
		mode[run] = FILENAME
		if (FILENAME ~ /headless/) mode[run] = "headless"
		else if (FILENAME ~ /display/) mode[run] = "-batch"
		else if (FILENAME ~ /windows/) mode[run] = "-macro"
		else if (FILENAME ~ /shown/) mode[run] = "-macro, window shown"
		else if (FILENAME ~ /gui/) mode[run] = "Plugins > Macros > Run"
		else if (FILENAME ~ /launcher/) mode[run] = "launcher"
		if (mode[run] ~ /shown|Plugins/) gui = 1
	}
	FNR == 2 && run == 1 { split($0, h, ", "); header = h[1] ", " h[2] ", " h[3] }
	/^## / { chapter = substr($0, 4); next }
	/^(PASS|FAIL|SKIP)\t/ {
		split($0, f, "\t")
		id = f[2]
		if (!(id in seen)) { seen[id] = 1; order[++n] = id; chap[id] = chapter }
		got[id, run] = f[1]
		why[id, run] = f[3]
	}
	END {
		print "IJM Book of Laws tests" > out
		print header > out
		printf "runs: " > out
		for (r = 1; r <= run; r++) printf "%s%s", (r > 1 ? ", " : ""), mode[r] > out
		print "" > out
		last = ""
		for (i = 1; i <= n; i++) {
			id = order[i]
			if (chap[id] != last) { print "\n## " chap[id] > out; last = chap[id] }
			# when every run skipped it, say why from a run that could have run it
			v = "SKIP"; d = why[id, 1]
			for (r = 1; r <= run; r++) if (got[id, r] == "SKIP" && why[id, r] !~ /^needs /) d = why[id, r]
			for (r = 1; r <= run; r++) if (got[id, r] != "SKIP" && got[id, r] != "") { v = got[id, r]; d = why[id, r]; break }
			count[v]++
			line = v "\t" id
			if (v == "SKIP" && !gui && d ~ /window on screen/) d = d ", in Fiji started normally"
			if (v != "PASS") line = line "\t" d
			print line > out
			all = ""; kinds = 0; delete kind
			for (r = 1; r <= run; r++) if (got[id, r] != "SKIP" && got[id, r] != "") {
				all = all " " mode[r] " " got[id, r] ";"
				if (!(got[id, r] in kind)) { kind[got[id, r]] = 1; kinds++ }
			}
			if (kinds > 1) differ[id] = all
		}
		k = 0
		for (i = 1; i <= n; i++) if (order[i] in differ) k++
		if (k > 0) {
			print "\nVerdicts that differ between runs:" > out
			for (i = 1; i <= n; i++) { id = order[i]; if (id in differ) print id "\t" differ[id] > out }
		}
		print "\n" count["PASS"] + 0 " PASS, " count["FAIL"] + 0 " FAIL, " count["SKIP"] + 0 " SKIP" > out
		print "END" > out
	}' "$@"
}

if [ "$1" = "--merge" ]; then
	shift
	merge "$@"
	cat "$1"
	exit 0
fi

fiji="$1"
report="${2:-$here/report.txt}"
filter="$3|$4"
exe="$fiji/fiji-windows-x64.exe"
[ -x "$exe" ] || exe="$fiji/ImageJ-win64.exe"
[ -x "$exe" ] || { echo "no Fiji launcher in $fiji"; exit 1; }
work="$(dirname "$report")"
# The runs to make: all of them, or the ones IJMTEST_RUNS names, of
# "headless display windows shown launcher". All but headless put windows on
# the screen.
runs=" ${IJMTEST_RUNS:-headless display windows shown launcher} "
want() { case "$runs" in *" $1 "*) return 0 ;; esac; return 1; }
path() { if command -v cygpath > /dev/null; then cygpath -w "$1"; else printf '%s' "$1"; fi; }

# Each run starts with the updater's start-up check off, since a launch
# otherwise reads every update site, and with a home folder of its own, so
# nothing under the user's home, ImageJ's preferences included, is read or
# written. The folder is removed after the run.
one() { # <mode name> <report> <macro> <launcher arguments...>
	name="$1"; rep="$2"; macro="$3"; shift 3
	rm -f "$rep"
	home="$work/home $name"
	mkdir -p "$home"
	"$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true "-Duser.home=$(path "$home")" "$@" "$here/$macro" "$rep|$filter" > /dev/null 2>&1 &
	pid=$!
	for s in $(seq 1 900); do
		sleep 2
		[ -f "$rep" ] && [ "$(tail -n 1 "$rep" | tr -d '\r')" = "END" ] && break
		kill -0 "$pid" 2> /dev/null || break
	done
	kill "$pid" 2> /dev/null
	wait "$pid" 2> /dev/null
	rm -rf "$home"
	if [ ! -f "$rep" ] || [ "$(tail -n 1 "$rep" | tr -d '\r')" != "END" ]; then
		echo "$name: the run ended without END; its report is $rep"
		[ -f "$rep" ] || echo "IJM Book of Laws tests" > "$rep"
	fi
	reports+=("$rep")
}

reports=()
want headless && one headless "$work/report headless.txt" run.ijm --heap=2g --headless --console -macro
want display && one display "$work/report display.txt" run.ijm --heap=2g -batch
want windows && one windows "$work/report windows.txt" run.ijm --heap=2g -macro
want shown && one shown "$work/report shown.txt" gui.ijm --heap=2g -macro
# A rule about the launcher process itself is checked from outside it, by a
# chapter's launcher script, which writes a report in the same format.
for s in "$here"/[0-9][0-9]*launcher.sh; do
	want launcher || break
	[ -f "$s" ] || continue
	n="$(basename "$s" | cut -c1-2)"
	rep="$work/report launcher $n.txt"
	rm -f "$rep"
	bash "$s" "$fiji" "$rep"
	[ -f "$rep" ] && [ "$(tail -n 1 "$rep" | tr -d '\r')" = "END" ] || echo "$(basename "$s"): its report did not end with END"
	[ -f "$rep" ] && reports+=("$rep")
done
merge "$report" "${reports[@]}"
cat "$report"
