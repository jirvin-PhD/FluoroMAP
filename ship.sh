#!/usr/bin/env bash
#
# ship.sh - stage FluoroMAP into a Fiji installation, in the update site's layout.
#
#   ./ship.sh                 the working tree into FIJI_DIR: to try the
#                             installed layout on this machine
#   ./ship.sh --rev <rev>     a committed revision (a tag, branch or hash)
#                             instead: the only kind of stage to upload from
#   ./ship.sh --dry-run       say what would be added, replaced and removed, and
#                             run every check that needs no copy; write nothing
#   ./ship.sh --no-apps       leave lib/FluoroMAP/Apps/ exactly as it is
#   ./ship.sh --remove        take FluoroMAP out of FIJI_DIR, and nothing else
#   ./ship.sh --no-verify     skip verify.sh (a working-tree stage only: a --rev
#                             stage is what gets uploaded, and always runs it)
#
# Options combine. Runs in bash on Windows (Git Bash), macOS and Linux, from any
# directory: it changes to its own folder, the repository root (REPO_DIR=... for
# another checkout).
#
# NEEDS bash, gawk (verify.sh's) and a Fiji with its own JDK, as Fiji's downloads
# with Java have. git in a git checkout, and for --rev; a folder that is not one,
# an unpacked archive, stages every file under the shipped folders. The analysis
# apps are built first, by build_apps() (3 Shiny apps/Exporting/build.R), which
# needs R; --no-apps stages without them.
#
# EVERY PROGRAM LOADS ITS COMPILED HELPERS FROM THE JAR THIS BUILDS, run from the
# installation or from the repository alike (CompiledLoad). After editing any
# Shared scripts/*.groovy, close Fiji and run this again: a repository run
# beside a jar built from another source stops and says so. A running Fiji holds
# the jar open: Windows will not let it be replaced, and on macOS and Linux that
# Fiji goes on with the old one.
#
# Writes in four places under FIJI_DIR, each FluoroMAP's alone:
#     plugins/FluoroMAP/   images/FluoroMAP/   lib/FluoroMAP/
#     plugins/FluoroMAP_.jar    the Plugins menu entry: Update site/plugins.config, alone
# and, through the Updater check, Fiji's own checksum cache (.checksums).
# Writes nothing into the repository; temporary files go in one mktemp
# directory, removed on exit. Never uploads: the upload is a person's step, at
# a console that can take the password.
#
# The layout and the reasons for it are the guidelines', *Shipping to the
# update site*. Exits 1 if any check FAILs, 0 otherwise.

# The Fiji folder, the one that holds jars/ and plugins/.
FIJI_DIR="${FIJI_DIR:-}"

REV=""; DRY=0; NOAPPS=0; REMOVE=0; NOVERIFY=0
while [ $# -gt 0 ]; do
	case "$1" in
		--rev)       shift; REV="${1:-}"; [ -n "$REV" ] || { echo "--rev needs a revision"; exit 2; } ;;
		--dry-run)   DRY=1 ;;
		--no-apps)   NOAPPS=1 ;;
		--remove)    REMOVE=1 ;;
		--no-verify) NOVERIFY=1 ;;
		-h|--help)   awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
		*) echo "unknown option: $1 (try --help)"; exit 2 ;;
	esac
	shift
done
[ $NOVERIFY = 1 ] && [ -n "$REV" ] && { echo "--no-verify is for a working-tree stage: a --rev stage is what gets uploaded"; exit 2; }

#----------------------------------------------------------------------------
# What differs between Windows, macOS and Linux: all of it is here
#----------------------------------------------------------------------------

