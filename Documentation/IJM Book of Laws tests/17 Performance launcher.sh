#!/usr/bin/env bash
# IJM Book of Laws tests: the entries about running out of memory, which ends the
# run it happens in, so no check inside a run can see it, and which under
# ij.ImageJ -batch does not. run all.sh runs this after its four runs.
#
#   bash "17 Performance launcher.sh" <Fiji folder> <report>
#
# Each case writes a tiny macro and starts the Fiji launcher headless on it,
# or ImageJ's own main class with -batch (runJ), under a small heap, with its
# output to a file; nothing reaches the screen.
# The macro is given a file to write its marks to; a check reads the marks,
# the exit code and the output. "#### <id>" before a check names the rulebook
# entry it tests.

win() { cygpath -m "$1"; }
fiji="$(win "$1")"
report="$2"
exe="$fiji/fiji-windows-x64.exe"
java="$(ls "$fiji"/java/win64/*/bin/java.exe | head -n 1)"
cp="$fiji/jars/*;$fiji/plugins/*"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# H <heap>: the launcher headless, under that heap
H() { echo "$exe ${IJMTEST_JVM:-} -Dimagej.updater.disableAutocheck=true --heap=$1 --headless --console -macro"; }

declare -A code
# run <case> <heap> <macro>: runs the macro with <marks file>|<case folder>
# as its argument, in the case's own folder, and waits for it. Started by
# bash itself, with no timeout between: the launcher keeps a redirect of its
# output only when its parent is bash (15 Headless launcher.sh)
run() {
	local c="$1" d="$tmp/$1"
	mkdir -p "$d"
	printf 'a = split(getArgument(), "|"); m = a[0]; dir = a[1];\n%s\n' "$3" > "$d/case.ijm"
	( cd "$d" && exec $(H "$2") "$(win "$d/case.ijm")" "$(win "$d/marks.txt")|$(win "$d")/" ) > "$d/out.txt" 2>&1
	code[$c]=$?
}
# runJ <case> <heap> <macro>: as run, under ij.ImageJ -batch on Fiji's jars,
# with a home folder of its own, stopped after 120 s
runJ() {
	local c="$1" d="$tmp/$1"
	mkdir -p "$d/home"
	printf 'a = split(getArgument(), "|"); m = a[0]; dir = a[1];
%s
' "$3" > "$d/case.ijm"
	( cd "$d" && exec timeout 120 "$java" -Xmx"$2" "-Duser.home=$(win "$d/home")" "-Dplugins.dir=$fiji" -cp "$cp" ij.ImageJ -batch \
		"$(win "$d/case.ijm")" "$(win "$d/marks.txt")|$(win "$d")/" ) > "$d/out.txt" 2>&1
	code[$c]=$?
}

marked() { grep -q -x -F -- "$2" "$tmp/$1/marks.txt" 2> /dev/null; }
said() { grep -q -F -- "$2" "$tmp/$1/out.txt"; }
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

#### running-out-of-memory-aborts-the-macro-on-the-line-that-ran-out
End='File.append("version " + getVersion(), m);'
# a whole Duplicate of a 200 MB image under a 512 MB heap, which holds three times the image
Dup='setBatchMode(true); newImage("big", "16-bit ramp", 2048, 2048, 1, 24, 1); File.append("made", m); n = nImages; run("Duplicate...", "title=copy duplicate"); File.append("after " + nImages + " of " + n, m);'
# a 400 MB TIFF, written under 2 GB and opened under 512 MB
Make='setBatchMode(true); newImage("big", "16-bit ramp", 2048, 2048, 1, 48, 1); saveAs("Tiff", dir + "big.tif"); File.append("written", m);'
Open='setBatchMode(true); File.append("before", m); n = nImages; open(dir + "../make/big.tif"); File.append("after " + nImages + " of " + n, m);'
# no Ext.isRGB; Ext.getRGBChannelCount is the call
Rgb='setBatchMode(true); newImage("rgb", "RGB ramp", 64, 48, 1); saveAs("Tiff", dir + "rgb.tif"); close("*"); run("Bio-Formats Macro Extensions"); Ext.setId(dir + "rgb.tif"); n = 0; Ext.getRGBChannelCount(n); c = 0; Ext.getSizeC(c); File.append("rgb count " + n + " channels " + c, m); r = 0; Ext.isRGB(r); File.append("isRGB ran", m);'
run end 512m "$End"
run dup 512m "$Dup"
run make 2g "$Make"
run open 512m "$Open"
run rgb 512m "$Rgb"
# ij.ImageJ -batch loads ImageJ alone, not Fiji's context, so the copy fits
# under 512 MB there: 384 MB holds the image and not its copy
runJ dupJ 384m "$Dup"
version="$(sed -n 's/^version //p' "$tmp/end/marks.txt")"
ok "the Duplicate's image was not made" marked dup made
ok "a line after the Duplicate ran: $(grep after "$tmp/dup/marks.txt" 2> /dev/null)" not grep -q "^after" "$tmp/dup/marks.txt"
ok "the Duplicate's Log notice did not reach the output" said dup "<Out of memory>"
ok "the launcher exited ${code[dup]} after the Duplicate, not 0" is "${code[dup]}" 0
ok "the open's file was not written" marked make written
ok "the open's line before did not run" marked open before
ok "a line after the open ran: $(grep after "$tmp/open/marks.txt" 2> /dev/null)" not grep -q "^after" "$tmp/open/marks.txt"
ok "the open's Log notice did not reach the output" said open "<Out of memory>"
ok "Ext.getRGBChannelCount on an ImageJ RGB TIFF: $(grep 'rgb count' "$tmp/rgb/marks.txt" 2> /dev/null)" marked rgb "rgb count 1 channels 3"
ok "a line after Ext.isRGB ran" not marked rgb "isRGB ran"
# under ij.ImageJ -batch the macro runs on the main thread, where Macro.abort() throws nothing: the copy is not made and the macro runs on
ok "ij.ImageJ -batch: the Duplicate's image was not made" marked dupJ made
ok "ij.ImageJ -batch: the line after the Duplicate did not run on without the copy: $(grep after "$tmp/dupJ/marks.txt" 2> /dev/null)" marked dupJ "after 1 of 1"
ok "ij.ImageJ -batch: the Duplicate's Log notice did not reach the output" said dupJ "<Out of memory>"
ok "ij.ImageJ -batch exited ${code[dupJ]} after the Duplicate, not 0" is "${code[dupJ]}" 0
verdict running-out-of-memory-aborts-the-macro-on-the-line-that-ran-out

