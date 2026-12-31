#!/usr/bin/env bash
# IJM Book of Laws tests: the Plugins entries about how a plugin is declared, which a
# check inside a run cannot see, since the menus are built as Fiji starts. run
# all.sh runs this after its four runs.
#
#   bash "21 Plugins launcher.sh" <Fiji folder> <report>
#
# Each case lays out a scratch plugins folder, two plugins ImageJ sorts beside
# what is tested (StackReg_ and TurboReg_, copied from the installation), and
# starts Fiji on it with --plugins=, under -batch with the main class named, so
# that nothing comes on screen and there is a menu bar to read. The macro writes
# the Plugins menu's top level, in order, and may run one command. Needs javac
# and jar, which Fiji's bundled JDK carries. "#### <id>" before a check names
# the rulebook entry it tests.

win() { cygpath -m "$1"; }
fiji="$(win "$1")"
report="$2"
exe="$fiji/fiji-windows-x64.exe"
jb="$(ls -d "$fiji"/java/win64/*/bin | head -n 1)"
ijjar="$(ls "$fiji"/jars/ij-*.jar | head -n 1)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
T="$(win "$tmp")"
body=""
npass=0; nfail=0; nskip=0
why=""
ok() { "${@:2}" || why="$why$1; "; }
verdict() { # <id>, after the tests
	if [ -z "$why" ]; then body="${body}PASS	$1"$'\n'; npass=$((npass + 1))
	else body="${body}FAIL	$1	${why%; }"$'\n'; nfail=$((nfail + 1)); fi
	why=""
}
not() { ! "$@"; }
skip() { body="${body}SKIP	$1	$2"$'\n'; nskip=$((nskip + 1)); }

# the menu reader: the Plugins menu's top level, one line an entry
#   <n> S <label>  [<count>: <first items>; ]    a submenu
#   <n> I <label>                                an item
#   <n> -                                        a separator
# "|run=<command>" after the results file also runs that command
cat > "$tmp/menu.ijm" << 'EOF'
arg = getArgument();
cmd = "";
out = arg;
at = indexOf(arg, "|run=");
if (at >= 0) {
	cmd = substring(arg, at + 5);
	out = substring(arg, 0, at);
}
File.saveString("", out);
code = "var r = '';"
	+ " try {"
	+ "  var mb = Packages.ij.Menus.getMenuBar(); var pm = null;"
	+ "  for (var i = 0; i < mb.getMenuCount(); i++) { if (String(mb.getMenu(i).getLabel()) == 'Plugins') pm = mb.getMenu(i); }"
	+ "  for (var j = 0; j < pm.getItemCount(); j++) {"
	+ "   var it = pm.getItem(j); var lab = String(it.getLabel());"
	+ "   if (lab == '-') { r = r + j + ' -\\n'; continue; }"
	+ "   if (it instanceof Packages.java.awt.Menu) {"
	+ "    var kids = ''; for (var k = 0; k < Math.min(it.getItemCount(), 4); k++) kids = kids + String(it.getItem(k).getLabel()) + '; ';"
	+ "    r = r + j + ' S ' + lab + '  [' + it.getItemCount() + ': ' + kids + ']\\n';"
	+ "   } else { r = r + j + ' I ' + lab + '\\n'; }"
	+ "  }"
	+ " } catch (e) { r = r + 'ERROR ' + e + '\\n'; }"
	+ " r;";
r = eval("script", code);
File.append(r, out);
if (cmd != "") {
	run(cmd);
	wait(3000);
}
File.append("END", out);
q = eval("script", "Packages.java.lang.System.exit(0);");
EOF

# the script a menu command runs: which engine, which thread, and whether its
# top-level vars are global to its functions; it writes the file -Dijmtest.out names
cat > "$tmp/probe.js" << 'EOF'
var ProbeGlobal = "set";
var JF = Packages.javax.swing.JFrame;
var engine = (JF.DISPOSE_ON_CLOSE === undefined) ? "Nashorn" : "Rhino";
function ReadsGlobal() { return ProbeGlobal; }
var text = "engine: " + engine
	+ "\nEDT: " + Packages.javax.swing.SwingUtilities.isEventDispatchThread()
	+ "\nreads a top-level var: " + ReadsGlobal() + "\nEND\n";