# This folder as Java reads it: C:/ form under Git Bash, whose own pwd says /c/
here() { pwd -W 2>/dev/null || pwd; }
# What Java's class path is joined with
CPSEP=":"
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) CPSEP=";" ;; esac
# A Mac may have shasum only
sha256() { if command -v sha256sum > /dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
# Lines in a file, or in what is piped in. A Mac's wc pads its number with spaces
count() { awk 'END { print NR }' "$@"; }
# Puts a file in its place. On macOS and Linux the old one is taken away first, so a
# running Fiji keeps what it has open; written over, it could crash that Fiji.
# Windows refuses while a Fiji holds it, and the check after the copy says so
put() { [ "$CPSEP" = ":" ] && rm -f "$2"; cp "$1" "$2"; }
# The JDK that compiles and packs the helpers: Fiji's own, the first under java/
# that runs on this system, since one Fiji folder can hold several systems'; then
# JAVA_HOME's; then the PATH's. Sets JAVA and JAR, both empty when there is none.
JAVA=""; JAR=""
find_jdk() {
	local jar java
	{ find "$FIJI/java" \( -path '*/bin/jar' -o -path '*/bin/jar.exe' \) 2>/dev/null | LC_ALL=C sort
	  [ -n "${JAVA_HOME:-}" ] && ls "$JAVA_HOME/bin/jar" "$JAVA_HOME/bin/jar.exe" 2>/dev/null
	  command -v jar; } > "$TMP/jdks"
	while IFS= read -r jar; do
		java="${jar%/*}/java"
		case "$jar" in *.exe) java="$java.exe" ;; esac
		"$java" -version > /dev/null 2>&1 < /dev/null || continue
		JAVA="$java"; JAR="$jar"
		return
	done < "$TMP/jdks"
}

cd "${REPO_DIR:-$(dirname "$0")}" || exit 2
REPO="$(here)"
[ -n "$FIJI_DIR" ] || { echo "Which Fiji? Give its folder: FIJI_DIR=\"/path/to/Fiji\" bash ship.sh"; exit 2; }
FIJI="$(cd "$FIJI_DIR" 2>/dev/null && here)" || { echo "FIJI_DIR is not a folder: $FIJI_DIR"; exit 2; }
[ -d "$FIJI/jars" ] && [ -d "$FIJI/plugins" ] || { echo "not a Fiji installation (no jars/ or plugins/): $FIJI"; exit 2; }
case "$FIJI/" in "$REPO/"*) echo "FIJI_DIR is inside the repository: $FIJI"; exit 2 ;; esac

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

# What ships, from where. ROOTS is verify.sh's SHIPPED.
ROOTS=("0 Main menu" "1 ROI selection" "2 Measurement routines" "Shared scripts")
EXTRA=("LICENSE.txt" "LICENSING.md" "licenses" "3 Shiny apps/FluoroMAP cute logo.png" "Update site/plugins.config" "Agent skill/fluoromap")
OURS=("plugins/FluoroMAP" "images/FluoroMAP" "lib/FluoroMAP" "plugins/FluoroMAP_.jar")
MENU_CONFIG="Update site/plugins.config"
# The menu entry's own jar. At plugins/ itself, with an underscore in its name:
# only such a jar's plain Plugins item is sorted among the other plugins, and a
# jar in a subfolder makes the folder a submenu.
MENU_JAR="plugins/FluoroMAP_.jar"
STAMP_DEST="plugins/FluoroMAP/Build.txt"
# One level under plugins/: Fiji's class path is plugins/*.jar and plugins/*/*.jar
# (config/jaunch/fiji.toml), so a jar any deeper is never loaded.
JAR_DEST="plugins/FluoroMAP/FluoroMAP-helpers.jar"
LAUNCHER="0 Main menu/FluoroMAP Main Menu.js"
APPS_SRC="3 Shiny apps/Exporting/build/apps"
APPS_DEST="lib/FluoroMAP/Apps"
# Each app's subdirectory and its source, as APP_SUBDIRS and APP_SRCS in build.R.
APPS=("measurement-processing|3 Shiny apps/Shiny app code/Measurement processing/FluoroMAP Measurement processing.R"
      "multi-replicate|3 Shiny apps/Shiny app code/Multi-replicate analysis/FluoroMAP Multi-replicate analysis.R")

#----------------------------------------------------------------------------
# Bookkeeping, as verify.sh's
#----------------------------------------------------------------------------

CHECKS=(); RESULTS=(); NOTES=()
record() { CHECKS+=("$CUR"); RESULTS+=("$1"); NOTES+=("$2"); printf '    => %s  %s\n' "$1" "$2"; }
pass()   { record PASS "$*"; }
fail()   { record FAIL "$*"; }
skip()   { record SKIP "$*"; }
section() { CUR="$1"; printf '\n== %s\n' "$1"; }

#----------------------------------------------------------------------------
# --remove: the four places, nothing else
#----------------------------------------------------------------------------

if [ $REMOVE = 1 ]; then
	for d in "${OURS[@]}"; do
		[ -e "$FIJI/$d" ] || continue
		echo "remove $d"
		[ $DRY = 1 ] || rm -rf "$FIJI/$d"
	done
	exit 0
fi

#----------------------------------------------------------------------------
# The source: the working tree, or a revision unpacked into TMP
#----------------------------------------------------------------------------