#### open-on-a-zip-holds-the-inflated-file-beside-the-image-about-twice-the-image-at-the-end-of-the-read
# a 300 MB stack of 500 x 500 16-bit planes, each under half of a 512 MB heap's
# 1 MB regions so none is rounded, written under 2 GB as a TIFF and as a ZIP,
# each opened under 512 MB: by open(), and the ZIP's planes from a fresh stream
ZMake='setBatchMode(true); newImage("z", "16-bit ramp", 500, 500, 1, 600, 1); for (i = 1; i <= 600; i++) { setSlice(i); setPixel(0, 0, i); } saveAs("Tiff", dir + "z.tif"); saveAs("ZIP", dir + "z.zip"); File.append("written", m);'
ZSeen='File.append("opened " + getWidth() + "x" + getHeight() + " n " + nSlices + " bits " + bitDepth(), m); s = ""; for (i = 1; i <= 600; i += 299) { setSlice(i); s = s + " " + getPixel(0, 0) + "/" + getPixel(499, 7); } File.append("pixels" + s, m);'
ZTif='setBatchMode(true); n = nImages; open(dir + "../zmake/z.tif"); File.append("after " + nImages + " of " + n, m); '"$ZSeen"
ZZip='setBatchMode(true); n = nImages; File.append("before", m); open(dir + "../zmake/z.zip"); File.append("after " + nImages + " of " + n, m); '"$ZSeen"
ZPlain="$(cat <<'MACRO'
setBatchMode(true); n = nImages; p = dir + "../zmake/z.zip";
eval("script", "var p = '" + p + "', Z = Java.type('java.util.zip.ZipInputStream'), F = Java.type('java.io.FileInputStream');"
	+ "var z = new Z(new F(p)), e = z.getNextEntry(), TD = Java.type('ij.io.TiffDecoder');"
	+ "var info = new TD(z, e.getName()).getTiffInfo(); z.close();"
	+ "if (info[0].inputStream != null) info[0].inputStream.close();"
	+ "var d = new Z(new F(p)); d.getNextEntry(); info[0].inputStream = d;"
	+ "var O = Java.type('ij.io.Opener'), m = O.class.getDeclaredMethod('openTiff2', Java.type('ij.io.FileInfo[]').class);"
	+ "m.setAccessible(true); var imp = m.invoke(new O(), Java.to([info], 'java.lang.Object[]')); d.close(); imp.show();");
File.append("after " + nImages + " of " + n, m);
MACRO
)$ZSeen"
run zmake 2g "$ZMake"
run ztif 512m "$ZTif"
run zzip 512m "$ZZip"
run zplain 512m "$ZPlain"
zl() { grep "^$2" "$tmp/$1/marks.txt" 2> /dev/null; }
ok "the TIFF and the ZIP were not written" marked zmake written
ok "the TIFF did not open under 512 MB: $(zl ztif after)" marked ztif "after 1 of 0"
ok "the ZIP's line before did not run" marked zzip before
ok "the ZIP opened under 512 MB: $(zl zzip after)" not marked zzip "after 1 of 0"
ok "the ZIP's Log notice did not reach the output" said zzip "<Out of memory>"
ok "the fresh stream did not open the ZIP under 512 MB: $(zl zplain after) $(grep -m1 -i "exception\|error" "$tmp/zplain/out.txt")" marked zplain "after 1 of 0"
ok "the fresh stream's image is not the TIFF's: [$(zl zplain opened) $(zl zplain pixels)] against [$(zl ztif opened) $(zl ztif pixels)]" \
	is "$(zl zplain opened) $(zl zplain pixels)" "$(zl ztif opened) $(zl ztif pixels)"
ok "the TIFF's planes did not read back: $(zl ztif pixels)" is "$(zl ztif pixels)" "pixels 1/65405 300/65405 599/65405"
verdict open-on-a-zip-holds-the-inflated-file-beside-the-image-about-twice-the-image-at-the-end-of-the-read

{
	echo "IJM Book of Laws tests"
	echo "ImageJ $version, launcher, $(date '+%Y-%m-%d %H:%M')"
	echo
	echo "## 17 Performance (launcher)"
	printf '%s' "$body"
	echo
	echo "$npass PASS, $nfail FAIL, $nskip SKIP"
	echo "END"
} > "$report"