Packages.ij.IJ.saveString(text, "" + Packages.java.lang.System.getProperty("ijmtest.out"));
EOF
ran="$T/ran.txt"

# an underscore class, for the cases that need one
mkdir -p "$tmp/src" "$tmp/cls"
printf '%s\n' 'public class Example_ implements ij.plugin.PlugIn {' '	public void run(String arg) { }' '}' > "$tmp/src/Example_.java"
"$jb/javac.exe" --release 8 -nowarn -cp "$ijjar" -d "$T/cls" "$T/src/Example_.java" > /dev/null 2>&1

# layout <name>: a plugins folder with the two sorted neighbours and the script
layout() {
	mkdir -p "$tmp/$1/plugins/Example" "$tmp/$1/cfg"
	cp "$fiji"/plugins/StackReg_-*.jar "$fiji"/plugins/TurboReg_-*.jar "$tmp/$1/plugins/"
	cp "$tmp/probe.js" "$tmp/$1/plugins/Example/probe.js"
}
# configjar <name> <jar path under plugins/> <plugins.config line>
configjar() {
	printf '%s\n' "$3" > "$tmp/$1/cfg/plugins.config"
	"$jb/jar.exe" --create --file "$T/$1/plugins/$2" -C "$T/$1/cfg" plugins.config
}
# menu <name> [command]: starts Fiji on the layout; the menu lands in $tmp/<name>.txt
menu() {
	local arg="$T/$1.txt"; [ -n "${2:-}" ] && arg="$arg|run=$2"
	rm -f "$ran"
	timeout 300 "$exe" ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true "-Duser.home=$T/home" "-Dijmtest.out=$ran" --heap=2g \
		--plugins="$T/$1/plugins" --main-class=net.imagej.Main -batch "$T/menu.ijm" "$arg" > /dev/null 2>&1
}
# the sorted part: the entries between the first two separators
sorted() { awk '$2 == "-" { s++; next } s == 1 { print }' "$tmp/$1.txt"; }
at() { sorted "$1" | grep -F -- "$2" | head -n 1 | awk '{ print $1 }'; }
line() { grep -F -- "$2" "$tmp/$1.txt" | head -n 1 | awk '{ print $1 }'; }
before() { [ -n "$1" ] && [ -n "$2" ] && [ "$1" -lt "$2" ]; }
inmenu() { grep -q -F -- "$2" "$tmp/$1.txt"; }
insorted() { sorted "$1" | grep -q -- "$2"; }
ended() { grep -q -x END "$tmp/$1.txt" 2> /dev/null; }
mkdir -p "$tmp/home"

ITEM='Plugins, "Example Item", ij.plugin.Macro_Runner("Example/probe.js")'
SUB='Plugins>Example, "Example Item", ij.plugin.Macro_Runner("Example/probe.js")'

if [ ! -f "$tmp/cls/Example_.class" ] || ! ls "$fiji"/plugins/StackReg_-*.jar > /dev/null 2>&1 || ! ls "$fiji"/plugins/TurboReg_-*.jar > /dev/null 2>&1; then
	skip where-a-plugin-lands-in-the-plugins-menu-depends-on-how-it-is-declared "needs javac, and StackReg_ and TurboReg_ in the installation"
	skip ij-plugin-macro-runner-path-in-plugins-config-runs-a-script-as-a-menu-command "needs javac, and StackReg_ and TurboReg_ in the installation"
else