# GIT=1 when this folder is the top of a git checkout. An unpacked archive is not
# one, even inside somebody's own repository: --show-prefix names the way down to
# it there, and is empty only at the top.
GIT=0
prefix="$(git rev-parse --show-prefix 2>/dev/null)" && [ -z "$prefix" ] && GIT=1
if [ $GIT = 0 ] && [ -e .git ]; then echo "this is a git checkout, but git is missing or cannot read it (git status says why)"; exit 2; fi
if [ $GIT = 0 ] && [ -n "$REV" ]; then echo "--rev needs a git checkout, and this folder is not one: $REPO"; exit 2; fi

if [ -n "$REV" ]; then
	HASH="$(git rev-parse --verify --quiet "$REV^{commit}")" || { echo "not a revision: $REV"; exit 2; }
	SRC="$TMP/src"; mkdir "$SRC"
	git archive --format=tar "$HASH" | tar -x -C "$SRC" || { echo "git archive failed"; exit 2; }
	# The published code's archives leave its documents out (.gitattributes), and
	# verify.sh's lint is among them: taken by themselves, with the line ends stored
	if [ ! -d "$SRC/Documentation" ] && git cat-file -e "$HASH:Documentation" 2>/dev/null; then
		mkdir "$SRC/Documentation"
		git -c core.autocrlf=false archive --format=tar "$HASH:Documentation" | tar -x -C "$SRC/Documentation" || { echo "git archive failed"; exit 2; }
	fi
	STAMP="Built from revision $HASH ($REV)"
	( cd "$SRC" && find "${ROOTS[@]}" "${EXTRA[@]}" -type f 2>/dev/null ) | LC_ALL=C sort > "$TMP/files"
elif [ $GIT = 0 ]; then
	SRC="$REPO"
	# An archive unpacked in part would stage a program with files missing
	for f in "${ROOTS[@]}" "${EXTRA[@]}"; do
		[ -e "$f" ] || { echo "missing from this folder: $f (was the archive unpacked whole?)"; exit 2; }
	done
	STAMP="Built from FluoroMAP $(sed -n 's/^version: *//p' CITATION.cff 2>/dev/null | tr -d '"\r') source, no git checkout - not for upload"
	# Less what a file browser leaves behind
	find "${ROOTS[@]}" "${EXTRA[@]}" -type f ! -name '.*' ! -name Thumbs.db ! -name desktop.ini | LC_ALL=C sort > "$TMP/files"
else
	SRC="$REPO"
	HASH="$(git rev-parse HEAD)"
	untracked="$(git ls-files --others --exclude-standard -- "${ROOTS[@]}" "${EXTRA[@]}")"
	if git diff --quiet HEAD -- "${ROOTS[@]}" "${EXTRA[@]}" && [ -z "$untracked" ]; then
		STAMP="Built from the working tree at $HASH, with no changes"
	else
		STAMP="Built from the working tree at $HASH, WITH UNCOMMITTED CHANGES - not for upload"
	fi
	{ git ls-files -- "${ROOTS[@]}" "${EXTRA[@]}"; printf '%s\n' "$untracked"; } \
		| while IFS= read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done | LC_ALL=C sort -u > "$TMP/files"
fi
echo "source: $STAMP"
echo "into:   $FIJI"

#----------------------------------------------------------------------------
# verify.sh --quick, on the source being staged
#----------------------------------------------------------------------------

# A revision gets the full run: only it runs Check manifest.js, which is what
# catches a manifest naming a file the revision does not hold.
section verify
VOPT="--quick"; [ -n "$REV" ] && VOPT=""
if [ $NOVERIFY = 1 ]; then skip "--no-verify"
elif ( cd "$SRC" && FIJI_DIR="$FIJI" "$BASH" verify.sh $VOPT ) > "$TMP/verify.log" 2>&1; then pass "verify.sh ${VOPT:-(full)} on the source"
else tail -n 25 "$TMP/verify.log"; fail "verify.sh ${VOPT:-(full)} FAILs on the source: fix that first"
fi

#----------------------------------------------------------------------------
# Every file under the roots goes somewhere by a named rule, or is left out by one
#----------------------------------------------------------------------------

