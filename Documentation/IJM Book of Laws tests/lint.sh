#!/usr/bin/env bash
# IJM Book of Laws tests: lint each check as it runs, that is with lib.ijm appended,
# using the rulebook's own IJM lint.awk. Line numbers are the chapter file's.
#
#   bash lint.sh [chapter files...]      (default: every chapter file)
#
# Code inside a string handed to Fails or Runs is not linted: it is meant to
# break the rules.

here="$(cd "$(dirname "$0")" && pwd)"
lint="$here/../IJM lint.awk"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$here"
[ $# -gt 0 ] || set -- [0-9][0-9]*.ijm
status=0
for f in "$@"; do
	gawk -v dir="$tmp" '
		/^\/\/\/\/ / { n++; start[n] = FNR; id[n] = substr($0, 6); file = dir "/" n ".ijm"; next }
		n > 0 { print > (dir "/" n ".ijm") }
		END { for (i = 1; i <= n; i++) print i "\t" start[i] "\t" id[i] > (dir "/index") }
	' "$f"
	[ -f "$tmp/index" ] || continue
	while IFS=$'\t' read -r i at check; do
		cat "$tmp/$i.ijm" "$here/lib.ijm" > "$tmp/check.ijm"
		gawk -f "$lint" "$tmp/check.ijm" | gawk -v f="$f" -v at="$at" -v check="$check" -v len="$(wc -l < "$tmp/$i.ijm")" '
			{
				if (match($0, /^[^:]*:([0-9]+): /, m) && m[1] + 0 <= len) {
					rest = substr($0, RLENGTH + 1)
					print f ":" (m[1] + at) ": [" check "] " rest
				}
			}'
	done < "$tmp/index" | tee -a "$tmp/out"
	rm -f "$tmp"/*.ijm "$tmp/index"
done
[ -s "$tmp/out" ] && status=1
exit $status