#### where-a-plugin-lands-in-the-plugins-menu-depends-on-how-it-is-declared
# g: "Plugins," in an underscore-named jar at plugins/: an item, sorted
layout g; configjar g "Example_.jar" "$ITEM"; menu g "Example Item"
ok "the run did not end" ended g
ok "an underscore jar's \"Plugins,\" item is not sorted before StackReg" before "$(at g 'I Example Item')" "$(at g 'StackReg')"
# the classes ImageJ finds by their underscore are sorted: the neighbours themselves
ok "StackReg_ is not in the sorted part" insorted g 'StackReg'
cp "$ran" "$tmp/g.ran" 2> /dev/null
# h: the same jar in plugins/Example/: a submenu named for the folder, holding the item
layout h; configjar h "Example/Example_.jar" "$ITEM"; menu h
ok "the jar in plugins/Example/ is not a sorted submenu Example holding the item" insorted h 'S Example  \[1: Example Item; \]'
# f: an underscore class in an underscore-named jar in plugins/Example/: a submenu, its item the class
layout f; "$jb/jar.exe" --create --file "$T/f/plugins/Example/Example_helpers.jar" -C "$T/cls" .; menu f
ok "an underscore class in plugins/Example/ is not a sorted submenu Example holding \"Example \"" insorted f 'S Example  \[1: Example ; \]'
# d: "Plugins>Example" in a jar with no underscore: a sorted submenu
layout d; configjar d "Example/Example-helpers.jar" "$SUB"; menu d "Example Item"
ok "a \"Plugins>Example\" submenu is not sorted before StackReg" before "$(at d 'S Example ')" "$(at d 'StackReg')"
cp "$ran" "$tmp/d.ran" 2> /dev/null
# b, c: "Plugins," in a jar whose name has no underscore, in a folder or at plugins/: added after the sorted ones
layout b; configjar b "Example/Example-helpers.jar" "$ITEM"; menu b
ok "a no-underscore jar's item in plugins/Example/ is not after TurboReg" before "$(line b 'TurboReg')" "$(line b 'I Example Item')"
layout c; configjar c "Example-helpers.jar" "$ITEM"; menu c
ok "a no-underscore jar's item at plugins/ is not after TurboReg" before "$(line c 'TurboReg')" "$(line c 'I Example Item')"
# e: an underscore class in a jar whose name has none: not found
layout e; "$jb/jar.exe" --create --file "$T/e/plugins/Example/Example-helpers.jar" -C "$T/cls" .; menu e
ok "the run did not end" ended e
ok "an underscore class in a no-underscore jar is in the menu" not inmenu e ' Example '
# a: a script named with an underscore under plugins/: not in the sorted part (under --plugins, not registered)
layout a; printf '%s\n' '// a script under plugins/' > "$tmp/a/plugins/Stub_test_.js"; menu a
ok "a .js under plugins/ is in the sorted part" not insorted a 'Stub test'
verdict where-a-plugin-lands-in-the-plugins-menu-depends-on-how-it-is-declared

#### ij-plugin-macro-runner-path-in-plugins-config-runs-a-script-as-a-menu-command
# the commands run in cases g and d: the script ran, under Nashorn, off the event thread, its top-level var global
for c in g d; do
	ok "case $c: the command did not run the script" grep -q '^END' "$tmp/$c.ran"
	ok "case $c: not Nashorn" grep -q '^engine: Nashorn' "$tmp/$c.ran"
	ok "case $c: on the event thread" grep -q '^EDT: false' "$tmp/$c.ran"
	ok "case $c: a function did not read the top-level var" grep -q '^reads a top-level var: set' "$tmp/$c.ran"
done
verdict ij-plugin-macro-runner-path-in-plugins-config-runs-a-script-as-a-menu-command
fi
rm -f "$ran"

version="$(basename "$ijjar" .jar)"; version="${version#ij-}"
{
	echo "IJM Book of Laws tests"
	echo "ImageJ $version, launcher, $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "## 21 Plugins (launcher)"
	printf '%s' "$body"
	echo
	echo "$npass PASS, $nfail FAIL, $nskip SKIP"
	echo "END"
} > "$report"