# $1 repository-relative path -> "ship <Fiji-relative path>" or "skip <reason>"
# or "none". The first match wins, so the exceptions come before their folder.
rule() {
	case "$1" in
		"0 Main menu/Info icon.png")            echo "ship images/FluoroMAP/Info icon.png" ;;
		"3 Shiny apps/FluoroMAP cute logo.png") echo "ship images/FluoroMAP/FluoroMAP cute logo.png" ;;
		# Setup's Channel type examples, where its ContentPicturePath looks second
		"1 ROI selection/Channel type examples/"*.png)
		                                        echo "ship images/FluoroMAP/Channel type examples/${1##*/}" ;;
		"2 Measurement routines/Colocalization/Colocalization.cpproj")
		                                        echo "ship lib/FluoroMAP/Colocalization.cpproj" ;;
		"2 Measurement routines/Colocalization/"*.R|"2 Measurement routines/Colocalization/"*.csv)
		                                        echo "skip offline extras are not in the install" ;;
		# Cellpose's pinned pixi.toml and pixi.lock: lib/, since the Updater carries
		# no .toml or .lock under plugins/; Cellpose.groovy looks for them there
		"Shared scripts/Cellpose environments/"*)
		                                        echo "ship lib/FluoroMAP/Cellpose environments/${1#Shared scripts/Cellpose environments/}" ;;
		# Nellie's the same way, with the napari placeholder its lock names by a
		# relative path; Nellie.groovy looks for them there
		"Shared scripts/Nellie environment/"*)
		                                        echo "ship lib/FluoroMAP/Nellie environment/${1#Shared scripts/Nellie environment/}" ;;
		# cp_measure's pinned pixi.toml and pixi.lock the same way; CpMeasure.groovy
		# looks for them there
		"Shared scripts/cp_measure environment/"*)
		                                        echo "ship lib/FluoroMAP/cp_measure environment/${1#Shared scripts/cp_measure environment/}" ;;
		# The agent skill, whole, where the menu's AgentGuide looks for it: lib/, since
		# the Updater carries no .md or .html under plugins/
		"Agent skill/fluoromap/"*__pycache__/*) echo "skip what Python leaves behind" ;;
		"Agent skill/fluoromap/"*)              echo "ship lib/FluoroMAP/agent skill/fluoromap/${1#Agent skill/fluoromap/}" ;;
		"Shared scripts/"*.groovy)             echo "skip compiled into $JAR_DEST" ;;
		"$MENU_CONFIG")                         echo "skip packed, alone, into $MENU_JAR" ;;
		# What the license covers, and where the helpers' source is (GPL section
		# 6): beside LICENSE.txt, as .txt, the only text extension plugins/ carries
		LICENSING.md)                           echo "ship plugins/FluoroMAP/LICENSING.txt" ;;
		"0 Main menu/"*|"1 ROI selection/"*|"2 Measurement routines/"*|"Shared scripts/"*|LICENSE.txt|licenses/*)
		                                        echo "ship plugins/FluoroMAP/$1" ;;
		*)                                      echo "none" ;;
	esac
}

# 0 when the Updater checksums a file at this Fiji-relative path: the
# directory-plus-extension table of imagej-updater's Checksummer, as the
# guidelines table it. A file it does not carry is never uploaded, silently.
carried() {
	local b="${1##*/}" ext=""
	case "$b" in *.*) ext="${b##*.}" ;; esac
	case "$1" in
		plugins/*) case "$ext" in jar|class|txt|ijm|py|rb|clj|js|bsh|groovy|gvy) return 0 ;; esac ;;
		images/*)  case "$ext" in png|tif|txt|ico) return 0 ;; esac ;;
		lib/*)     return 0 ;;
	esac
	return 1
}

section rules
: > "$TMP/plan"; : > "$TMP/skipped"; : > "$TMP/norule"
while IFS= read -r f; do
	r="$(rule "$f")"
	case "$r" in
		ship\ *) printf '%s\t%s\n' "$f" "${r#ship }" >> "$TMP/plan" ;;
		skip\ *) printf '%s  (%s)\n' "$f" "${r#skip }" >> "$TMP/skipped" ;;
		*)       printf '%s\n' "$f" >> "$TMP/norule" ;;
	esac
done < "$TMP/files"
if [ -s "$TMP/norule" ]; then sed 's/^/      /' "$TMP/norule"; fail "files no rule names: give each a destination or a reason to leave it out"
else pass "$(count "$TMP/plan") files to ship, $(count "$TMP/skipped") left out by a named rule"; fi
[ -s "$TMP/skipped" ] && sed 's/^/      left out: /' "$TMP/skipped"

#----------------------------------------------------------------------------
# The app bundle: build output, so it must be shown to match the source staged
#----------------------------------------------------------------------------

section apps
find_jdk
# Run by Fiji's own Groovy: names each app.json that is not its source, as one
# file app.R, and says CHECKED when it has read them all
cat > "$TMP/AppJson.groovy" <<'EOF'
import groovy.json.JsonSlurper
for (int i = 0; i + 1 < args.length; i += 2) {
	def held = new JsonSlurper().parse(new File(args[i]), 'UTF-8')
	String source = new File(args[i + 1]).getText('UTF-8')
	boolean same = held instanceof List && held.size() == 1 && held[0].name == 'app.R' && held[0].content == source
	if (!same) println('DIFFERS ' + args[i])
}
println('CHECKED')
EOF
if [ $NOAPPS = 1 ]; then skip "--no-apps: lib/FluoroMAP/Apps/ is left as it is"
elif [ ! -d "$REPO/$APPS_SRC" ]; then fail "no app bundle at $APPS_SRC: run build_apps() (build.R), or stage with --no-apps"
elif [ -z "$JAVA" ]; then skip "no Java to check the bundle with (the jar check, below)"
else
	pairs=()
	for pair in "${APPS[@]}"; do
		pairs+=("$REPO/$APPS_SRC/${pair%%|*}/app.json" "$SRC/${pair#*|}")
	done
	"$JAVA" -cp "$FIJI/jars/*" groovy.ui.GroovyMain "$TMP/AppJson.groovy" "${pairs[@]}" 2> "$TMP/appjson.err" | tr -d '\r' > "$TMP/appjson.txt"
	( cd "$REPO/$APPS_SRC" && find . -type f | sed 's|^\./||' ) | LC_ALL=C sort \
		| while IFS= read -r f; do printf '%s\t%s\n' "$APPS_SRC/$f" "$APPS_DEST/$f"; done > "$TMP/apps"
	if [ "$(cat "$TMP/appjson.txt")" = CHECKED ]; then pass "$(count "$TMP/apps") bundle files; both app.json match the source staged"
	elif ! grep -q -x CHECKED "$TMP/appjson.txt"; then tail -n 5 "$TMP/appjson.err"; fail "an app.json or its source could not be read (above)"
	else sed -n 's/^DIFFERS /      does not match its source: /p' "$TMP/appjson.txt"; fail "the bundle does not match the source staged: run build_apps() at that source, or --no-apps"; fi
fi

#----------------------------------------------------------------------------
# The compiled helpers: every Shared scripts/*.groovy of the source, with Fiji's
# own Groovy and against Fiji's own jars, into one jar. A helper added to
# Shared scripts/ is in the next jar without an edit here.
#----------------------------------------------------------------------------

section jar
mkdir -p "$TMP/jar/src" "$TMP/jar/classes"
cp "$SRC/Shared scripts/"*.groovy "$TMP/jar/src/" 2>/dev/null
# What CompiledLoad checks the jar against: STAMP, which an installation's
# Build.txt must equal, and SOURCES, each helper's file name and SHA-256, which
# a repository's Shared scripts/ must match. "public" makes each a field; with no
# modifier Groovy makes a property, a private field and a getter. Single-quoted,
# so Groovy interpolates nothing in them.
SOURCES=""
for g in "$TMP/jar/src/"*.groovy; do
	SOURCES="$SOURCES${SOURCES:+|}${g##*/}=$(sha256 "$g" | cut -d' ' -f1)"
