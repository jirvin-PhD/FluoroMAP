#!/usr/bin/env bash
#
# verify.sh - structural checks for the FluoroMAP repository.
#
#   ./verify.sh                every check: the text checks, with the script
#                              engine checks (Java) running beside them (about
#                              2 minutes)
#   ./verify.sh --quick        the text checks only (about a minute; no Java,
#                              no Fiji)
#   ./verify.sh --review       also print the read-the-hits sweeps; they are
#                              listed as REVIEW, never PASS or FAIL
#   ./verify.sh --csv <file>   also check every row of a results CSV parses
#   VERIFY_JOBS=N ./verify.sh  how many of the Java checks run at once (4; 1
#                              runs every check in turn, about 9 minutes)
#
# Options combine. Runs in bash on Windows (Git Bash), macOS and Linux, from any
# directory: it changes to its own folder, the repository root. Needs gawk, and
# for the engine checks a Fiji (FIJI_DIR). Exits 1 if any check FAILs, 0
# otherwise.
# Writes nothing into the repository: everything temporary goes in one mktemp
# directory, removed on exit.
#
# What each check guards, and when it matters, is tabled in the guidelines,
# *Verification after any structural edit*.

# Fiji.app. Either path form works. Set it per run: FIJI_DIR=... ./verify.sh
FIJI_DIR="${FIJI_DIR:-/path/to/Fiji}"

QUICK=0; REVIEW=0; CSV=""
while [ $# -gt 0 ]; do
	case "$1" in
		--quick)  QUICK=1 ;;
		--review) REVIEW=1 ;;
		--csv)    shift; CSV="${1:-}"; [ -n "$CSV" ] || { echo "--csv needs a file"; exit 2; } ;;
		-h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
		*) echo "unknown option: $1 (try --help)"; exit 2 ;;
	esac
	shift
done
[ -n "$CSV" ] && CSV="$(cd "$(dirname "$CSV")" 2>/dev/null && pwd)/$(basename "$CSV")"

cd "$(dirname "$0")" || exit 2

TMP="$(mktemp -d)" || exit 2
# The folder holds a file for each function of every macro, two for each, and
# Windows takes 10 to 25 s to delete them: the delete runs on in the
# background, its output nowhere, so the run ends at its summary
trap '( rm -rf "$TMP" >/dev/null 2>&1 & )' EXIT

# ONE SET OF TOOLS ON EVERY SYSTEM. A Mac has no timeout, may have no md5sum, and
# its awk, like some Linuxes', is not gawk. Each one missing becomes a small
# command of that name in a folder of this run's own, first on the PATH, so the
# checks (and xargs, which sees no shell function) call the same names everywhere.
command -v gawk >/dev/null 2>&1 || { echo "verify.sh needs gawk: brew install gawk on a Mac, apt install gawk or the like on Linux"; exit 2; }
mkdir "$TMP/bin" || exit 2
tool() { cat > "$TMP/bin/$1" && chmod +x "$TMP/bin/$1"; }
awk --version </dev/null 2>/dev/null | head -n 1 | grep -q '^GNU Awk' || tool awk <<'EOF'
#!/bin/sh
exec gawk "$@"
EOF
command -v md5sum >/dev/null 2>&1 || tool md5sum <<'EOF'
#!/bin/sh
exec md5 -r "$@"
EOF
command -v timeout >/dev/null 2>&1 || tool timeout <<'EOF'
#!/bin/sh
seconds="$1"; shift
"$@" &
job=$!
( sleep "$seconds"; kill "$job" ) >/dev/null 2>&1 &
watch=$!
wait "$job"; status=$?
kill "$watch" 2>/dev/null
exit $status
EOF
PATH="$TMP/bin:$PATH"
# What Java's class path is joined with, and a tab, which a Mac's sed cannot write as \t
CPSEP=":"
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) CPSEP=";" ;; esac
TAB=$'\t'

SHIPPED=("0 Main menu" "1 ROI selection" "2 Measurement routines" "Shared scripts")
SEG="1 ROI selection"
MEAS="2 Measurement routines"
AUTO="$SEG/Automated ROI selection"
MAN="$SEG/Manual ROI selection"
SETUP="$SEG/1 Setup.ijm"
IP_A="$AUTO/2 Image processing automatic.ijm"; IP_M="$MAN/2 Image processing.ijm"
SEP_A="$AUTO/3 Cell separation.ijm";           SEP_M="$MAN/3 ROI selection.ijm"
QC="$AUTO/3.5 Optional quality check.ijm"
LAUNCHER="0 Main menu/FluoroMAP Main Menu.js"

#----------------------------------------------------------------------------
# Bookkeeping
#----------------------------------------------------------------------------

