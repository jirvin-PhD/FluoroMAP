# IJM Book of Laws tests: which [TESTED] entries of the rulebook have a check.
#
#   gawk -f coverage.awk "../IJM Book of Laws.md" *.ijm *launcher.sh
#
# An entry is a ### heading of the rulebook, or a ## chapter that has no ###
# under it (Loops and control flow). Its tag is the first [...] in its text
# that names TESTED, OBSERVED or ASSUMED, or says the claim was read from the
# class files. An entry is TESTED when that tag names TESTED, and PARTLY
# TESTED when only a later tag does. A check's id, on its "//// " line (in a
# launcher script, "#### "), is the slug of a heading: lower case, each run of
# anything but a-z and 0-9 made one "-".
#
# An entry with no tag at all is ADVICE: a practice, not a claim about ImageJ.
# A tag after an entry's first that names OBSERVED or ASSUMED, or a TESTED
# first tag that also names one, marks an untested part of that entry.
#
# Prints every TESTED or PARTLY TESTED entry with no check, every check whose
# id is no heading, and the counts. Exits 1 when either list is not empty.
# With -v list=1 it first prints every entry: its tag, chapter, id and heading,
# and then every untested part: "PART", its tag, the line, the entry's id.

function slug(s) {
	s = tolower(s)
	gsub(/[^a-z0-9]+/, "-", s)
	gsub(/^-+|-+$/, "", s)
	return s
}

function close_entry() {
	if (cur == "") return
	tag[cur] = first
	if (first == "NONE") tag[cur] = "ADVICE"
	if (first !~ /TESTED/ && later) tag[cur] = "PARTLY " first
	cur = ""
}

function open_entry(title, chapter) {
	cur = slug(title)
	if (!(cur in title_of)) order[++n] = cur
	title_of[cur] = title
	chapter_of[cur] = chapter
	first = "NONE"
	later = 0
}

FNR == 1 { file_no++ }

file_no == 1 && /^## / {
	close_entry()
	chapter = substr($0, 4)
	open_entry(chapter, chapter)
	is_chapter_entry[cur] = 1
	next
}

file_no == 1 && /^### / {
	if (cur != "" && is_chapter_entry[cur]) {
		# a chapter with ### entries is not an entry itself
		delete title_of[cur]
		cur = ""
	}
	close_entry()
	open_entry(substr($0, 5), chapter)
	next
}

file_no == 1 && cur != "" {
	# the rest of a tag left open on the line before can mark a part too
	if (pend && match($0, /^[^[]*\]/) && substr($0, 1, RLENGTH) ~ /OBSERVED|ASSUMED/) add_part(substr($0, 1, RLENGTH))
	pend = 0
	# a tag can run on to the next line: read an unclosed one as closed
	line = $0 "]"
	while (match(line, /\[[^]]*\]/)) {
		t = substr(line, RSTART, RLENGTH)
		line = substr(line, RSTART + RLENGTH)
		if (t !~ /TESTED|OBSERVED|ASSUMED|[Rr]ead (from|in) /) continue
		opening = first == "NONE"
		if (opening) {
			if (t ~ /TESTED/) first = "TESTED"
			else if (t ~ /OBSERVED/) first = "OBSERVED"
			else if (t ~ /ASSUMED/) first = "ASSUMED"
			else first = "READ"
		} else if (t ~ /TESTED/) later = 1
		# an untested part: a later tag, or a TESTED first tag that also names one
		marks = !opening || first == "TESTED"
		if (t ~ /OBSERVED|ASSUMED/ && marks) add_part(t)
		# left open, and no part found in it yet: look at its end on the next line
		else if (line == "" && $0 !~ /\][^[]*$/) pend = marks
	}
	next
}

function add_part(t) {
	parts++
	part[parts] = (t ~ /OBSERVED/ ? "OBSERVED" : "ASSUMED") "\t" FNR "\t" cur
}

file_no == 1 { next }

/^(\/\/\/\/|####) / {
	id = substr($0, 6)
	sub(/ \[.*$/, "", id)
	checked[id]++
	if (!(id in title_of)) unknown[id] = FILENAME
}

END {
	close_entry()
	for (i = 1; i <= n; i++) {
		e = order[i]
		if (!(e in title_of)) continue
		if (tag[e] == "TESTED") { tested++; if (e in checked) tested_done++; else missing[e] = 1 }
		else if (tag[e] ~ /^PARTLY/) { partly++; if (e in checked) partly_done++; else missing[e] = 1 }
	}
	for (i = 1; i <= n; i++) {
		e = order[i]
		if (!(e in title_of)) continue
		if (tag[e] == "OBSERVED" || tag[e] == "ASSUMED" || tag[e] == "READ") untested++
		if (tag[e] == "ADVICE") advice++
	}
	if (list) {
		for (i = 1; i <= n; i++) {
			e = order[i]
			if (e in title_of) print tag[e] "\t" chapter_of[e] "\t" e "\t" title_of[e]
		}
		for (i = 1; i <= parts; i++) print "PART\t" part[i]
	}
	bad = 0
	for (i = 1; i <= n; i++) {
		e = order[i]
		if (e in missing) { print "NO CHECK\t" chapter_of[e] "\t" e; bad = 1 }
	}
	for (id in unknown) { print "NO SUCH HEADING\t" unknown[id] "\t" id; bad = 1 }
	print tested_done + 0 " of " tested + 0 " TESTED entries checked; " partly_done + 0 " of " partly + 0 " PARTLY TESTED"
	print untested + 0 " entries OBSERVED, ASSUMED or read from the class files; " parts + 0 " untested parts; " advice + 0 " ADVICE"
	exit bad
}