done
# A working tree with changes names the helpers it packs: two builds at one
# commit with different uncommitted helpers had one stamp, so a jar a running
# Fiji held open through the second (the copy fails, and says so) passed
# CompiledLoad's installed check once Fiji was restarted, and ran stale
case "$STAMP" in
	*" - not for upload") STAMP="${STAMP% - not for upload} (helpers $(printf '%s' "$SOURCES" | sha256 | cut -c1-12)) - not for upload" ;;
esac
printf "class FluoroMapBuild {\n\tpublic static final String STAMP = '%s'\n\tpublic static final String SOURCES = '%s'\n}\n" \
	"$(printf '%s' "$STAMP" | tr -d "'")" "$SOURCES" > "$TMP/jar/src/FluoroMapBuild.groovy"
if [ -z "$JAR" ]; then fail "no JDK that runs here under $FIJI/java, in JAVA_HOME or on the PATH: the helpers cannot be compiled and packed (use a Fiji download that includes Java)"
elif ! "$JAVA" -cp "$FIJI/jars/*$CPSEP$FIJI/plugins/*" org.codehaus.groovy.tools.FileSystemCompiler \
		-d "$TMP/jar/classes" "$TMP/jar/src/"*.groovy > "$TMP/jar/compile.log" 2>&1; then
	tail -n 20 "$TMP/jar/compile.log"; fail "a helper does not compile with Fiji's Groovy"