CHECKS=(); RESULTS=(); NOTES=()
record() { CHECKS+=("$CUR"); RESULTS+=("$1"); NOTES+=("$2"); printf '    => %s  %s\n' "$1" "$2"; }
pass()   { record PASS "$*"; }
fail()   { record FAIL "$*"; }
skip()   { record SKIP "$*"; }
review() { record REVIEW "$*"; }
run() {
	CUR="$1"
	local before=${#CHECKS[@]}
	printf '\n--- %s\n' "$CUR"
	"check_$CUR"
	[ ${#CHECKS[@]} -gt "$before" ] || record FAIL "the check recorded no result"
}
indent() { sed 's/^/      /'; }

# THE PARALLEL CHECKS. The Java checks and the lint, which read the lists and
# write only temporary files of their own, start in the background as soon as
# the lists exist (pstart) and run VERIFY_JOBS at a time while the text checks
# run; pfinish then prints each one's output and records its results in the
# order pstart was given, so the output and the summary read as a run in turn
# would. Each runs in a subshell: it must write no file another check writes
# and set nothing a later check reads. The whole run takes
# 7 to 9 minutes in turn and 2 to 2.5 with four at once.
JOBS="${VERIFY_JOBS:-4}"
case "$JOBS" in ''|*[!0-9]*) JOBS=4 ;; esac
PAR_NAMES=(); PAR_SCHED=""
pstart() {
	PAR_NAMES=("$@")
	[ "$JOBS" -le 1 ] && return
	[ $QUICK -eq 1 ] || find_java
	(
		local i=0 name k pid alive pids=""
		for name in "$@"; do
			# A place is free when fewer than JOBS still run (wait -n needs a newer
			# bash than a Mac's own, 3.2)
			while :; do
				alive=0
				for pid in $pids; do kill -0 "$pid" 2>/dev/null && alive=$((alive + 1)); done
				[ $alive -lt "$JOBS" ] && break
				sleep 0.2
			done
			(
				CHECKS=(); RESULTS=(); NOTES=()
				run "$name" > "$TMP/par.$i.out" 2>&1
				for k in "${!CHECKS[@]}"; do
					printf '%s\037%s\037%s\036' "${CHECKS[$k]}" "${RESULTS[$k]}" "${NOTES[$k]}"
				done > "$TMP/par.$i.rec"
				: > "$TMP/par.$i.done"
			) &
			pids="$pids $!"; i=$((i + 1))
		done
		wait
	) &
	PAR_SCHED=$!
}
pfinish() {
	local i name c r n
	if [ -z "$PAR_SCHED" ]; then
		for name in "${PAR_NAMES[@]}"; do run "$name"; done
		return
	fi
	for i in "${!PAR_NAMES[@]}"; do
		while [ ! -f "$TMP/par.$i.done" ] && kill -0 "$PAR_SCHED" 2>/dev/null; do sleep 0.3; done
		cat "$TMP/par.$i.out" 2>/dev/null
		if [ -f "$TMP/par.$i.done" ]; then
			while IFS=$'\037' read -r -d $'\036' c r n; do
				CHECKS+=("$c"); RESULTS+=("$r"); NOTES+=("$n")
			done < "$TMP/par.$i.rec"
		else
			CUR="${PAR_NAMES[$i]}"; record FAIL "the check stopped before it finished"
		fi
	done
	wait "$PAR_SCHED" 2>/dev/null
	PAR_SCHED=""
}

# Every shipped macro, one path per line, in a stable order.
find "${SHIPPED[@]}" -name '*.ijm' | LC_ALL=C sort > "$TMP/ijm.list"
grep "^$SEG/"  "$TMP/ijm.list" > "$TMP/seg.list"
grep "^$MEAS/" "$TMP/ijm.list" > "$TMP/meas.list"

# The function index: one row per function per shipped macro,
#   path <TAB> name <TAB> body md5 <TAB> body file <TAB> comment head + body md5
# A body runs from its "function Name(" line to the first line starting "}",
# the same extraction for every check here. The comment head
# is the run of comment lines directly above the function line. One awk per
# macro and one md5sum for everything, so the hash checks below cost nothing
# more.
build_index() {
	local i=0 f
	mkdir -p "$TMP/fn"; : > "$TMP/index.files"
	while IFS= read -r f; do
		i=$((i + 1)); mkdir -p "$TMP/fn/$i"
		printf '%s\t%s\n' "$i" "$f" >> "$TMP/index.files"
		awk -v dir="$TMP/fn/$i" -v id="$i" '
			BEGIN { s = 1 }
			/^function [A-Za-z_][A-Za-z0-9_]*\(/ {
				n = $0; sub(/^function /, "", n); sub(/\(.*/, "", n)
				if (!(n in seen)) {
					seen[n] = ++c; open[n] = c; print id "\t" c "\t" n > (dir "/names")
					for (j = s; j < NR; j++) print hb[j] > (dir "/" c "h")
				}
			}
			{ for (k in open) { print > (dir "/" open[k]); print > (dir "/" open[k] "h") } }
			/^}/ { for (k in open) { close(dir "/" open[k]); close(dir "/" open[k] "h"); delete open[k] } }
			/^[ \t]*(\/\/|\/\*|\*)/ { if (!run) { s = NR; run = 1 } hb[NR] = $0; next }
			{ run = 0; s = NR + 1 }
		' "$f"
	done < "$TMP/ijm.list"
	( cd "$TMP/fn" && find . -type f ! -name names -print0 | xargs -0 md5sum ) > "$TMP/fn.md5"
	awk -F'\t' -v root="$TMP/fn" '
		FILENAME == ARGV[1] { path[$1] = $2; next }
		FILENAME == ARGV[2] { split($0, a, " "); k = a[2]; sub(/^\*?\.\//, "", k); h[k] = a[1]; next }
		{ k = $1 "/" $2; print path[$1] "\t" $3 "\t" h[k] "\t" root "/" k "\t" h[k "h"] }
	' "$TMP/index.files" "$TMP/fn.md5" "$TMP"/fn/*/names > "$TMP/index"
}

# Function names a macro defines (from the index), and those in its //==== block.
defined_in() { awk -F'\t' -v p="$1" '$1 == p { print $2 }' "$TMP/index" | LC_ALL=C sort -u; }
block_names() {
	awk '/^\/\/=+$/ { p = 1 } p && /^function [A-Za-z_][A-Za-z0-9_]*\(/ { n = $0; sub(/^function /, "", n); sub(/\(.*/, "", n); print n }' "$1" | LC_ALL=C sort -u
}
body_of() { awk -F'\t' -v p="$1" -v n="$2" '$1 == p && $2 == n { print $4; exit }' "$TMP/index"; }

# compare_functions MODE FILELIST NAME...
#   MODE all : every macro in FILELIST must define each NAME, all copies one hash
#   MODE any : every copy in FILELIST (empty: every shipped macro), at least two
#   MODE all+heads, any+heads : the same, hashing each copy with its comment head
# Prints one line per problem and a last line "#summary <names> <copies>".
# Returns 1 on any problem.
compare_functions() {
	local mode="$1" list="$2" col=3; shift 2
	case "$mode" in *+heads) mode="${mode%+heads}"; col=5 ;; esac
	printf '%s\n' "$@" > "$TMP/cmp.names"
	[ -n "$list" ] || list="$TMP/ijm.list"
	awk -F'\t' -v mode="$mode" -v col="$col" '
		FILENAME == ARGV[1] { if ($0 != "") { want[$0] = 1; order[++nw] = $0 }; next }
		FILENAME == ARGV[2] { scope[$0] = 1; ns++; next }
		($2 in want) && ($1 in scope) {
			n[$2]++; h = substr($col, 1, 10)
			if (!(($2 SUBSEP h) in cnt)) { nh[$2]++; hs[$2, nh[$2]] = h }
			cnt[$2, h]++; at[$2, h] = at[$2, h] "\n    " h "  " $1
			where[$2] = where[$2] "\n    " $1
		}
		END {
			bad = 0; copies = 0
			for (i = 1; i <= nw; i++) {
				f = order[i]; copies += n[f]
				if (mode == "all" && n[f] != ns) { print "MISSING " f ": defined in " n[f] + 0 " of " ns " files" where[f]; bad++ }
				else if (mode == "any" && n[f] < 2) { print "MISSING " f ": " n[f] + 0 " cop" (n[f] == 1 ? "y" : "ies") ", needs two or more" where[f]; bad++ }
				else if (nh[f] > 1) {
					# Name the copies outside the most common hash; count the rest.
					top = hs[f, 1]; for (j = 2; j <= nh[f]; j++) if (cnt[f, hs[f, j]] > cnt[f, top]) top = hs[f, j]
					if (n[f] <= 3) { s = "DIFFERS " f ":"; top = "" }
					else s = "DIFFERS " f ": " cnt[f, top] " of " n[f] " copies hash " top "; the others:"
					for (j = 1; j <= nh[f]; j++) if (hs[f, j] != top) s = s at[f, hs[f, j]]
					print s; bad++
				}
			}
			print "#summary " nw " " copies
			exit (bad > 0)
		}
	' "$TMP/cmp.names" "$list" "$TMP/index"
}

# Runs compare_functions, prints its problems, adds its counts to CMP_N
# (functions) and CMP_C (copies), and returns its status.
CMP_N=0; CMP_C=0
cmp_run() {
	local out rc summary
	out="$(compare_functions "$@")"; rc=$?
	printf '%s\n' "$out" | grep -v '^#summary' | grep . | indent
	summary="$(printf '%s\n' "$out" | sed -n 's/^#summary //p')"
	set -- $summary
	CMP_N=$((CMP_N + ${1:-0})); CMP_C=$((CMP_C + ${2:-0}))
	return $rc
}

# One PASS or FAIL for a single compare_functions call.
hash_check() {
	local label="$1"; shift
	CMP_N=0; CMP_C=0
	if cmp_run "$@"; then pass "$label: $CMP_N functions, $CMP_C copies, each one hash"
	else fail "$label: a copy differs or is missing (above)"; fi
}

# String-aware comment stripper: drops // and /* */ comments outside string
# literals and blank lines. Used where copies may differ in comment wording only.
cat > "$TMP/strip.awk" <<'EOF'
FNR == 1 { inblock = 0 }
{ line = $0; n = length(line); i = 1; out = ""
  while (i <= n) { c = substr(line, i, 1); d = substr(line, i, 2)
    if (inblock) { if (d == "*/") { inblock = 0; i += 2; continue } i++; continue }
    if (instr) { out = out c; if (c == "\\") { out = out substr(line, i + 1, 1); i += 2; continue } if (c == q) instr = 0; i++; continue }
    if (d == "/*") { inblock = 1; i += 2; continue }
    if (d == "//") break
    if (c == "\"" || c == "'") { instr = 1; q = c }
    out = out c; i++ }
  instr = 0; sub(/[ \t]+$/, "", out); if (out != "") print out }
EOF

#----------------------------------------------------------------------------
# Text checks - fast, no Java
#----------------------------------------------------------------------------

# Guards the two shared blocks: within each family every macro's //==== block
# (from the first banner line to the end of the file) hashes the same. The
# families differ from each other by design, so they are hashed separately.
check_block_identity() {
	local fam name bad=0 note="" f h n nh
	for fam in seg meas; do
		[ $fam = seg ] && name="$SEG" || name="$MEAS"
		: > "$TMP/blk.$fam"
		while IFS= read -r f; do
			if ! grep -qE '^//=+$' "$f"; then echo "NO BLOCK  $f" | indent; bad=1; continue; fi
			h=$(awk '/^\/\/=+$/ { p = 1 } p' "$f" | md5sum | cut -c1-10)
			printf '%s  %s\n' "$h" "$f" >> "$TMP/blk.$fam"
		done < "$TMP/$fam.list"
		n=$(grep -c . "$TMP/blk.$fam"); nh=$(cut -d' ' -f1 "$TMP/blk.$fam" | sort -u | grep -c .)
		if [ "$nh" -ne 1 ]; then
			bad=1; echo "$name: $nh different blocks" | indent
			sort "$TMP/blk.$fam" | indent
		fi
		note="$note${note:+; }$name $n files, $nh hash$([ "$nh" -eq 1 ] || echo es)"
	done
	[ $bad -eq 0 ] && pass "$note" || fail "$note (a copy differs: paste the whole block over it)"
}

# Guards against an unbalanced edit: in every shipped macro the counts of { and }
# match, and of ( and ). The counts include comments and strings, so a lone
# bracket in a comment reads as BAD: reword the comment, do not ignore the check.
check_brackets_balance() {
	local out
	out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 awk '
		FNR == 1 { if (prev != "") report(); prev = FILENAME; ob = cb = op = cp = 0 }
		{ ob += gsub(/\{/, "{"); cb += gsub(/\}/, "}"); op += gsub(/\(/, "("); cp += gsub(/\)/, ")") }
		function report() { if (ob != cb) print "braces " ob " open / " cb " close  " prev; if (op != cp) print "parens " op " open / " cp " close  " prev }
		END { if (prev != "") report() }')
	local n; n=$(grep -c . "$TMP/ijm.list")
	if [ -z "$out" ]; then pass "$n macros, braces and parens balanced"
	else printf '%s\n' "$out" | indent; fail "unbalanced (above); a bracket inside a comment counts too"; fi
}

# Guards against a function defined twice in one macro: the macro language keeps
# one silently, so a pasted block over a macro that also carried a copy runs
# whichever it keeps.
check_duplicate_functions() {
	local out
	out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 awk '
		/^function [A-Za-z_][A-Za-z0-9_]*\(/ { n = $0; sub(/^function /, "", n); sub(/\(.*/, "", n); c[FILENAME "\t" n]++ }
		END { for (k in c) if (c[k] > 1) print c[k] "x  " k }')
	if [ -z "$out" ]; then pass "no macro defines a function twice"
	else printf '%s\n' "$out" | indent; fail "duplicate definitions (above)"; fi
}

# Guards line endings in shipped code: no CR byte in any .ijm, .js or .groovy
# under the shipped roots. A CR is invisible until a diff, and an editor that
# writes CRLF rewrites every line of a block copy at once. READMEs are outside
# this check.
check_cr_bytes() {
	# $'\r' written inside $( ) reaches grep as an empty pattern under Git Bash,
	# which matches every file; set it outside first.
	local out cr=$'\r'
	out=$(find "${SHIPPED[@]}" -type f \( -name '*.ijm' -o -name '*.js' -o -name '*.groovy' \) -print0 | xargs -0 grep -lU "$cr")
	if [ -z "$out" ]; then pass "no CR bytes in shipped macros and scripts"
	else printf '%s\n' "$out" | indent; fail "CR bytes in the files above"; fi
}

# Guards the shipped scripts' encoding: every .js under the shipped roots is
# pure ASCII (the scripts are written to the Rhino/Nashorn intersection, pure
# ASCII); a pasted typographic dash is the usual offender. A character outside
# ASCII is built at run time, e.g. String.fromCharCode(181) for the micro sign.
check_script_ascii() {
	local f c bad=0 n=0
	while IFS= read -r -d '' f; do
		n=$((n + 1))
		c=$(LC_ALL=C tr -d '\000-\177' < "$f" | wc -c)
		[ "$c" -eq 0 ] || { echo "$c non-ASCII bytes  $f" | indent; bad=1; }
	done < <(find "${SHIPPED[@]}" -type f -name '*.js' -print0)
	[ $bad -eq 0 ] && pass "$n scripts, all ASCII" || fail "non-ASCII bytes (above)"
}

# Guards against a raw line break inside a string literal, which loads without
# complaint and fails only when the statement runs (rulebook, *The parser*). Walks
# each line character by character, skipping comments and escapes, and reports
# a line that ends inside an open string.
check_unclosed_strings() {
	local prog out
	prog="$(mktemp "$TMP/scan.XXXXXX")"
	cat > "$prog" <<'EOF'
FNR == 1 { inblock = 0 }
{ line = $0; n = length(line); i = 1
  while (i <= n) { c = substr(line, i, 1); d = substr(line, i, 2)
    if (inblock) { if (d == "*/") { inblock = 0; i += 2; continue } i++; continue }
    if (instr) { if (c == "\\") { i += 2; continue } if (c == q) { instr = 0 } i++; continue }
    if (d == "/*") { inblock = 1; i += 2; continue }
    if (d == "//") break
    if (c == "\"" || c == "'") { instr = 1; q = c }
    i++ }
  if (instr) { print FILENAME ":" FNR ": " substr(line, 1, 120); instr = 0 } }
EOF
	out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 awk -f "$prog")
	if [ -z "$out" ]; then pass "no line ends inside a string literal"
	else printf '%s\n' "$out" | indent; fail "a string literal runs off the end of its line (above)"; fi
}

# Guards against the macro-language mistakes the IJM Book of Laws documents, which
# mostly fail only when their line runs or give a wrong value silently: the
# rulebook's lint (IJM lint.awk) over every shipped macro. Its ERRORs fail here;
# its WARNs are shapes to read, printed by the review sweep below. An archive of
# the code leaves the documents out, the lint among them: skipped there, never
# passed, since gawk without its program finds nothing.
check_ijm_lint() {
	local out
	if [ ! -f "Documentation/IJM lint.awk" ]; then skip "the IJM Book of Laws and its lint are not in this copy of the code"; return; fi
	out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 gawk -v warn=0 -f "Documentation/IJM lint.awk")
	if [ -z "$out" ]; then pass "$(grep -c . "$TMP/ijm.list") macros, no lint ERROR"
	else printf '%s\n' "$out" | cut -c1-220 | indent; fail "$(printf '%s\n' "$out" | grep -c .) lint ERRORs (above; each names its rulebook entry)"; fi
}

# Guards the rulebook's own navigation: every entry its "Most common mistakes"
# list points to is a heading, and its "Index by built-in" is current.
check_rulebook_index() {
	local out
	if [ ! -f "Documentation/IJM Book of Laws.md" ]; then skip "the IJM Book of Laws is not in this copy of the code"; return; fi
	out=$(gawk -v mode=rulebook -f "Documentation/IJM lint.awk" "Documentation/IJM Book of Laws.md" 2>/dev/null)
	if [ -z "$out" ]; then pass "every top-list pointer is a heading; the index is current"
	else printf '%s\n' "$out" | indent; fail "the rulebook's top list or index (above); gawk -v mode=rulebook -f \"Documentation/IJM lint.awk\" \"Documentation/IJM Book of Laws.md\" prints the index as it should read"; fi
}

# Guards the Smart settings block: every shipped macro that carries it (between
# "//~~~~ Smart settings block" and "//~~~~ end of the Smart settings block"),
# a measurement routine or a segmentation stage, carries it byte for byte. It
# sits above the measurement block, so the block identity check does not see it.
check_smart_settings_block() {
	local f h n=0 bad=0
	: > "$TMP/ss"
	while IFS= read -r f; do
		grep -q '^//~~~~ Smart settings block' "$f" || continue
		n=$((n + 1))
		grep -q '^//~~~~ end of the Smart settings block' "$f" || { echo "no end marker  $f" | indent; bad=1; }
		h=$(awk '/^\/\/~+ Smart settings block/ { p = 1 } p { print } /^\/\/~+ end of the Smart settings block/ { exit }' "$f" | md5sum | cut -c1-10)
		printf '%s  %s\n' "$h" "$f" >> "$TMP/ss"
	done < "$TMP/ijm.list"
	local nh; nh=$(cut -d' ' -f1 "$TMP/ss" | sort -u | grep -c .)
	if [ $n -lt 2 ]; then indent < "$TMP/ss"; fail "$n macros carry the block; expected two or more"
	elif [ "$nh" -ne 1 ] || [ $bad -ne 0 ]; then indent < "$TMP/ss"; fail "$n macros, $nh different blocks"
	else pass "$n macros, one hash"; fi
}

# Guards the two apps' SHARED HELPER BLOCK: Measurement processing and
# Multi-replicate analysis each carry it, from "# BEGIN SHARED HELPER BLOCK" to
# "# END SHARED HELPER BLOCK", byte for byte. A shinylive bundle cannot share a
# source file between apps, so the copy is the only way, and a drifted copy
# changes published statistics without an error.
check_app_shared_block() {
	local apps="3 Shiny apps/Shiny app code" f h n=0 bad=0
	: > "$TMP/appblk"
	for f in "$apps/Measurement processing/FluoroMAP Measurement processing.R" \
	         "$apps/Multi-replicate analysis/FluoroMAP Multi-replicate analysis.R"; do
		[ -f "$f" ] || { echo "missing  $f" | indent; bad=1; continue; }
		grep -q '^# BEGIN SHARED HELPER BLOCK' "$f" && grep -q '^# END SHARED HELPER BLOCK' "$f" \
			|| { echo "no block markers  $f" | indent; bad=1; continue; }
		n=$((n + 1))
		h=$(awk '/^# BEGIN SHARED HELPER BLOCK/ { p = 1 } p { print } /^# END SHARED HELPER BLOCK/ { exit }' "$f" | md5sum | cut -c1-10)
		printf '%s  %s\n' "$h" "$f" >> "$TMP/appblk"
	done
	local nh; nh=$(cut -d' ' -f1 "$TMP/appblk" | sort -u | grep -c .)
	if [ $bad -ne 0 ] || [ $n -ne 2 ]; then indent < "$TMP/appblk"; fail "the shared helper block is missing from an app (above)"
	elif [ "$nh" -ne 1 ]; then indent < "$TMP/appblk"; fail "the two apps' shared helper blocks differ"
	else pass "both apps, one hash"; fi
}

# Guards every hand copy at once, named or not: every function name defined in
# more than one shipped macro has one body everywhere, except the names in
# ALLOW_DIFFERENT, whose copies differ on purpose (or are compared another way,
# as noted). A name added to two macros is checked from its first edit. The
# named-group checks below add what this cannot see: a copy that is missing
# from a file it must be in, comment heads, and the cell chain's substitution.
# An allow-listed name whose copies have become identical is reported, so the
# list can shrink.
check_shared_names() {
	local ALLOW_DIFFERENT=(
		# Per stage or per branch by design: each names its own folders, columns,
		# records, buttons or branch (*Shared code*; *A manifest is believed only
		# as far as the disk agrees*)
		BuildManifest PrepareRun ReadManifest ReadProgress ConsolidateManifest StartNewRun
		ClearPriorOutputs FileOpener ReadSettingsFile Save FileCleanup
		FinishInterruptedRun RecordHeader SaveDrawnImages SaveDrawnImage
		ResolveManifestEntry ProcessedOutputOnDisk SavedBaseName SettleChannelColors
		ApplyChannelLuts WriteProcessingTrail TrailFromStart
		RecordSkip ReportCompletion CellPath PickRandomIndex
		# Per measurement routine by design: what each measures and asks
		MeasureOne SetupDialog MeasurementDialog BuildColumnKeys BuildRow FlushRows
		BuildPreview ShowChannelReference SkipCell StartTraceFile WriteTraceRows
		# Each Smart settings routine's hooks into the shared block
		GuidedApply GuidedBase GuidedDefine GuidedEdited GuidedImageKey GuidedJournalFile
		GuidedJournalIn GuidedJournalOut GuidedPrint GuidedRelease
		GuidedRender GuidedRoundOne GuidedStepLabel GuidedStepList
		# The bench's, one set in each measurement that has one
		GuidedOtherRender GuidedOtherBase GuidedRowLabel GuidedNewCell GuidedManyRender
		GuidedFitRound
		# Many nuclei 3D's Smart settings opens a selection, Many nuclei 3D T's a
		# frame of a series
		Nuc3SmartImage
		# The nuclei's search. Nuclei renders its one nucleus, Many nuclei every
		# one, each at its own two settings
		NmRenderToGd
		# Nuclei T opens a frame cut from a series, Nuclei and Many nuclei a
		# selection: the frame is drawn with it, a merged series is never judged,
		# and what is kept of a nucleus is kept by frame
		NmOpen NmCanJudge NmPickOther NsSizeFor
		NsSearchOptions
		# The preview window's call goes through the Smart settings block where a
		# program carries it, and reads the window scripts itself where it does not
		NvCall
		# Puncta count 3D's windows show a selection, Puncta count 3D T's a series'
		# middle frame, or its mean over time, with a slider to its other frames
		P3TuneImage P3FrameSpec P3FrameTaken P3FrameHome P3FrameNote
	)
	printf '%s\n' "${ALLOW_DIFFERENT[@]}" | LC_ALL=C sort -u > "$TMP/allow"
	local out
	out=$(awk -F'\t' '
		FILENAME == ARGV[1] { allow[$0] = 1; next }
		{ n[$2]++; h = substr($3, 1, 10); if (!(($2 SUBSEP h) in c)) { nh[$2]++; hs[$2, nh[$2]] = h } c[$2, h]++; at[$2, h] = at[$2, h] "\n    " h "  " $1 }
		END {
			for (f in n) {
				if (n[f] < 2) continue
				multi++
				if (f in allow) { if (nh[f] == 1) print "NOTE " f ": allow-listed but its " n[f] " copies are identical; it can leave ALLOW_DIFFERENT"; continue }
				same++
				if (nh[f] > 1) {
					# Name the copies outside the most common hash; count the rest.
					top = hs[f, 1]; for (j = 2; j <= nh[f]; j++) if (c[f, hs[f, j]] > c[f, top]) top = hs[f, j]
					if (n[f] <= 3) { s = "DIFFERS " f ":"; top = "" }
					else s = "DIFFERS " f ": " c[f, top] " of " n[f] " copies hash " top "; the others:"
					for (j = 1; j <= nh[f]; j++) if (hs[f, j] != top) s = s at[f, hs[f, j]]
					print s
				}
			}
			for (f in allow) if (n[f] < 2) print "NOTE " f ": allow-listed but defined in fewer than two macros; it can leave ALLOW_DIFFERENT"
			print "#summary " multi + 0 " " same + 0
		}' "$TMP/allow" "$TMP/index")
	printf '%s\n' "$out" | grep -v '^#summary' | grep . | indent
	set -- $(printf '%s\n' "$out" | sed -n 's/^#summary //p')
	if printf '%s\n' "$out" | grep -q '^DIFFERS'; then
		fail "a function name defined in several macros has different bodies (above): re-sync the copies, or allow-list a deliberate difference"
	else
		pass "$1 names defined in two or more macros; $2 identical everywhere, $(grep -c . "$TMP/allow") allow-listed"
	fi
}

# Guards the functions both blocks carry by name: byte-identical across the
# two families (ActualChannel, CsvSafe and the rest), so both halves of the
# pipeline read the same channel and write the same CSV escapes, comments
# included. COMMENT_ONLY would hold a name allowed to differ in comment wording
# only, compared with comments stripped; it is empty, and should stay so.
check_cross_family_functions() {
	local COMMENT_ONLY=()
	local seg_rep meas_rep shared exact=() name bad=0 notes=""
	seg_rep=$(head -1 "$TMP/seg.list"); meas_rep=$(head -1 "$TMP/meas.list")
	shared=$(LC_ALL=C comm -12 <(block_names "$seg_rep") <(block_names "$meas_rep"))
	for name in $shared; do
		[[ " ${COMMENT_ONLY[*]} " == *" $name "* ]] || exact+=("$name")
	done
	cat "$TMP/seg.list" "$TMP/meas.list" > "$TMP/families"
	cmp_run any "$TMP/families" "${exact[@]}" || bad=1
	for name in "${COMMENT_ONLY[@]}"; do
		if ! printf '%s\n' "$shared" | grep -qx "$name"; then notes="$notes; $name no longer in both blocks"; continue; fi
		local a b; a=$(body_of "$seg_rep" "$name"); b=$(body_of "$meas_rep" "$name")
		if cmp -s "$a" "$b"; then notes="$notes; $name is byte-identical, can leave COMMENT_ONLY"
		elif [ "$(awk -f "$TMP/strip.awk" "$a" | md5sum)" = "$(awk -f "$TMP/strip.awk" "$b" | md5sum)" ]; then notes="$notes; $name differs in comments only"
		else echo "CODE DIFFERS $name (comments stripped)" | indent; bad=1; fi
	done
	local count; count=$(printf '%s\n' "$shared" | grep -c .)
	[ $bad -eq 0 ] && pass "$count functions in both blocks, ${#exact[@]} byte-identical$notes" \
	               || fail "a function both blocks carry differs between them (above)"
}

# Guards the measurement-block functions the macro that runs the cell chain
# (the automated Image processing) carries by hand: the size gate and the
# seeded table. Derived as the measurement block's functions it defines outside
# the segmentation block; every copy in both families must be identical, with
# its comment head.
check_measurement_block_handcopies() {
	local meas_rep seg_rep names
	meas_rep=$(head -1 "$TMP/meas.list"); seg_rep=$(head -1 "$TMP/seg.list")
	names=$(LC_ALL=C comm -12 <(block_names "$meas_rep") \
		<(defined_in "$IP_A") \
		| LC_ALL=C comm -23 - <(block_names "$seg_rep"))
	if [ -z "$names" ]; then pass "no measurement-block function is hand-copied into a segmentation macro"; return; fi
	echo "$(echo $names)" | indent
	hash_check "with comment heads" any+heads "" $names
}

# Guards the cell mask chain's one copy (*The cell mask chain*): its four
# stages and every helper are defined in the automated Image processing and in
# no other shipped macro, and the pass's CellAreaProcessing renders through
# RenderCellMask, as the preview and Smart settings do.
check_cell_mask_chain() {
	local CHAIN=(RenderCellMask RenderDifference RenderThreshold RenderClosing RenderFinish
	             CellPreprocess CellSeedGate CellHazeGate CellGlobalCut
	             CellSubMax CellSizeGate CellSmooth FillHolesUpTo FillHoleRegions
	             FillRegionsUpTo FillOpenBackground FillHoleJudge
	             FillHoleCut)
	local fn where bad=0 cap
	for fn in "${CHAIN[@]}"; do
		where=$(awk -F'\t' -v n="$fn" '$2 == n { print $1 }' "$TMP/index" | LC_ALL=C sort -u)
		[ "$where" = "$IP_A" ] || { echo "$fn defined in: ${where:-no macro}" | indent; bad=1; }
	done
	cap=$(body_of "$IP_A" CellAreaProcessing)
	if [ -z "$cap" ] || ! grep -q 'RenderCellMask();' "$cap"; then
		echo "CellAreaProcessing does not render through RenderCellMask" | indent; bad=1
	fi
	[ $bad -eq 0 ] && pass "${#CHAIN[@]} functions, in Image processing alone; the pass renders through RenderCellMask" \
	               || fail "the cell mask chain is not one copy (above)"
}

# Guards the one Setup both segmentation groups run: both
# Setup entries in the manifest name it and no branch folder holds another. And
# the branch is the experiment's, never the config's: nothing writes
# or reads ROISelectionType in the config; each Image processing stamps its
# manifest with it (the Branch= field RecordedBranch and the menu read), and
# settles it after the gate on Setup's images and before its fresh-run test;
# each macro 3 refuses the other branch's experiment, and the quality check one no
# Image processing has run on.
check_one_setup() {
	local bad=0 files other rst f b ord pair
	files=$(grep 'file: ".*Setup[^"]*\.ijm"' "0 Main menu/FluoroMAP menu manifest.js" | sed 's/.*file: "\([^"]*\)".*/\1/' | sort | uniq -c)
	# One Setup for every segmentation group: Thresholded, Hand-drawn and Cellpose
	if [ "$(printf '%s\n' "$files" | grep -c .)" -ne 1 ] || ! printf '%s\n' "$files" | grep -qF " 3 $SETUP"; then
		echo "the manifest's Setup entries name:" | indent; printf '%s\n' "$files" | indent; bad=1
	fi
	[ -f "$SETUP" ] || { echo "$SETUP is missing" | indent; bad=1; }
	other=$(find "$AUTO" "$MAN" -name '*Setup*.ijm' 2>/dev/null)
	[ -z "$other" ] || { echo "a branch folder holds a Setup of its own:" | indent; printf '%s\n' "$other" | indent; bad=1; }
	rst=$(grep -rn --include='*.ijm' --include='*.js' -e '"ROISelectionType' -e 'config\.ROISelectionType' "${SHIPPED[@]}")
	[ -z "$rst" ] || { echo "the config's ROISelectionType is written or read:" | indent; printf '%s\n' "$rst" | indent; bad=1; }
	# The Thresholded and Cellpose branches share the automated Image processing,
	# each settled on a main-body line ending in its own SettleBranch call
	for pair in "$IP_A|Automated" "$IP_A|Cellpose" "$IP_M|Manual"; do
		f=${pair%|*}; b=${pair##*|}
		grep -qF '",Branch=" + ROISelectionType + ",Colors="' "$f" || { echo "$f: its manifest carries no Branch= stamp" | indent; bad=1; }
		ord=$(awk -v b="$b" '/^function /{exit} /^PreparedGate\(\);$/{print NR" gate"} { s = "SettleBranch(\"" b "\");"; if (length($0) >= length(s) && substr($0, length($0) - length(s) + 1) == s) print NR" settle" } /NothingProcessedYet\(\)/{print NR" fresh"} /^PrepareRun\(\);/{print NR" run"}' "$f" | sort -n | awk '{print $2}' | tr '\n' ' ')
		[ "$ord" = "gate settle fresh run " ] || { echo "$f: its main body runs '$ord', not the gate, SettleBranch(\"$b\"), the fresh-run test, PrepareRun" | indent; bad=1; }
	done
	# Cell separation serves the Thresholded and Cellpose branches alike, and
	# Quality check every branch: # between file and branches, since a branch list
	# holds |
	for pair in "$SEP_A#Automated|Cellpose" "$QC#Automated|Cellpose|Manual" "$SEP_M#Manual"; do
		f=${pair%#*}; b=${pair##*#}
		[ "$(grep -cF "RequireBranch(\"$b\");" "$f")" = "1" ] || { echo "$f: does not refuse the other branch's experiment once (RequireBranch(\"$b\"))" | indent; bad=1; }
		# RecordedBranch reads through DocFile: without the documentation paths it finds no branch
		grep -B1 -F "RequireBranch(\"$b\");" "$f" | head -1 | grep -qF 'EnsureDocFolder();' || { echo "$f: RequireBranch is not called straight after EnsureDocFolder" | indent; bad=1; }
	done
	[ $bad -eq 0 ] && pass "every Setup entry runs $SETUP; the branch is on Image processing's manifest alone, settled after the gate and refused downstream" \
	               || fail "the one Setup is not as the menu and the branches expect (above)"
}

# Guards the functions both Image processing macros share: the gate and the
# stamps on the images Setup prepared (every Prepared* function, derived), the
# manifest's staleness and the resume; and, with its comment head, the
# fresh-run test (NothingProcessedYet). A difference makes the two branches
# open, resume or order a run differently. Neither corrects, shifts or
# excludes an image: no FlatField* or alignment function is defined in either.
check_image_processing_pair() {
	local IP_PAIR=(ManifestSourcesStale PrepareRun SettleBranch)
	local WITH_HEADS=(NothingProcessedYet)
	local prep gone bad=0
	prep=$({ defined_in "$IP_A"; defined_in "$IP_M"; } | grep '^Prepared' | LC_ALL=C sort -u)
	[ -n "$prep" ] || { echo "no Prepared* function in either Image processing macro" | indent; bad=1; }
	gone=$({ defined_in "$IP_A"; defined_in "$IP_M"; } | grep -E '^(FlatField.*|Alignment(RowOf|Excluded|HasCondition|StaleWarning|StampOf|RecordLines|Gate)|ApplyAlignment|LoadAlignmentManifest|ResolveProcessingSource|ExclusionKey|LoadExclusionList|LoadSeriesSources|DropSeriesSources|SeriesSaturationExcluded)$' | LC_ALL=C sort -u)
	[ -z "$gone" ] || { echo "Setup prepares the images; Image processing defines:" $gone | indent; bad=1; }
	printf '%s\n' "$IP_A" "$IP_M" > "$TMP/pair"
	CMP_N=0; CMP_C=0
	cmp_run all "$TMP/pair" "${IP_PAIR[@]}" $prep || bad=1
	cmp_run all+heads "$TMP/pair" "${WITH_HEADS[@]}" || bad=1
	[ $bad -eq 0 ] && pass "$CMP_N functions identical in both ($(echo $prep | awk '{ print NF }') Prepared*; ${#WITH_HEADS[@]} with its comment head)" \
	               || fail "the two Image processing macros differ (above)"
}

# Guards the images Setup prepares: the stage chain the
# segmentation block clears (stgOrder in RecordStageCount) is the main menu's
# stageOrder, key for key; both Image processing macros call PreparedGate in
# their main body, before any function, so nothing is asked of a run Setup has
# not finished preparing; and Setup's PreparedOpen corrects the flat field
# before it shifts - the correction is in camera coordinates.
check_prepared_images() {
	local bad=0 blk men f gate fn0 body c a
	blk=$(grep -m1 'stgOrder = newArray(' "$SETUP" | sed 's/.*newArray(//; s/);.*//; s/[" ]//g')
	men=$(awk '/stageOrder: \[/ { on = 1; next } on && /\]/ { exit } on { gsub(/[" ,\t]/, ""); if ($0 != "") print }' "0 Main menu/FluoroMAP menu manifest.js" | paste -sd, -)
	[ -n "$blk" ] && [ "$blk" = "$men" ] || { echo "stgOrder [$blk] is not the menu's stageOrder [$men]" | indent; bad=1; }
	for f in "$IP_A" "$IP_M"; do
		gate=$(grep -n '^PreparedGate();$' "$f" | head -1 | cut -d: -f1)
		fn0=$(grep -n '^function ' "$f" | head -1 | cut -d: -f1)
		{ [ -n "$gate" ] && [ -n "$fn0" ] && [ "$gate" -lt "$fn0" ]; } || { echo "$f: PreparedGate is not called in the main body" | indent; bad=1; }
	done
	body=$(awk '/^function PreparedOpen\(/ { on = 1 } on { print } on && /^}/ { exit }' "$SETUP")
	c=$(printf '%s\n' "$body" | grep -n 'FlatFieldRun.correct' | head -1 | cut -d: -f1)
	a=$(printf '%s\n' "$body" | grep -n 'ApplyAlignment(' | head -1 | cut -d: -f1)
	{ [ -n "$c" ] && [ -n "$a" ] && [ "$c" -lt "$a" ]; } || { echo "PreparedOpen does not correct before it shifts (correct line ${c:-none}, shift line ${a:-none})" | indent; bad=1; }
	# The drift shift and its crop after the channels are aligned: the drift is
	# measured on the alignment's reference, which the alignment never moves
	local d; d=$(printf '%s\n' "$body" | grep -n 'ApplyDrift(' | head -1 | cut -d: -f1)
	{ [ -n "$a" ] && [ -n "$d" ] && [ "$a" -lt "$d" ]; } || { echo "PreparedOpen does not shift the drift after the channels (align line ${a:-none}, drift line ${d:-none})" | indent; bad=1; }
	[ $bad -eq 0 ] && pass "stgOrder is the menu's stageOrder ($(printf '%s' "$blk" | tr ',' '\n' | grep -c .) keys); PreparedGate first in both Image processing macros; corrected, then aligned, then drift corrected" \
	               || fail "the prepared images are not guarded as they should be (above)"
}

# Guards the functions both macro 3s share: the stale-run test and the fresh-run
# question, byte-identical with their header comment, the interrupted-finish
# test with its comment (*A manifest is believed only as far as the disk
# agrees*), and the one selection set both branches save into - its count, its
# clearing and the stamp every selection carries. FinishInterruptedRun is
# per-branch on purpose and is not compared.
check_macro3_pair() {
	local M3_PAIR=(KeepZFromLedger SaveZAnswerToSettings ReadKeptStacks CopyKeptDisplay OpenKeptStack OpenKeptSeries SaveKeptColumn SaveKeptSeries RecordStackBackground PooledBackgroundMode ImagesNewerThanManifest ManifestCreatedN StaleSeparationNote PriorOutputsAsk
	               InterruptedFinishPending OnlyDigits CountTifsUnder PriorOutputsMaker
	               PriorOutputCount DiscardPriorOutputs ClearPriorOutputs ClearSelectionFiles
	               CountSelectionFiles CountSelectionsUnder NothingToCheck StampSelectionKind ObjectLabel SelectionNoun
	               StampSelectionSet ImagesPreparedStamp ImageExcludedNow ImageHasSelections
	               ImagesNotListed ImageListNote ImageListApply ImageSelectionsIn
	               SegmentationNeedBytes SegmentationDiskCheck
	               DrawnAnswerPath ClearDrawnAnswers DrawnKeptCount ImagesLeftToDraw SavedDrawnLine KeptAnswerReads)
	local bad=0 a b
	printf '%s\n' "$SEP_A" "$SEP_M" > "$TMP/pair"
	cmp_run all "$TMP/pair" "${M3_PAIR[@]}" || bad=1
	# The header comment above the fresh-run functions
	hdr() { awk '/^\/\* True when Image processing built/ { p = 1 } p { print } p && /^function ImagesNewerThanManifest/ { exit }' "$1"; }
	a=$(hdr "$SEP_A" | md5sum); b=$(hdr "$SEP_M" | md5sum)
	if [ -z "$(hdr "$SEP_A")" ]; then echo "fresh-run header comment not found" | indent; bad=1
	elif [ "$a" != "$b" ]; then echo "fresh-run header comment differs" | indent; bad=1; fi
	# InterruptedFinishPending with its comment
	ifp() { awk '/^\/\* True when a finished manifest.s run never reached its end/ { p = 1 } p { print } p && /^}/ { exit }' "$1"; }
	a=$(ifp "$SEP_A" | md5sum); b=$(ifp "$SEP_M" | md5sum)
	if [ -z "$(ifp "$SEP_A")" ]; then echo "InterruptedFinishPending comment not found" | indent; bad=1
	elif [ "$a" != "$b" ]; then echo "InterruptedFinishPending with its comment differs" | indent; bad=1; fi
	[ $bad -eq 0 ] && pass "${#M3_PAIR[@]} functions, the fresh-run header and the interrupted-finish comment identical" \
	               || fail "the two macro 3s differ (above)"
}

# Guards the exclusion list across Setup (its flat-field and prepared images
# steps leave out what it excluded) and both macro 3s (which leave out a cell
# source excluded since Image processing ran): the key and the list are
# byte-identical in all three, the joined-series test in both macro 3s, every
# IsExcluded call passes the built key, and the boundary record's header
# literal is written and read in exactly the files that define WritePass,
# LoadBoundaryManifest, LoadSeriesSources or LoadJoinedSeries (FRAP) - once in
# each.
check_exclusion() {
	local EXCLUSION=(ExclusionKey LoadExclusionList)
	local SERIES=(LoadSeriesSources DropSeriesSources SeriesSaturationExcluded)
	local HEADER='Condition,Series,SourceFile,StartFrame,EndFrame,Frames,SortKey,GapToPrevious'
	local bad=0 calls want have
	printf '%s\n' "$SEP_A" "$SEP_M" "$SETUP" > "$TMP/four"
	cmp_run all "$TMP/four" "${EXCLUSION[@]}" || bad=1
	printf '%s\n' "$SEP_A" "$SEP_M" > "$TMP/three"
	cmp_run all "$TMP/three" "${SERIES[@]}" || bad=1
	calls=$(tr '\n' '\0' < "$TMP/seg.list" | xargs -0 grep -n 'IsExcluded(' | grep -v 'function IsExcluded(' \
		| grep -v 'IsExcluded(exKey)' | grep -v 'IsExcluded(sseKey)')
	[ -z "$calls" ] || { echo "IsExcluded called without the built key:" | indent; printf '%s\n' "$calls" | indent; bad=1; }
	want=$(awk -F'\t' '$2 == "WritePass" || $2 == "LoadBoundaryManifest" || $2 == "LoadSeriesSources" || $2 == "LoadJoinedSeries" { print $1 }' "$TMP/index" | LC_ALL=C sort -u)
	have=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -cF "$HEADER" | grep -v ':0$' | LC_ALL=C sort)
	if [ "$(printf '%s\n' "$have" | sed 's/:[0-9]*$//')" != "$want" ] \
		|| printf '%s\n' "$have" | grep -qv ':1$'; then
		echo "boundary header: expected once in each of" | indent; printf '%s\n' "$want" | indent
		echo "found:" | indent; printf '%s\n' "$have" | indent; bad=1
	fi
	[ $bad -eq 0 ] && pass "${#EXCLUSION[@]} functions in three macros, ${#SERIES[@]} in both macro 3s; calls keyed; header in $(printf '%s\n' "$want" | grep -c .) files" \
	               || fail "exclusion handling differs (above)"
}

# Guards FRAP detection: the detection check previews with the functions the
# batch applies, in the same macro (the Hand-drawn
# Image processing), so each is defined there once and nowhere else. Every
# FRAP_ constant has one value in every shipped macro that declares it (FRAP
# measurement reads the event factor too).
check_frap_detection() {
	local FRAP_FNS=(FrapThresholdList IsFrapThreshold FrapDetect FrapBuildUnexcitedMask FrapPreviewRegion FrapCheckLoop)
	local bad=0 out consts sa f where
	for f in "${FRAP_FNS[@]}"; do
		where=$(awk -F'\t' -v n="$f" '$2 == n { print $1 }' "$TMP/index")
		[ "$where" = "$IP_M" ] || { echo "$f is defined in: ${where:-nothing}" | indent; bad=1; }
	done
	consts=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -oE '^[[:space:]]*var FRAP_[A-Z0-9_]+ = [^;]*' \
		| sed 's/^\(.*\.ijm\):[[:space:]]*var /\1'"$TAB"'/; s/ = /'"$TAB"'/')
	out=$(printf '%s\n' "$consts" | awk -F'\t' '{ v[$2][$3] = 1 } END { for (c in v) { n = 0; s = ""; for (x in v[c]) { n++; s = s " " x }; if (n > 1) print c " has values" s } }')
	[ -z "$out" ] || { printf '%s\n' "$out" | indent; bad=1; }
	sa=$(printf '%s\n' "$consts" | awk -F'\t' -v f="$IP_M" '$1 == f { print $2 }' | sort)
	[ -n "$sa" ] || { echo "the Hand-drawn Image processing declares no FRAP_ constants" | indent; bad=1; }
	[ $bad -eq 0 ] && pass "${#FRAP_FNS[@]} functions in the Hand-drawn Image processing alone; $(printf '%s\n' "$sa" | grep -c .) FRAP_ constants, one value each" \
	               || fail "FRAP detection is not one copy, or a constant has two values (above)"
}

# Guards every other hand copy listed in the guidelines' *Hand-duplicated functions*:
# each named function is byte-identical in every shipped macro that carries it,
# wherever that is. Screens that must draw the same thing (the object colours'
# loader and the size disc, the brightness ladder, the quoted window
# specs), the measurement routines' calibration and window helpers, and the
# field-background recorders. WITH_HEADS are compared with their comment heads.
check_hand_copies() {
	local HAND_COPIES=(LabelColoursLoad DrawSizeDisc
	                   BrightPressStep BrightPressMost BrightPressDarker BrightPressBase
	                   BrightPressTop BrightPressRange BrightPressRead
	                   CellDisplayBase SetSlotRanges CompositeFactor
	                   CompositeRenderLoad CompositeRenderCall
	                   JsQuote JsStrings StepsOpen StepsPost StepsClose StepsRecordWrite
	                   StepsPostBefore SheetLoad SheetCall
	                   closeById ApplyCellCalibration ClearGlobalCalibration IsMicronUnit
	                   PlaceReferenceWindow WaitForCanvas BrushCall KeptScriptCall
	                   RecordFieldBackground OutsideSelection PlaneBackgroundMode
	                   CountFlaggedFields FirstObjectChannel ChannelIsLifetimeMap ObjectLabel CsJournalFile
	                   SecondsPerTimeUnit
	                   # Mitochondrial morphology's measuring code, which Mitochondrial
	                   # morphology (Nellie) measures Nellie's mask with, so every readout
	                   # of the two is defined alike and only the mask differs
	                   AddMitoMeasure BuildMitoMeasures MitoDropMaskParts MitoMeasureValues
	                   WriteRow MitoSaveMask MitoMaskLabels MitoPartStore MitoPartClear
	                   MitoRegionMeasure MitoRegionObjects MitoSkeletonRegions
	                   MitoObjectColumn MitoObjectIndexes MitoObjectHeader MitoWriteObjects
	                   MitoRepeatChannelWhy MitoPixelSize MitoPixelDialog LogLine
	                   FlushLogBuffer safeResult MitoEndCount MitoSkeletonTotals
	                   MitoShapeMeans MitoShapeMeansOf PlaceChannelReferenceWindow MitoRoomLeft MitoRoomSpec
	                   ApplyCalibration
	                   # Mitochondrial morphology 3D's, which Mitochondrial morphology 3D
	                   # (Nellie) measures Nellie's z-stack mask with
	                   Mt3ShowReference Mt3PlaceReference Mt3OutlineOn Mt3PercentileFloat
	                   Mt3StackPercentile Mt3MaskedPercentile Mt3Count255 Mt3NormFor
	                   Mt3BottomFor Mt3Measure Mt3DepthFor Mt3Skel Mt3CountValue Mt3Ends3D
	                   Mt3NoteVoxel Mt3SaveMask Mt3PartClear Mt3RegionsStart Mt3ZResample
	                   Mt3ZScale Mt3RegionsIso Mt3RegionsEnd Mt3RegionObjects
	                   Mt3ObjectColumn Mt3ObjectIndexes Mt3ObjectHeader Mt3WriteObjects
	                   Mt3BuildMeasures Mt3AddMeasure Mt3DropMaskParts Mt3TotalOnlyParts
	                   Mt3MeasureValues Mt3WriteRow Mt3FlushRows Mt3RepeatChannelWhy
	                   Mt3LogLine Mt3SkipCell Mt3FlushLog Mt3StackEnds Mt3NoteEdge
	                   Mt3SkelRescue Mt3NoteNoSkeleton Mt4NoteNoSkeleton
	                   # Each 3D picture's center lines, made as Mt3Measure makes its
	                   # skeleton, in Mitochondrial morphology 3D and 3D T
	                   Mt3TubeLines
	                   # The two Nellie routines' calls to Nellie.groovy
	                   NellieLoad NellieRoot NellieCallRaw NellieCall NellieWriteDiagnostics
	                   # Mitochondrial morphology T's frame bookkeeping and the 2D Nellie
	                   # routine's catalogue and install, which Mitochondrial morphology
	                   # T (Nellie) carries
	                   MitoTFrameFailed MitoTSkipWhy MitoTAddLabels MitoTKeep MitoTTraceAt
	                   MitoTTraceOf MitoTNumber MitoTPrime BuildNellieMeasures NelliePrepare
	                   # The cp_measure programs' sheet, columns, rows, record and repeat,
	                   # one text in all four (cp_measure, cp_measure 3D, cp_measure T,
	                   # cp_measure 3D T), with what a time series adds one text in the two
	                   # T programs, and each type's regions one text in its T program
	                   CpmSurvey CpmBuildReadouts CpmFamilyWhy CpmGreyRows CpmFamilyRows
	                   CpmSelectTicks CpmOffersObjects
	                   CpmAnyPart CpmSlotText CpmPixels CpmRegionHas CpmMeasureRegion
	                   CpmWriteRows CpmObjectHeader CpmWriteObjects CpmCloseMeasured
	                   CpmRecordDepthSkip CpmEndNotes CpmLoad CpmRoot CpmCallRaw CpmCall
	                   CpmPrepare CpmPlan CpmAt CpmName CpmSettings CpmReadsSetting
	                   CpmRepeatSettings CpmRepeatReadOutput CpmRepeatReadReadouts
	                   CpmRepeatApply CpmAppliedDefaults CpmRepeatRawChannels
	                   CpmRepeatReadChannels RecordMaskSkip CpmFeatureCount CpmFeatureText
	                   CpmTimePick CpmTimeSettle CpmTimeRepeatText
	                   CpmTimeRepeatApply CpmTimeApplied CpmTimeStart CpmTimeKeep CpmOverName
	                   CpmTimeStatus CpmTimeSettings CpmRegions2D CpmRegions3D CpmNoteVoxel)
	# The two 3D routines' shared opener, hot-pixel guard, ridges and labeller,
	# and the labeller's compiled helper's caller and loader
	local WITH_HEADS=(DarkMeanFor DarkSetNote ObjectStatsCall
	                  Build3DFileList Open3DImage Read3DBackground Repair3DHotPixels
	                  LabelRegions3D Objects3DCall Objects3DLoad RidgeZKeep RidgeXYKeep Save3DReview
	                  # The 3D morphometry's caller: Nuclei 3D and 3D T, Many nuclei 3D, Other structure 3D and 3D T
	                  Morphometry3DCall
	                  # The nucleus results file, one text in Many nuclei, Many nuclei 3D and Puncta count 3D
	                  NucleusFileName NucleusFileStart NucleusFileRow NucleusFileOlderNote NucleusFileEnd
	                  NucleusFileNote
	                  # The nuclei's mark, in the four Many nuclei programs, and the finder's call, in
	                  # them and the four Nuclei programs
	                  NucleusMarkNow NucFinder3DCall)
	local bad=0
	CMP_N=0; CMP_C=0
	cmp_run any "" "${HAND_COPIES[@]}" || bad=1
	cmp_run any+heads "" "${WITH_HEADS[@]}" || bad=1
	[ $bad -eq 0 ] && pass "$CMP_N functions, $CMP_C copies, each one hash (${#WITH_HEADS[@]} with comment heads)" \
	               || fail "a hand copy differs or is missing (above)"
}

# Guards the 4D reader (guidelines, *The 4D reader*, the build-out's F2): every
# Z-stacks + T-series program, any shipped measurement routine that defines
# Build4DFileList, carries every F2 function, each byte-identical with its
# comment head to every other carrier's, and states its own per-frame work
# (Frame4DCopies, Frame4DMasks), its masks a channel (Mask4DPerChannel),
# MEMORY_4D_SHARE and the heap's region (HeapRegion) above its block. With one
# carrier the check holds that one's set whole; a second carrier is then held
# to it copy for copy (hand_copies cannot: it needs two copies of a name).
check_four_d_reader() {
	local F2=(Build4DFileList Read4DHeaders Need4DBytes HeapRegionBytes HeapArrayBytes Memory4DFree Bytes4DText Memory4DText Big4DNote Series4DUsable FrameAs3D)
	local carriers f n bad=0
	carriers=$(awk -F'\t' '$2 == "Build4DFileList" { print $1 }' "$TMP/index" | LC_ALL=C sort -u)
	if [ -z "$carriers" ]; then fail "no measurement routine carries the 4D reader (Build4DFileList)"; return; fi
	printf '%s\n' "$carriers" > "$TMP/f2.list"
	n=$(grep -c . "$TMP/f2.list")
	CMP_N=0; CMP_C=0
	cmp_run all+heads "$TMP/f2.list" "${F2[@]}" || bad=1
	while IFS= read -r f; do
		for v in Frame4DCopies Frame4DMasks Mask4DPerChannel MEMORY_4D_SHARE HeapRegion; do
			awk -v v="$v" '/^\/\/=+$/ { exit } $0 ~ "^var " v " = " { hit = 1 } END { exit !hit }' "$f" \
				|| { echo "$f: no var $v above its block" | indent; bad=1; }
		done
	done < "$TMP/f2.list"
	[ $bad -eq 0 ] && pass "${#F2[@]} functions in $n Z-stacks + T-series program(s), each one hash with its comment head; each states its per-frame work" \
	               || fail "the 4D reader differs between its carriers, or a carrier lacks a function or its work (above)"
}

# Guards the three compiled helpers' long-path import prefix (guidelines,
# Cellpose segmentation): Cellpose.groovy's, Nellie.groovy's and
# CpMeasure.groovy's LONG_HOME line, their windows() and their LONG_IMPORTS
# block are one text, so a fix to one cannot miss the others. Each must carry
# all three.
check_long_imports() {
	local a="Shared scripts/Cellpose.groovy" b="Shared scripts/Nellie.groovy" c="Shared scripts/CpMeasure.groovy" ha hb hc na nb nc
	lp() { awk '/^\tstatic final int LONG_HOME = /; /^\tstatic boolean windows\(\) \{/,/^\t\}/; /^\tstatic final String LONG_IMPORTS = /,/^\047\047\047$/' "$1"; }
	na=$(lp "$a" | grep -c .); nb=$(lp "$b" | grep -c .); nc=$(lp "$c" | grep -c .)
	ha=$(lp "$a" | md5sum | cut -c1-10); hb=$(lp "$b" | md5sum | cut -c1-10); hc=$(lp "$c" | md5sum | cut -c1-10)
	if [ "$na" -lt 20 ] || [ "$nb" -lt 20 ] || [ "$nc" -lt 20 ]; then
		fail "a helper lacks LONG_HOME, windows() or LONG_IMPORTS: $na lines in Cellpose.groovy, $nb in Nellie.groovy, $nc in CpMeasure.groovy"
	elif [ "$ha" != "$hb" ] || [ "$ha" != "$hc" ]; then
		diff <(lp "$a") <(lp "$b") | indent
		diff <(lp "$a") <(lp "$c") | indent
		fail "the helpers' long-path import prefix differs (above): copy Cellpose.groovy's over the others"
	else
		pass "LONG_HOME, windows() and LONG_IMPORTS one text in the three helpers, $na lines, $ha"
	fi
}

# Guards the helpers the shipped programs load by name (guidelines, *Compiled
# helpers*): every CompiledLoad("<file>" and every quoted "Shared
# scripts/<name>" on a code line of a shipped macro or script names a file or
# folder in Shared scripts/. A program finds a missing one only when its line
# runs, and OpenZipPlain opens a ZIP with open() when the program's argument
# holds neither Build.txt nor Shared scripts/Zip open.groovy, so a repository
# missing the opener would go on quietly on the slower open(). Its test runs
# first: a planted macro whose two helpers are not there must give back both
# names, and its commented line and its name joined from a variable neither.
helper_scan() {
	gawk '
		/^[ \t]*(\/\/|\*|\/\*)/ { next }
		{
			s = $0
			while (match(s, /CompiledLoad\("[^"]+"/)) { print substr(s, RSTART + 14, RLENGTH - 15); s = substr(s, RSTART + RLENGTH) }
			s = $0
			while (match(s, /["\047]Shared scripts\/[^"\047+]+["\047]/)) { n = substr(s, RSTART + 16, RLENGTH - 17); sub(/\/$/, "", n); print n; s = substr(s, RSTART + RLENGTH) }
		}' "$@" | LC_ALL=C sort -u
}
helpers_missing() { local n; while IFS= read -r n; do [ -e "Shared scripts/$n" ] || printf '%s\n' "$n"; done; }
check_helper_files() {
	local plant="$TMP/helper plant.ijm" got names n missing files
	printf '%s\n' '	CompiledLoad("Planted one.groovy", "FluoroMapPlanted", "planted", "planted helper");' \
		'	hfPath = hfRoot + "Shared scripts/Planted two.js";' \
		'	// CompiledLoad("Planted in a comment.groovy", "X", "x", "x");' \
		'	hfOther = hfRoot + "Shared scripts/" + hfName;' > "$plant"
	got=$(helper_scan "$plant" | helpers_missing | tr '\n' '|')
	if [ "$got" != "Planted one.groovy|Planted two.js|" ]; then
		fail "the check's own test: the planted macro gave \"$got\", not its two helpers"
		return
	fi
	files=()
	while IFS= read -r -d '' n; do files+=("$n"); done < <(find "${SHIPPED[@]}" -type f \( -name '*.ijm' -o -name '*.js' -o -name '*.groovy' \) -print0)
	names=$(helper_scan "${files[@]}")
	n=$(printf '%s\n' "$names" | grep -c .)
	missing=$(printf '%s\n' "$names" | helpers_missing)
	if [ -z "$missing" ]; then pass "$n helpers the shipped programs load by name, each in Shared scripts/ (its test: two planted, both named)"
	else printf '%s\n' "$missing" | indent; fail "$(printf '%s\n' "$missing" | grep -c .) helper(s) a shipped program loads by name not in Shared scripts/ (above)"; fi
}

# Guards the copies a T routine renamed or allow-listed, which shared_names and
# hand_copies cannot hold: each must equal its 2D source but for the lines
# listed. MitoTPipeline is MitoPipeline but for its
# name and the one line that stacks the frame's labels where the 2D one saves a
# mask; Puncta T's BuildRow is Puncta count's, whole, since
# PunctaTKeep reads each frame's values by BuildRow's exact layout and BuildRow
# is allow-listed; Puncta T's, Mito T's and Puncta 3D T's SetupDialog are their
# sources' (Puncta count's, Mito morphology's, Puncta count 3D's) but
# for the two lines that give the setup window the Masks row and read its
# answer (awk -v reads a backslash as an escape, so the lines' \\n is doubled).
# A fix to the 2D function that misses its copy fails here.
near_fn() { awk -v n="$2" 'index($0, "function " n "(") == 1 { p = 1 } p { print } p && /^}/ { exit }' "$1"; }
check_near_copies() {
	local bad=0 n=0 a b
	local M2="$MEAS/Morphology/Mitochondrial morphology/MitoMorphology Measurement.ijm"
	local MT="$MEAS/Morphology/Mitochondrial morphology/MitoMorphology T Measurement.ijm"
	local P2="$MEAS/Puncta count/PunctaCount Measurement.ijm"
	local PT="$MEAS/Puncta count/PunctaCount T Measurement.ijm"
	# source file, source function, copy file, copy function, then the copy's lines
	# that differ and what the source has in their place, as exact whole lines
	near_one() {
		local sf="$1" sn="$2" cf="$3" cn="$4"; shift 4
		[ -f "$sf" ] && [ -f "$cf" ] || { echo "MISSING  $cf or $sf" | indent; return 1; }
		a=$(near_fn "$sf" "$sn"); b=$(near_fn "$cf" "$cn")
		[ -n "$a" ] && [ -n "$b" ] || { echo "MISSING  $sn in $sf or $cn in $cf" | indent; return 1; }
		while [ $# -ge 2 ]; do
			b=$(printf '%s\n' "$b" | awk -v from="$1" -v to="$2" '$0 == from { print to; next } { print }')
			shift 2
		done
		if [ "$a" != "$b" ]; then
			echo "DIFFERS  $cn ($cf) from $sn ($sf) beyond the lines listed:" | indent
			diff <(printf '%s\n' "$a") <(printf '%s\n' "$b") | head -12 | indent
			return 1
		fi
		n=$((n + 1))
	}
	if [ -f "$MT" ]; then
		near_one "$M2" MitoPipeline "$MT" MitoTPipeline \
			"function MitoTPipeline(doMeasure) {" "function MitoPipeline(doMeasure) {" \
			"        if (MitoMeasureIndex >= 0) MitoTAddLabels();" "        if (MitoMeasureIndex >= 0) MitoSaveMask();" || bad=1
		# The setup window with the Masks row: its spec and its answer read
		near_one "$M2" SetupDialog "$MT" SetupDialog \
			'        + MitoTMasksSpec + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0) + MitoRoomSpec("mito.setup", sdId)' '        + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0) + MitoRoomSpec("mito.setup", sdId)' \
			'    sdLines = split(sdOut, "\\n"); FixedMask = FixedMaskChoice(sdLines);' '    sdLines = split(sdOut, "\\n");' || bad=1
	fi
	if [ -f "$PT" ]; then
		near_one "$P2" BuildRow "$PT" BuildRow || bad=1
		near_one "$P2" SetupDialog "$PT" SetupDialog \
			'        + PunctaTMasksSpec + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' '        + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' \
			'    sdLines = split(sdOut, "\\n"); FixedMask = FixedMaskChoice(sdLines);' '    sdLines = split(sdOut, "\\n");' || bad=1
	fi
	# NellieTPipeline is NelliePipeline but for its name, the frame's plane of
	# Nellie's mask, its organelle count and its labels stacked
	local N2="$MEAS/Morphology/Mitochondrial morphology (Nellie)/NellieMorphology Measurement.ijm"
	local NT="$MEAS/Morphology/Mitochondrial morphology (Nellie)/NellieMorphology T Measurement.ijm"
	if [ -f "$NT" ]; then
		near_one "$N2" NelliePipeline "$NT" NellieTPipeline \
			"function NellieTPipeline() {" "function NelliePipeline() {" \
			"    NellieTFramePlane(npW, npH);" "    newImage(\"MitoMask\", \"8-bit black\", npW, npH, 1);" \
			"    npFound = NellieTFrameCount(npSlot);" "    npFound = NellieMeasureOne(idOrig, npSlot, idCell, idMask);" \
			"    if (MitoMeasureIndex >= 0) MitoTAddLabels();" "    if (MitoMeasureIndex >= 0) MitoSaveMask();" || bad=1
	fi
	# Intensity 3D T's I4Objects is Intensity 3D's I3Objects but for its name, the
	# frame's planes of the 4D labels in place of a label file, the frame and
	# its time after each row's Label, and its rows held until the last frame
	local I3="$MEAS/Intensity/Intensity 3D Measurement.ijm"
	local I4="$MEAS/Intensity/Intensity 3D T Measurement.ijm"
	if [ -f "$I4" ]; then
		near_one "$I3" I3Objects "$I4" I4Objects \
			"function I4Objects(ioVoxel, ioIndex) {" "function I3Objects(ioVoxel, ioIndex) {" \
			"	ioKind = I4FrameLabels(ioIndex);" "	ioKind = OpenSelectionLabels(MeasureMaskFrom, MeasureMask, ioIndex, \"I3LabelFile\");" \
			"		ioLine = ioSafe + \",\" + I4FrameText + \",\" + d2s(io, 0) + \",In mask\";" "		ioLine = ioSafe + \",\" + d2s(io, 0) + \",In mask\";" \
			"		I4HoldRow(ioLine);" "		ExtraFileRow(ObjectPath, ioLine);" \
			"		I4HeldRows++;" "		ObjectRows++;" || bad=1
		# Its Kinetics writes each trace's frames through Timecourse's
		# WriteTraceRows, whole: the name is allow-listed in shared_names, so
		# this holds the copy to Timecourse's line for line
		near_one "$MEAS/Timecourse/Timecourse Measurement.ijm" WriteTraceRows "$I4" WriteTraceRows || bad=1
	fi
	# Puncta count 3D T's P4Objects is Puncta count 3D's P3Objects but for its
	# name and the frame and its time after each row's Label
	local P3D="$MEAS/Puncta count 3D/PunctaCount3D Measurement.ijm"
	local P4D="$MEAS/Puncta count 3D/PunctaCount3D T Measurement.ijm"
	if [ -f "$P4D" ]; then
		near_one "$P3D" P3Objects "$P4D" P4Objects \
			"function P4Objects() {" "function P3Objects() {" \
			"		poLine = poSafe + \",\" + P4FrameText + \",\" + d2s(poNum, 0);" "		poLine = poSafe + \",\" + d2s(poNum, 0);" || bad=1
		# Its setup window with the Masks row: its spec and its answer read
		near_one "$P3D" SetupDialog "$P4D" SetupDialog \
			'		+ P4MasksSpec + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' '		+ ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' \
			'	sdLines = split(sdOut, "\\n"); FixedMask = FixedMaskChoice(sdLines);' '	sdLines = split(sdOut, "\\n");' || bad=1
	fi
	# Mito morphology 3D T's Mt4SetupDialog is Mito morphology 3D's
	# Mt3SetupDialog but for its name and the two lines that give the setup
	# window the Masks row and read its answer.
	# Nellie 3D T's Nellie4Mask is Nellie 3D's Nellie3Mask but for its name
	local M3D="$MEAS/Morphology/Mitochondrial morphology 3D/MitoMorphology3D Measurement.ijm"
	local M4D="$MEAS/Morphology/Mitochondrial morphology 3D/MitoMorphology3D T Measurement.ijm"
	if [ -f "$M4D" ]; then
		near_one "$M3D" Mt3SetupDialog "$M4D" Mt4SetupDialog \
			"function Mt4SetupDialog() {" "function Mt3SetupDialog() {" \
			'        + Mt4MasksSpec + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' '        + ", image: " + d2s(sdId, 0) + ", x: 0, y: " + d2s(sdY, 0)' \
			'    sdLines = split(sdOut, "\\n"); FixedMask = FixedMaskChoice(sdLines);' '    sdLines = split(sdOut, "\\n");' || bad=1
	fi
	local N3D="$MEAS/Morphology/Mitochondrial morphology 3D (Nellie)/NellieMorphology3D Measurement.ijm"
	local N4D="$MEAS/Morphology/Mitochondrial morphology 3D (Nellie)/NellieMorphology3D T Measurement.ijm"
	if [ -f "$N4D" ]; then
		near_one "$N3D" Nellie3Mask "$N4D" Nellie4Mask \
			"function Nellie4Mask() {" "function Nellie3Mask() {" || bad=1
	fi
	[ $bad -eq 0 ] && pass "$n near copies, each its 2D source but for the lines listed" \
	               || fail "a T routine's near copy has drifted from its 2D source (above): copy the 2D change into it"
}

# Guards the selection-only rule (guidelines, *Inside the outlines or the saved
# field background*): a measurement routine takes no reference level, noise
# width, statistic or object from outside the selection's outlines. Every Make
# Inverse in a measurement routine must clear what it selects, its next code
# line setting it to 0, so the outside is emptied, never read. The reads still
# being moved onto the saved field background are listed with what retires
# them: PunctaBackgroundOf, Puncta count's crop bar, which a selection cut
# before the width stamp still reaches, in Puncta count and Puncta count T alike; Read3DBackground, the 3D
# family's column background, which a 3D selection cut before Segmentation
# stamped its z stack's field background still reaches. A new read fails here, and so does a listed one that no longer
# reads, so the list is taken down as each lands.
check_outside_reads() {
	local PENDING="PunctaBackgroundOf Read3DBackground"
	local out bad=0 p
	out=$(tr '\n' '\0' < "$TMP/meas.list" | xargs -0 awk -v pend="$PENDING" '
		BEGIN { n = split(pend, P, " "); for (i = 1; i <= n; i++) ok[P[i]] = 1 }
		FNR == 1 { if (want) print "READS  " fn " (" at "): no line follows"; fn = "(top level)"; want = 0 }
		/^function [A-Za-z_][A-Za-z0-9_]*\(/ { fn = $0; sub(/^function /, "", fn); sub(/\(.*/, "", fn) }
		/^[ \t]*(\/\/|\/\*|\*)/ || /^[ \t]*$/ { next }
		want {
			want = 0
			if ($0 ~ /^[ \t]*if \(selectionType\(\) >= 0\) run\("Set\.\.\.", "value=0( stack)?"\);[ \t]*$/) clip++
			else if (fn in ok) read[fn]++
			else print "READS  " fn " (" at ") reads outside the outline: " $0
		}
		/Make Inverse/ { want = 1; at = FILENAME ":" FNR }
		/^}/ { fn = "(top level)" }
		END {
			if (want) print "READS  " fn " (" at "): no line follows"
			print "#clips " clip + 0
			for (i = 1; i <= n; i++) print "#pending " P[i] " " read[P[i]] + 0
		}')
	if printf '%s\n' "$out" | grep -q '^READS'; then
		printf '%s\n' "$out" | grep '^READS' | indent; bad=1
	fi
	for p in $PENDING; do
		if printf '%s\n' "$out" | grep -qx "#pending $p 0"; then
			echo "$p no longer reads outside the outline: take it off PENDING here and in the guidelines" | indent; bad=1
		fi
	done
	[ $bad -eq 0 ] && pass "$(printf '%s\n' "$out" | sed -n 's/^#clips //p') clears outside an outline; still to move onto the field background: $(printf '%s\n' "$out" | sed -n 's/^#pending \([^ ]*\) \([0-9]*\)$/\1 (\2 copies)/p' | paste -sd, - | sed 's/,/, /g')" \
	               || fail "a measurement routine reads outside its outlines, or the pending list is stale (above)"
}

# Guards the brightness presses: the hand-copied BrightPress constants are the
# Smart settings block's (GD_BRIGHTSTEP, GD_BRIGHTNARROW, and the cell search's
# CS_BRIGHTDARKER, read in the automated Image processing), so a press means
# the same in the saved images, Cell separation, Draw ROIs and every round.
check_bright_presses() {
	local want got bad=0
	for pair in "BrightPressStep:GD_BRIGHTSTEP" "BrightPressMost:GD_BRIGHTNARROW" "BrightPressDarker:CS_BRIGHTDARKER"; do
		local fn=${pair%%:*} var=${pair##*:}
		want=$(grep -m1 -oE "^var $var = [^;]*" "$IP_A" | sed 's/.* = //')
		got=$(awk -v f="function $fn() {" '$0 == f { getline; sub(/^[[:space:]]*return /, ""); sub(/;.*/, ""); print; exit }' "$IP_A")
		if [ -z "$want" ] || [ "$want" != "$got" ]; then echo "$fn returns '${got}', $var is '${want}'" | indent; bad=1; fi
	done
	[ $bad -eq 0 ] && pass "BrightPressStep, Most and Darker equal GD_BRIGHTSTEP, GD_BRIGHTNARROW and CS_BRIGHTDARKER" \
	               || fail "a brightness press constant differs from the Smart settings block's (above)"
}

# Guards the pixel-unit tests: a unit test that names "pixel" also names
# "pixels", per variable per file, since ImageJ reports either.
check_pixel_unit_tests() {
	local out
	out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -HoE '[A-Za-z]+ == "pixels?"' \
		| awk -F: '{ split($NF, a, " == "); k = $1 " : " a[1]; if (a[2] == "\"pixel\"") s[k]++; else p[k]++ }
		           END { for (k in s) if (s[k] != p[k]) print k; for (k in p) if (!(k in s)) print k }')
	if [ -z "$out" ]; then pass "every pixel test names both spellings"
	else printf '%s\n' "$out" | indent; fail "a variable tested against one spelling only (above)"; fi
}

# Guards the brush's wiring: the launcher runs every macro through one
# IJ.runMacroFile(path, ROOT) line, and Cell separation keeps no trace of the
# paintbrush-tool screen the brush replaced.
check_brush_wiring() {
	local n hits
	n=$(grep -c 'IJ.runMacroFile(path, ROOT)' "$LAUNCHER")
	hits=$(grep -nE 'Paintbrush Tool|brush=2|OutlineBefore' "$SEP_A")
	if [ "$n" -eq 1 ] && [ -z "$hits" ]; then pass "one launcher line; no paintbrush tool in Cell separation"
	else
		[ "$n" -eq 1 ] || echo "IJ.runMacroFile(path, ROOT) lines in the launcher: $n, expected 1" | indent
		printf '%s\n' "$hits" | grep . | indent; fail "brush wiring (above)"
	fi
}

# Guards Quality check's grid: the page is the script's window, so the macro
# neither tiles windows nor changes the operator's tool.
check_grid_wiring() {
	local hits; hits=$(grep -nE 'run\("Tile"\)|setTool\(' "$QC")
	if [ -z "$hits" ]; then pass "no Tile or setTool in Quality check"
	else printf '%s\n' "$hits" | indent; fail "Quality check tiles windows or sets a tool (above)"; fi
}

# Guards the documentation tree: every documentation file goes through DocFile,
# except the subfolder assignments in EnsureDocFolder (they end in /), the dark
# reference (Dark reference/: the flat-field script's images and record, which
# DocFile does not classify), and RetireRecords' renames of the superseded pair
# into the documentation folder. The current pair is at the top of _FluoroMAP
# Results, built on ResultsRoot(), never on DocPath. And DocFile(...) never
# leads a binary operator, which is a parse error at run time (rulebook).
check_doc_tree() {
	local a b
	a=$(tr '\n' '\0' < "$TMP/seg.list" | xargs -0 grep -n 'DocPath + "' | grep -v '/";$' \
		| grep -v 'DocPath + "Dark reference/' \
		| grep -v 'DocPath + "Segmentation record ' | grep -v 'DocPath + "Measurement record ')
	b=$(tr '\n' '\0' < "$TMP/seg.list" | xargs -0 grep -nE 'DocFile\([^)]*\) *(\+|==|!=)')
	if [ -z "$a$b" ]; then pass "every documentation path goes through DocFile; DocFile leads no operator"
	else printf '%s\n' "$a" "$b" | grep . | cut -c1-160 | indent; fail "a documentation path bypasses DocFile, or DocFile leads an operator (above)"; fi
}

# Guards the results folder (*The experiment folder*): everything FluoroMAP
# writes is in the experiment's results folder, _FluoroMAP Results -
# <experiment>, and each family names it in one place.
#   - its name is written only in ResultsFolderName (both blocks, the
#     launcher's twin): no "_FluoroMAP Results - " and
#     no "_FluoroMAP Results" as a whole literal outside it, and no "_FluoroMAP
#     Results/" outside comments, a folder no experiment has;
#   - no results folder, documentation folder, record or results CSV named
#     without its underscore outside comments: what an earlier version named
#     them is read only by the lowercase tests that keep such a folder from
#     being taken for a condition;
#   - every reader of the experiment refuses one holding its results folder
#     under another name: EnsureResultsRoot, Setup as it starts,
#     ResolveResultsPath call RefuseMisnamedResults (the copies are held
#     identical by cross_family_functions, so a call deleted everywhere would
#     pass that);
#   - ResultsRoot (the segmentation block) and
#     ResolveResultsPath (the measurement block) join that name onto FilePath,
#     and the launcher's ResultsRoot and MeasuredRoot onto the root;
#   - DOC_REL spells what the blocks join, and the launcher's
#     SELECTION_FOLDERS are the folders ResolveResultsPath looks for: move one,
#     move the others;
#   - in the launcher, every DOC_REL and DARK_REFERENCE_REL read goes through
#     ResultsRoot (or a renamed results folder found by its marker,
#     getPath()): read at the experiment's top, the marks vanish and the
#     darkfield marker is deleted on every choice;
#   - no Details/ tier left (comments aside), and no DocDetails or DETAILS_REL;
#   - no selection, export or Merged folder joined onto FilePath or
#     ProcessingPath, which name the raw experiment;
#   - in the measurement family, FilePath + only in ReadMeasurementConfig and
#     ResolveResultsPath: every other path is built on ResultsPath, or a menu
#     pointed at the results folder reads one level and writes another;
#   - ResultsRoot(), MeasurementDocFolder(), ResultsFolder(...),
#     ResultsFolderName(...) and MisnamedResultsMessage(...) only ever
#     assigned, alone: a string-returning call
#     that leads an operator, follows a return or goes straight into a call
#     stops the macro (rulebook, The parser, restriction 2), and the lint cannot
#     know a user function returns a string.
check_results_folder() {
	local js a b c d e f g h x dr meas_rep sl rp plain out=""
	js=$(find "${SHIPPED[@]}" -name '*.js' | LC_ALL=C sort)
	meas_rep=$(head -1 "$TMP/meas.list")
	notcomment() { grep -v -E '^[^:]*:[0-9]+:[[:space:]]*(//|\*|/\*)'; }
	fbody() { awk -v n="function $2(" 'index($0, n) == 1 { p = 1 } p { print } p && /^}/ { exit }' "$1"; }
	# The name, by the function each use is in: only ResultsFolderName writes
	# it, and the old folder's path is written nowhere
	a=$( { tr '\n' '\0' < "$TMP/ijm.list"; printf '%s\n' "$js" | tr '\n' '\0'; } | xargs -0 awk '
		FNR == 1 { fn = "(main body)" }
		/^function [A-Za-z0-9_]+\(/ { fn = $2; sub(/\(.*/, "", fn) }
		/^[ \t]*(\/\/|\*|\/\*)/ { next }
		index($0, "_FluoroMAP Results/") || ((index($0, "\"_FluoroMAP Results - ") || index($0, "\"_FluoroMAP Results\"")) && fn != "ResultsFolderName") {
			t = $0; sub(/^[ \t]+/, "", t); print FILENAME ":" FNR ": in " fn ": " t
		}')
	[ -n "$a" ] && out="$out$a"$'\n'
	# Every output beside the condition folders starts with an underscore
	plain=$( { tr '\n' '\0' < "$TMP/ijm.list"; printf '%s\n' "$js" | tr '\n' '\0'; } | xargs -0 awk '
		/^[ \t]*(\/\/|\*|\/\*)/ { next }
		/(^|[^_])FluoroMAP (Results|Documentation)([^A-Za-z]|$)/ || /(^|[^_])(Segmentation|Measurement) record\.txt/ \
			|| (match($0, /[A-Z][A-Za-z0-9]*Results\.csv/) && substr($0, RSTART - 1, 1) != "_") {
			t = $0; sub(/^[ \t]+/, "", t); print FILENAME ":" FNR ": no underscore: " t
		}')
	[ -n "$plain" ] && out="$out$plain"$'\n'
	# Joined onto the experiment folder, in each family
	{ fbody "$SETUP" ResultsRoot | grep -q -F 'rrtName = ResultsFolderName(FilePath);' \
		&& fbody "$SETUP" ResultsRoot | grep -q -F 'return FilePath + rrtName + "/";'; } \
		|| out="${out}ResultsRoot does not join ResultsFolderName(FilePath) onto FilePath"$'\n'
	{ fbody "$meas_rep" ResolveResultsPath | grep -q -F 'rrpName = ResultsFolderName(FilePath);' \
		&& fbody "$meas_rep" ResolveResultsPath | grep -q -F 'rrpRes = FilePath + rrpName + "/";'; } \
		|| out="${out}ResolveResultsPath does not look for ResultsFolderName(FilePath) in FilePath"$'\n'
	for x in ResultsRoot MeasuredRoot; do
		fbody "$LAUNCHER" $x | grep -q -F 'root + ResultsFolderName(root) + "/"' \
			|| out="${out}the launcher's $x does not join ResultsFolderName(root) onto the root"$'\n'
	done
	# Every reader of the experiment refuses a results folder under another name
	while IFS='|' read -r x y z; do
		fbody "$x" "$y" | grep -q -F "$z" || out="${out}$y ($(basename "$x" .ijm)) does not call $z"$'\n'
	done <<EOF
$SETUP|EnsureResultsRoot|RefuseMisnamedResults(FilePath);
$SETUP|ExperimentAtStart|RefuseMisnamedResults(easFolder);
$meas_rep|ResolveResultsPath|RefuseMisnamedResults(FilePath);
EOF
		dr=$(sed -n 's/^var DOC_REL = "\(.*\)";$/\1/p' "$LAUNCHER")
	grep -q -F "DocPath = edfRoot + \"$dr\";" "$SETUP" || out="${out}DOC_REL \"$dr\" is not the folder EnsureDocFolder makes"$'\n'
	grep -q -F "return ResultsPath + \"$dr\";" "$meas_rep" || out="${out}DOC_REL \"$dr\" is not MeasurementDocFolder's"$'\n'
	sl=$(sed -n 's/^var SELECTION_FOLDERS = \[\(.*\)\];$/\1/p' "$LAUNCHER" | tr ',' '\n' | sed 's/^[[:space:]]*"//; s/"[[:space:]]*$//' | LC_ALL=C sort)
	rp=$(awk '/^function ResolveResultsPath\(/ { p = 1 } p && /File\.isDirectory\(rrpCond \+ "/ { s = $0; sub(/.*rrpCond \+ "/, "", s); sub(/\/".*/, "", s); print s } p && /^}/ { exit }' "$meas_rep" | LC_ALL=C sort)
	if [ -z "$sl" ] || [ "$sl" != "$rp" ]; then out="${out}SELECTION_FOLDERS [$(echo $sl)] are not the folders ResolveResultsPath looks for [$(echo $rp)]"$'\n'; fi
	g=$(grep -n -E 'DOC_REL|DARK_REFERENCE_REL' "$LAUNCHER" | notcomment | grep -v -E '^[0-9]+:var (DOC_REL|DARK_REFERENCE_REL) = ' | grep -v -F 'ResultsRoot(' | grep -v -F 'EnsureSlash("" + subs[r].getPath()) + DARK_REFERENCE_REL' | sed "s|^|$LAUNCHER:|")
	[ -n "$g" ] && out="$out$g   <- read through ResultsRoot(root)"$'\n'
	b=$( { tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -n 'Details/'; printf '%s\n' "$js" | tr '\n' '\0' | xargs -0 grep -n 'Details/'; } | notcomment)
	c=$( { tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -n -E 'DocDetails|DETAILS_REL'; printf '%s\n' "$js" | tr '\n' '\0' | xargs -0 grep -n -E 'DocDetails|DETAILS_REL'; })
	d=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -n -E '(FilePath|ProcessingPath)[^;]*"[^"]*(Individual Selections|Individual Cells|3D Selections|Timecourse Selections|FRAP Series|CellProfiler Images|3D Colocalization Images|Timecourse Colocalization Images|Merged)' | notcomment)
	e=$(tr '\n' '\0' < "$TMP/meas.list" | xargs -0 awk '
		FNR == 1 { fn = "(main body)" }
		/^function [A-Za-z0-9_]+\(/ { fn = $2; sub(/\(.*/, "", fn) }
		/FilePath[ \t]*\+/ && !/^[ \t]*(\/\/|\*|\/\*)/ { if (fn != "ReadMeasurementConfig" && fn != "ResolveResultsPath") print FILENAME ":" FNR ": FilePath + in " fn }')
	f=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -n -E '(^|[^A-Za-z0-9_])(ResultsRoot\(\)|MeasurementDocFolder\(\)|ResultsFolder\(|ResultsFolderName\(|MisnamedResultsMessage\()' | notcomment \
		| grep -v -E '^[^:]*:[0-9]+:function (ResultsRoot|MeasurementDocFolder|ResultsFolder|ResultsFolderName|MisnamedResultsMessage)\(' \
		| grep -v -E '^[^:]*:[0-9]+:[[:space:]]*[A-Za-z_][A-Za-z0-9_]* = (ResultsRoot\(\)|MeasurementDocFolder\(\)|ResultsFolder\([^;]*\)|ResultsFolderName\([^;]*\)|MisnamedResultsMessage\([^;]*\));$' \
		| sed 's/$/   <- assign it alone first/')
	for x in "$b" "$c" "$d" "$e" "$f"; do [ -n "$x" ] && out="$out$x"$'\n'; done
	if [ -z "$(printf '%s' "$out" | grep .)" ]; then pass "one results folder name, joined in each family and the launcher; no Details/ tier; no selection folder on the raw experiment"
	else printf '%s' "$out" | grep . | cut -c1-170 | indent; fail "the results folder is named or bypassed another way (above)"; fi
}

# Guards the config's ownership: every macro names FluoroMAP Config.txt only
# through ConfigPath, and writes it only through ConfigPatch, which patches the
# keys a caller owns (*The config - where it lives and who writes it*). A
# File.saveString onto the config path rebuilds the file from one program's
# view and drops every other program's keys; a temp-folder path reads a config
# no program writes any more. The main menu's whole-file write for a new
# experiment is JavaScript and deliberate, so it is not in scope.
check_config_writes() {
	local a b c
	a=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -nE 'File\.saveString\([^;]*,[[:space:]]*(StoredParameters|ssCfg|ConfigPath\(\))[[:space:]]*\)')
	b=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 grep -n '"FluoroMAP Config.txt"' | grep -v 'cptPath = cptDir + "FluoroMAP Config.txt";')
	c=$(grep -n 'FluoroMAP Config.txt' "$LAUNCHER" | grep -v '^[0-9]*:[[:space:]]*//' | grep -v 'IJ.getDirectory("preferences") + "FluoroMAP Config.txt"' | grep -v '^[0-9]*:[[:space:]]*\*')
	if [ -z "$a$b$c" ]; then pass "the config is named only by ConfigPath and written only by ConfigPatch"
	else printf '%s\n' "$a" "$b" "$c" | grep . | cut -c1-160 | indent; fail "a macro names or writes the config another way (above)"; fi
}

#----------------------------------------------------------------------------
# Script engine and Fiji checks - need Java; skipped by --quick
#----------------------------------------------------------------------------

# Finds Java and the jars once. Fiji 2.18 runs on Java 21, where Nashorn is the
# standalone nashorn-core jar (shell org.openjdk.nashorn.tools.Shell) and needs
# the asm-* jars beside it; jdk.nashorn.tools.Shell does not exist there.
# Classpath entries are passed in C:/ form under Git Bash, which converts a lone
# /c/ path for a native program but not a ";"-joined classpath; CPSEP is ":" on
# macOS and Linux. Java is Fiji's own, the first under java/ that runs on this
# system, since one Fiji folder can hold several systems'; then JAVA_HOME's; then
# the PATH's.
JAVA_STATE=""
find_java() {
	[ -n "$JAVA_STATE" ] && return
	local fu; fu="$FIJI_DIR"
	command -v cygpath >/dev/null && fu=$(cygpath -u "$FIJI_DIR")
	mp() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
	if [ ! -d "$fu" ]; then JAVA_STATE="Fiji not found at $FIJI_DIR (set FIJI_DIR)"; return; fi
	local nash rhino ij groovy j
	JRE=""
	while IFS= read -r j; do
		"$j" -version >/dev/null 2>&1 </dev/null && { JRE="$j"; break; }
	done < <(find "$fu/java" \( -path '*/bin/java' -o -path '*/bin/java.exe' \) 2>/dev/null | LC_ALL=C sort
	         [ -n "${JAVA_HOME:-}" ] && ls "$JAVA_HOME/bin/java" "$JAVA_HOME/bin/java.exe" 2>/dev/null
	         command -v java)
	nash=$(ls "$fu"/jars/nashorn-core-*.jar 2>/dev/null | head -1)
	rhino=$(ls "$fu"/jars/rhino-*.jar 2>/dev/null | head -1)
	ij=$(ls "$fu"/jars/ij-*.jar 2>/dev/null | head -1)
	groovy=$(ls "$fu"/jars/groovy-[0-9]*.jar 2>/dev/null | head -1)
	if [ -z "$JRE" ]; then JAVA_STATE="no Java that runs here under $FIJI_DIR/java, in JAVA_HOME or on the PATH"; return; fi
	if [ -z "$nash" ] || [ -z "$rhino" ] || [ -z "$ij" ] || [ -z "$groovy" ]; then JAVA_STATE="missing nashorn-core, rhino, ij or groovy jar in $FIJI_DIR/jars"; return; fi
	NCP="$(mp "$nash")"
	for j in "$fu"/jars/asm-*.jar; do NCP="$NCP$CPSEP$(mp "$j")"; done
	RHINO="$(mp "$rhino")"; IJJAR="$(mp "$ij")"
	# Groovy on both engines' classpaths too, so a check can compile a shipped
	# helper (Shared scripts/*.groovy) in the shell as the macros do
	GROOVYJAR="$(mp "$groovy")"
	if [ "$CPSEP" = ";" ]; then FIJI_EXE=$(ls "$fu"/fiji-windows-x64.exe "$fu"/ImageJ-win64.exe 2>/dev/null | head -1)
	else FIJI_EXE=$(ls "$fu/fiji" 2>/dev/null); fi
	JAVA_STATE="ok"
}
nashorn() { timeout 300 "$JRE" -cp "$NCP$CPSEP$IJJAR$CPSEP$GROOVYJAR" org.openjdk.nashorn.tools.Shell "$@" 2>&1; }
rhino()   { timeout 300 "$JRE" -cp "$RHINO$CPSEP$IJJAR$CPSEP$GROOVYJAR" org.mozilla.javascript.tools.shell.Main "$@" 2>&1; }
java_gate() {
	if [ $QUICK -eq 1 ]; then skip "--quick"; return 1; fi
	find_java
	if [ "$JAVA_STATE" != ok ]; then skip "$JAVA_STATE"; return 1; fi
	return 0
}

# Guards the main menu: Check manifest.js (every path, id, stage key, link and
# next) under Rhino, and under Nashorn through a readFile wrapper since
# readFile is a Rhino builtin; Check constants.js under both engines, which
# disagree about inherited constants. Each control line must read as expected
# (undefined under Nashorn, 2 under Rhino), or the audit tests nothing.
check_menu_checkers() {
	java_gate || return
	local bad=0 out
	cat > "$TMP/manifest-nashorn.js" <<'EOF'
var readFile = function(p){ return new java.lang.String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(p)), "UTF-8"); };
load("Check manifest.js");
EOF
	local wrap; wrap="$TMP/manifest-nashorn.js"; command -v cygpath >/dev/null && wrap=$(cygpath -m "$wrap")
	pushd "0 Main menu" >/dev/null || { fail "no 0 Main menu folder"; return; }
	for eng in rhino nashorn; do
		if [ $eng = rhino ]; then out=$(rhino -f "Check manifest.js"); else out=$(nashorn "$wrap"); fi
		if printf '%s\n' "$out" | grep -q 'checked, 0 problems$' && ! printf '%s\n' "$out" | grep -qE '\?\?|FAIL'; then
			echo "manifest  $eng: $(printf '%s\n' "$out" | grep 'checked,')" | indent
		else echo "manifest  $eng:" | indent; printf '%s\n' "$out" | grep -E '\?\?|FAIL|problems|Error' | indent; bad=1; fi
	done
	for eng in nashorn rhino; do
		if [ $eng = rhino ]; then out=$(rhino -f "Check constants.js"); want=2; else out=$(nashorn "Check constants.js"); want=undefined; fi
		if printf '%s\n' "$out" | grep -q '^0 undefined of' && printf '%s\n' "$out" | grep -q '^0 required classes absent' \
		   && printf '%s\n' "$out" | grep -q "inherited-only: $want\$" && printf '%s\n' "$out" | grep -q 'threw: true'; then
			echo "constants $eng: $(printf '%s\n' "$out" | grep '^0 undefined of'), control $want" | indent
		else echo "constants $eng:" | indent; printf '%s\n' "$out" | grep -E 'UNDEFINED|ABSENT|undefined of|absent of|inherited-only|threw|Error' | indent; bad=1; fi
	done
	popd >/dev/null
	[ $bad -eq 0 ] && pass "manifest on both engines, constants on both, controls as expected" \
	               || fail "a main menu checker failed (above)"
}

# Every script a macro builds in its strings for eval("script") parses, on both
# engines (Check macro scripts.js): ImageJ returns "" for one that does not, and
# the macro carries on. Its control, a broken script, must be caught.
check_macro_scripts() {
	java_gate || return
	local bad=0 out eng
	for eng in nashorn rhino; do
		if [ $eng = rhino ]; then out=$(rhino -f "Check macro scripts.js"); else out=$(nashorn "Check macro scripts.js"); fi
		if printf '%s\n' "$out" | grep -q '^control.*: caught' && printf '%s\n' "$out" | grep -qE '^[1-9][0-9]+ scripts in [0-9]+ macros, 0 do not parse'; then
			echo "$eng: $(printf '%s\n' "$out" | grep 'do not parse')" | indent
		else echo "$eng:" | indent; printf '%s\n' "$out" | cut -c1-300 | tail -20 | indent; bad=1; fi
	done
	[ $bad -eq 0 ] && pass "every script the macros build parses, on both engines" \
	               || fail "a macro builds a script that does not parse (above)"
}

# Guards the app server's doors (0 Main menu/App server.js). Its list of the
# results files a load reads at the top of the results folder
# (MEASUREMENT_NAMES) is frozen at the thirteen names the routines wrote there
# before each measurement had its own folder, so an older experiment still
# loads. Each routine names its own folder, _Measurement - <Name>, on one line,
# var MeasureName = "<name>"; every such name must pass the server's rule for
# a folder's name (IsMeasureName), or Load from folder would pass that
# routine's results over. A var MeasureName line of any other form fails,
# since its name cannot be read here; no declaration at all is a REVIEW line,
# not a failure.
check_save_door() {
	local served frozen n cm
	frozen="_CellMorphologyResults.csv _ColocalizationResults.csv _CompartmentResults.csv _DispersionResults.csv"
	frozen="$frozen _FRAPResults.csv _IntensityResults.csv _MitoMorphology3DResults.csv _MitoMorphologyResults.csv"
	frozen="$frozen _NuclearMorphologyResults.csv _PunctaCount3DResults.csv _PunctaCountResults.csv"
	frozen="$frozen _TimecourseMergedResults.csv _TimecourseResults.csv"
	served=$(awk '/^var MEASUREMENT_NAMES = \[/ { p = 1; next } p && /^\];/ { exit } p' "0 Main menu/App server.js" \
		| sed 's/^[[:space:]]*"//; s/",\{0,1\}[[:space:]]*$//')
	if [ "$(echo $served)" != "$frozen" ]; then
		echo "App server.js MEASUREMENT_NAMES: $(echo $served)" | indent
		echo "the thirteen, frozen:            $frozen" | indent
		fail "MEASUREMENT_NAMES is not the thirteen legacy names (above)"
		return
	fi
	tr '\n' '\0' < "$TMP/meas.list" | xargs -0 grep -HE '^[[:space:]]*var[[:space:]]+MeasureName([[:space:]]|=|;|$)' > "$TMP/measure.all"
	grep -vE '^[^:]*:[[:space:]]*var MeasureName = "[^"\\]*";[[:space:]]*(//.*)?$' "$TMP/measure.all" > "$TMP/measure.odd"
	if [ -s "$TMP/measure.odd" ]; then
		cut -c1-200 "$TMP/measure.odd" | indent
		fail "a routine declares MeasureName other than as var MeasureName = \"<name>\"; (above)"
		return
	fi
	sed -E 's/^([^:]*):[[:space:]]*var MeasureName = "([^"\\]*)";.*$/\1'"$TAB"'\2/' "$TMP/measure.all" > "$TMP/measure.names"
	n=$(grep -c . "$TMP/measure.names")
	[ "$n" -eq 0 ] && review "no routine declares var MeasureName = \"<name>\"; yet, so no folder name was checked against the rule"
	pass "13 legacy names, frozen; $n MeasureName declarations, each readable here"
}

#----------------------------------------------------------------------------
# Optional: a results CSV
#----------------------------------------------------------------------------

# Guards the parsing contract: the file opens with the identifier columns and
# has no Label, and every row's identifiers are readable, or the app rejects the
# whole file (parse_imagej_columns). A Label column means TidyResultsCSV was
# stopped and the run's notes said why. Needs a CSV a run wrote: --csv <file>.
check_label_conformance() {
	if [ -z "$CSV" ]; then skip "no CSV given (--csv <experiment>/_<Name>Results.csv)"; return; fi
	if [ ! -f "$CSV" ]; then fail "no such file: $CSV"; return; fi
	local head n out
	head=$(head -1 "$CSV" | tr -d '\r')
	case "$head" in
		Condition,Image,Selection,Channel,Measurement,Object|Condition,Image,Selection,Channel,Measurement,Object,*) ;;
		*Label*) fail "a Label column in place of the identifier columns: the rewrite was stopped (the run's end-of-run notes say why)"; return ;;
		*) fail "does not open with Condition,Image,Selection,Channel,Measurement,Object: $head"; return ;;
	esac
	n=$(tail -n +2 "$CSV" | grep -c .)
	if [ "$n" -eq 0 ]; then fail "no rows"; return; fi
	# Fields split as CSV: a condition or image holding a comma is in quotes.
	# A row's identifiers: Condition and Image filled, Selection, Channel and
	# Measurement whole numbers. The Object column: one value on every row - a
	# kind, or Unknown. A blank one the apps read as not recorded, which from a
	# current program is a fault in it; two values they refuse (parse_object_col).
	out=$(gawk -v FPAT='([^,]*)|("([^"]|"")*")' 'NR == 1 { next }
		NF { sub(/\r$/, ""); $0 = $0
		     if ($1 ~ /^(""|"" *""|)$/ || $2 ~ /^(""|"" *""|)$/ || $3 !~ /^[0-9]+$/ || $4 !~ /^[0-9]+$/ || $5 !~ /^[0-9]+$/) bad++
		     if ($6 == "") b++; else u[$6] = 1 }
		END { k = 0; for (x in u) { k++; w = x }
		      if (bad) print "bad " bad; else if (k == 0) print "blank"; else if (k > 1 || b) print "several"; else print "one " w }' "$CSV")
	case "$out" in
		"one "*) pass "$n rows, every identifier readable; Object ${out#one } on every row" ;;
		"bad "*) fail "$n rows, ${out#bad } with identifiers the app cannot read: it rejects the file" ;;
		blank)   fail "$n rows readable, but the Object column is blank: a measurement program writes a kind or Unknown (the apps read it as not recorded)" ;;
		*)       fail "$n rows readable, but more than one Object value: the apps reject the file" ;;
	esac
}

#----------------------------------------------------------------------------
# Review sweeps - hits to read, never PASS or FAIL; printed with --review
#----------------------------------------------------------------------------

# An array-returning call may not be an argument. Every hit is a user function
# call in an argument slot; almost all return a scalar, which is legal. Read the
# hits and check only whether the callee returns an array.
check_review_array_arguments() {
	if [ $REVIEW -eq 0 ]; then review "not run (--review prints the hits)"; return; fi
	local out; out=$(find "$SEG" "$MEAS" -name '*.ijm' -print0 | xargs -0 grep -nE '[(,] *[A-Z][A-Za-z0-9_]*\(')
	printf '%s\n' "$out" | cut -c1-200 | indent
	review "$(printf '%s\n' "$out" | grep -c .) hits to read: is any callee array-returning?"
}

# The lint's WARNs: legal shapes that a documented mistake takes (a function
# local sharing a main-code name, a loop counter that is a var, a hook call).
check_review_ijm_lint() {
	if [ $REVIEW -eq 0 ]; then review "not run (--review prints the hits)"; return; fi
	if [ ! -f "Documentation/IJM lint.awk" ]; then review "the lint is not in this copy of the code"; return; fi
	local out; out=$(tr '\n' '\0' < "$TMP/ijm.list" | xargs -0 gawk -f "Documentation/IJM lint.awk" | grep ' WARN ')
	printf '%s\n' "$out" | cut -c1-220 | indent
	review "$(printf '%s\n' "$out" | grep -c .) lint WARNs to read"
}

# A dropdown option compared against a repeated literal: options of
# addChoice/addRadioButtonGroup that appear in no == or != comparison. Most hits
# are legitimate (labels, method names, an else branch); what matters is a
# default option that no comparison names.
check_review_dialog_choices() {
	if [ $REVIEW -eq 0 ]; then review "not run (--review prints the hits)"; return; fi
	local f m total=0 j="$TMP/dc.j" o="$TMP/dc.o" c="$TMP/dc.c"
	while IFS= read -r -d '' f; do
		sed 's://.*::' "$f" | tr '\n' '\001' | sed $'s/\001[ \t]*+/ +/g' | tr '\001' '\n' > "$j"
		grep -oE 'add(Choice|RadioButtonGroup)\([^;]*' "$j" | grep -oE '"[^"]+"' | sort -u > "$o"
		grep -oE '[=!]= *"[^"]+"' "$j" | grep -oE '"[^"]+"' | sort -u > "$c"
		m=$(comm -23 "$o" "$c")
		[ -n "$m" ] && { echo "### $f" | indent; printf '%s\n' "$m" | indent; total=$((total + $(printf '%s\n' "$m" | grep -c .))); }
	done < <(find "$SEG" "$MEAS" -name '*.ijm' -print0)
	review "$total options in no comparison: read for a default nothing handles"
}

#----------------------------------------------------------------------------
# Run
#----------------------------------------------------------------------------

echo "verify.sh: $(grep -c . "$TMP/ijm.list") shipped macros; mode: $([ $QUICK -eq 1 ] && echo quick || echo full)$([ $REVIEW -eq 1 ] && echo ', review')"
# The Java checks and the lint (pstart, above), started before the index and
# the text checks and finished after them (pfinish, below)
pstart \
	ijm_lint \
	menu_checkers \
	macro_scripts \
	save_door
build_index

run block_identity
run brackets_balance
run duplicate_functions
run cr_bytes
run script_ascii
run unclosed_strings
run rulebook_index
run smart_settings_block
run app_shared_block
run shared_names
run cross_family_functions
run measurement_block_handcopies
run cell_mask_chain
run one_setup
run image_processing_pair
run prepared_images
run macro3_pair
run exclusion
run frap_detection
run hand_copies
run four_d_reader
run long_imports
run helper_files
run near_copies
run outside_reads
run bright_presses
run pixel_unit_tests
run brush_wiring
run grid_wiring
run doc_tree
run results_folder
run config_writes
pfinish
run label_conformance
run review_array_arguments
run review_ijm_lint
run review_dialog_choices

printf '\n================ summary ================\n'
nfail=0
for i in "${!CHECKS[@]}"; do
	printf '%-34s %-6s %s\n' "${CHECKS[$i]}" "${RESULTS[$i]}" "${NOTES[$i]}"
	[ "${RESULTS[$i]}" = FAIL ] && nfail=$((nfail + 1))
done
printf '\n%d FAIL. REVIEW sweeps are read, not scored.\n' "$nfail"
[ $nfail -eq 0 ]