else
	# Every helper's class is in the jar: one top-level class per file
	missing=""
	for g in "$TMP/jar/src/"*.groovy; do
		c="$(grep -m 1 -oE '^(final )?class [A-Za-z0-9]+' "$g" | awk '{print $NF}')"
		if [ -z "$c" ] || [ ! -f "$TMP/jar/classes/$c.class" ]; then missing="$missing [${g##*/}]"; fi
	done
	# A fixed date makes a jar a function of its contents, so an unchanged build
	# is an unchanged file to the Updater.
	"$JAR" --create --date="2000-01-01T00:00:00Z" --file "$TMP/jar/FluoroMAP-helpers.jar" \
		-C "$TMP/jar/classes" . || missing="$missing [jar failed]"
	# The menu entry's jar: plugins.config alone, at its root, where ImageJ reads it
	mkdir -p "$TMP/menu"
	cp "$SRC/$MENU_CONFIG" "$TMP/menu/plugins.config" 2>/dev/null || missing="$missing [no $MENU_CONFIG]"
	"$JAR" --create --date="2000-01-01T00:00:00Z" --file "$TMP/menu/FluoroMAP_.jar" \
		-C "$TMP/menu" plugins.config || missing="$missing [jar failed on the menu entry]"
	# The Java the menu asks for (JAVA_NEEDED) is the Java these classes load on: a
	# class file's major version, byte 8, is that Java plus 44. A newer JDK in Fiji
	# would raise it, and the menu would let an older Java through to a failed load
	need="$(sed -n 's/^var JAVA_NEEDED = \([0-9]*\);.*/\1/p' "$SRC/0 Main menu/FluoroMAP Main Menu.js")"
	built="$(od -An -tu1 -j7 -N1 "$TMP/jar/classes/FluoroMapBuild.class" 2>/dev/null | tr -d ' ')"
	if [ -n "$need" ] && [ -n "$built" ] && [ "$((built - 44))" = "$need" ]; then pass "the helpers are built for Java $need, which the menu asks for"
	else fail "the helpers are built for Java $((${built:-44} - 44)), and the menu's JAVA_NEEDED says [$need]"; fi
	if [ -z "$missing" ]; then pass "$(ls "$TMP/jar/src" | count) sources, $(ls "$TMP/jar/classes" | count) classes in $JAR_DEST; the menu entry in $MENU_JAR"
	else fail "not packed:$missing"; fi
fi

#----------------------------------------------------------------------------
# The plan's own rules: carried, no dotfile, no underscore, the menu entry, the launcher
#----------------------------------------------------------------------------

section layout
cut -f2 "$TMP/plan" > "$TMP/dests"
[ -f "$TMP/apps" ] && cut -f2 "$TMP/apps" >> "$TMP/dests"
echo "$STAMP_DEST" >> "$TMP/dests"
echo "$JAR_DEST" >> "$TMP/dests"
echo "$MENU_JAR" >> "$TMP/dests"
LC_ALL=C sort -o "$TMP/dests" "$TMP/dests"

bad="$(while IFS= read -r d; do carried "$d" || echo "$d"; done < "$TMP/dests")"
if [ -z "$bad" ]; then pass "the Updater carries every file at its destination"
else echo "$bad" | sed 's/^/      /'; fail "files the Updater would never see, so never upload"; fi

bad="$(grep -E '(^|/)\.' "$TMP/dests")"
if [ -z "$bad" ]; then pass "no dotfile (the Updater skips them)"; else echo "$bad" | sed 's/^/      /'; fail "dotfiles"; fi

bad="$(grep '^plugins/' "$TMP/dests" | grep -v -x -F "$MENU_JAR" | awk -F/ '$NF ~ /_/')"
if [ -z "$bad" ]; then pass "no underscore in a name under plugins/ but the menu entry's jar's"
else echo "$bad" | sed 's/^/      /'; fail "each would be a second Plugins menu item that bypasses the launcher"; fi

dup="$(uniq -d "$TMP/dests")"
if [ -z "$dup" ]; then pass "no two sources share a destination"; else echo "$dup" | sed 's/^/      /'; fail "two sources, one destination"; fi

# The menu entry: one line, a plain Plugins item (the jar it is packed into
# makes ImageJ sort it, MENU_JAR), naming a script this stage installs under
# plugins/.
cfg="$(grep -v '^#' "$SRC/$MENU_CONFIG" 2>/dev/null | grep .)"
run="$(printf '%s\n' "$cfg" | sed -n 's/.*ij\.plugin\.Macro_Runner("\([^"]*\)").*/\1/p')"
if [ "$(printf '%s\n' "$cfg" | grep -c .)" != 1 ]; then fail "$MENU_CONFIG must hold one entry, not $(printf '%s\n' "$cfg" | grep -c .)"
elif ! printf '%s\n' "$cfg" | grep -q '^Plugins, "'; then fail "the menu entry is not one Plugins item: $cfg"
elif [ -z "$run" ] || ! grep -q -x -F "plugins/$run" "$TMP/dests"; then fail "the menu entry runs a script this stage does not install: plugins/$run"
else pass "the menu entry, $(printf '%s\n' "$cfg" | cut -d, -f1-2), runs plugins/$run"; fi

# The launcher ships with ROOT_OVERRIDE emptied, the one edit made on the way.
n="$(grep -c '^var ROOT_OVERRIDE = ' "$SRC/$LAUNCHER")"
sed 's/^var ROOT_OVERRIDE = ".*";$/var ROOT_OVERRIDE = "";/' "$SRC/$LAUNCHER" > "$TMP/launcher.js"
if [ "$n" = 1 ] && [ "$(grep -c '^var ROOT_OVERRIDE = "";$' "$TMP/launcher.js")" = 1 ]; then pass "the staged launcher's ROOT_OVERRIDE is empty"
else fail "ROOT_OVERRIDE is not one line of the form the edit expects ($n found)"; fi

if grep -q '"macros/FluoroMAP/"' "$SRC/$LAUNCHER"; then
	fail "FindRoot names macros/FluoroMAP/: the install would find no root"
else pass "FindRoot names the installed layout"; fi

printf '%s\n' "$STAMP" > "$TMP/Build.txt"

#----------------------------------------------------------------------------
# What changes in FIJI_DIR
#----------------------------------------------------------------------------

section changes
# source path for each destination: the plan, the bundle, the two made here
{ cat "$TMP/plan"; [ -f "$TMP/apps" ] && cat "$TMP/apps"; printf '%s\t%s\n' "@stamp" "$STAMP_DEST" "@jar" "$JAR_DEST" "@menu" "$MENU_JAR"; } > "$TMP/all"
srcof() {   # $1 source column -> the file to copy
	case "$1" in
		"@stamp")    echo "$TMP/Build.txt" ;;
		"@jar")      echo "$TMP/jar/FluoroMAP-helpers.jar" ;;
		"@menu")     echo "$TMP/menu/FluoroMAP_.jar" ;;
		"$LAUNCHER") echo "$TMP/launcher.js" ;;
		"$APPS_SRC"/*) echo "$REPO/$1" ;;
		*)           echo "$SRC/$1" ;;
	esac
}
: > "$TMP/new"; : > "$TMP/changed"; same=0
while IFS=$'\t' read -r s d; do
	from="$(srcof "$s")"
	if [ ! -e "$FIJI/$d" ]; then printf '%s\t%s\n' "$from" "$d" >> "$TMP/new"
	elif ! cmp -s "$from" "$FIJI/$d"; then printf '%s\t%s\n' "$from" "$d" >> "$TMP/changed"
	else same=$((same + 1)); fi
done < "$TMP/all"
# Stale: in our places, not in this stage. --no-apps leaves the bundle alone.
: > "$TMP/stale"
for d in "${OURS[@]}"; do
	[ -e "$FIJI/$d" ] && ( cd "$FIJI" && find "$d" -type f ) >> "$TMP/stale"
done
LC_ALL=C sort -o "$TMP/stale" "$TMP/stale"
LC_ALL=C comm -23 "$TMP/stale" "$TMP/dests" > "$TMP/stale2"
if [ $NOAPPS = 1 ]; then grep -v "^$APPS_DEST/" "$TMP/stale2" > "$TMP/stale3"; else cp "$TMP/stale2" "$TMP/stale3"; fi

show() {   # $1 label, $2 list file (dest in column 2 when tabbed); the bundle summarised
	local a
	a="$(cut -f2- "$2" | grep -c "^$APPS_DEST/")"
	cut -f2- "$2" | grep -v "^$APPS_DEST/" | sed "s/^/      $1 /"
	[ "$a" -gt 0 ] && echo "      $1 $APPS_DEST/ ($a files)"
	return 0
}
show "new    " "$TMP/new"; show "replace" "$TMP/changed"; show "remove " "$TMP/stale3"
pass "$(count "$TMP/new") new, $(count "$TMP/changed") replaced, $(count "$TMP/stale3") removed, $same unchanged"

#----------------------------------------------------------------------------
# Copy: only what differs, so an unchanged file keeps its timestamp (the
# Groovy helpers' compile key, and the Updater's view)
#----------------------------------------------------------------------------

failed=0
for c in "${RESULTS[@]}"; do [ "$c" = FAIL ] && failed=1; done
if [ $DRY = 1 ]; then
	section copy; skip "--dry-run: nothing written"
elif [ $failed = 1 ]; then
	section copy; skip "a check FAILed: nothing written"
else
	section copy
	cat "$TMP/new" "$TMP/changed" | while IFS=$'\t' read -r from d; do
		mkdir -p "$FIJI/$(dirname "$d")" && put "$from" "$FIJI/$d" || echo "      could not write $d"
	done
	while IFS= read -r d; do rm -f "$FIJI/$d"; done < "$TMP/stale3"
	for d in "${OURS[@]}"; do [ -d "$FIJI/$d" ] && find "$FIJI/$d" -type d -empty -delete; done
	bad=0
	while IFS=$'\t' read -r s d; do cmp -s "$(srcof "$s")" "$FIJI/$d" || { echo "      differs: $d"; bad=1; }; done < "$TMP/all"
	if [ $bad = 0 ]; then pass "every staged file equals its source"
	else fail "the staged tree differs from the source: if the jar is among them, a running Fiji holds it open; close every Fiji on this installation and run again"; fi

	#------------------------------------------------------------------------
	# The Updater sees every file: the check the guidelines put first, since a
	# file it does not see fails only when somebody installs
	#------------------------------------------------------------------------
	section updater
	"$JAVA" -Djava.awt.headless=true -Dij.dir="$FIJI" -cp "$FIJI/jars/*$CPSEP$FIJI/plugins/*" \
		net.imagej.updater.CommandLine list > "$TMP/updater.txt" 2> "$TMP/updater.err"
	# One line a file: <Fiji-relative name> TAB (<STATUS>) TAB <timestamp>
	cut -f1 "$TMP/updater.txt" | LC_ALL=C sort > "$TMP/updater.files"
	miss="$(LC_ALL=C comm -23 "$TMP/dests" "$TMP/updater.files")"
	if [ -z "$miss" ]; then pass "the Updater lists all $(count "$TMP/dests") files"
	else echo "$miss" | sed 's/^/      unseen: /'; fail "files the Updater does not list"; fi

	#------------------------------------------------------------------------
	# The menu checkers, run from the installation
	#------------------------------------------------------------------------
	section checkers
	# TO BUILD: verify.sh's menu_checkers runner (Rhino and Nashorn), pointed at
	# "$FIJI/plugins/FluoroMAP/0 Main menu/". Check manifest.js first needs an
	# installed mode: it now asserts build.R, the logo and the .cpproj at their
	# checkout paths, none of which the install has there.
	skip "Check manifest.js has no installed mode yet"
fi

#----------------------------------------------------------------------------
# Summary
#----------------------------------------------------------------------------

printf '\n%-10s %-5s %s\n' check result note
for i in "${!CHECKS[@]}"; do printf '%-10s %-5s %s\n' "${CHECKS[$i]}" "${RESULTS[$i]}" "${NOTES[$i]}"; done
failed=0
for c in "${RESULTS[@]}"; do [ "$c" = FAIL ] && failed=1; done
if [ $failed = 0 ] && [ $DRY = 0 ]; then
	echo
	echo "Staged. Restart Fiji for Plugins > FluoroMAP."
	case "$STAMP" in
		*"revision"*) echo "To upload: Help > Update > Advanced mode > View local-only (or locally modified) files," ;
		              echo "select the FluoroMAP files, Upload to FluoroMAP." ;;
		*)            echo "Staged from the working tree: try it here, but upload only a --rev stage." ;;
	esac
fi
exit $failed
