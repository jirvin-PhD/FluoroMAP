# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Leave cells out of FluoroMAP's results, by a rule that was settled with the person before anybody saw the answer.

  python leave_out.py --tables "<results>/_Measurement - Nuclei/_Nuclei Results.csv" [<csv> ...]
                      [--edge "<work>/outlines/Near the edge.csv"] [--below "<readout>=<limit>" ...] [--above "<readout>=<limit>" ...]
                      [--cells "Drug/image 1/3;Drug/image 2/*" --why "dead"]

--tables  the results tables of one experiment. A cell that goes, goes from all of them, and from the Traces, Objects,
          Tracks and Events that lie beside them
--edge    the cells that may be cut off at the image's edge, as the runner listed them for these outlines
--below   cells whose readout lies under the limit, a number or BackgroundWidth, which is the width of the background in
          the cell's own image. When several channels have the readout, name one: "Channel2 Mean_Intensity=12"
--above   the same, over the limit
--cells   cells by name, by the first three columns of a results table. * is every cell of that image. --why says what is
          wrong with them, in a few words that can stand after "cells": "dead", "out of focus"

FluoroMAP's own tables stay as they are. Beside each it writes "_<Name> kept Results.csv", which the apps, draw_curves.py,
draw_tracks.py and make_brief.py take, and "_<Name> left out.csv" with every cell that went, and why.
Prints how many went from each condition, and the means with and without them. Ends with exit code 0 only when nothing is wrong.
"""
import argparse, csv, glob, json, os, re, statistics, sys
sys.dont_write_bytecode = True
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")
NAMED = re.compile(r"(_.+?) ((?:Object |Nucleus |Merged )?(?:Results|Traces|Objects|Tracks|Events))\.csv", re.I)  # _<Name> and what is in it
BESIDE = ("Traces", "Objects", "Tracks", "Events", "Object Traces", "Merged Results")
ID = ("Condition", "Image", "Selection", "Channel", "Measurement", "Object", "Selection_Set")


def natural(s): return [(0, int(t), "") if t.isdigit() else (1, 0, t.lower()) for t in re.findall(r"\d+|\D+", "/".join(s) if isinstance(s, tuple) else s)]
def number(v):
    try: x = float(v)
    except (TypeError, ValueError): return None
    return x if x == x and abs(x) != float("inf") else None
def table(path):
    """The head of a table, and its rows"""
    with open(path, encoding="utf-8-sig", errors="replace", newline="") as f: r = [q for q in csv.reader(f) if q]
    return (r[0], r[1:]) if r else sys.exit("PROBLEM  this table is empty: " + path)
def beyond(folder, one=""):
    """How many values a figure of Measurement processing doesn't show, because they lie beyond the axis it was given. In words, or blank"""
    q = json.load(open(os.path.join(folder, "Settings.json"), encoding="utf-8")).get("plot") or {}; low, high = number(q.get("y_min")), number(q.get("y_max"))
    if q.get("plot_tool", "comparison") != "comparison" or low is None and high is None or not (q.get("plot_dots") or q.get("include_violin") or q.get("plot_type") in ("box", "violin")): return ""
    f = glob.glob(os.path.join(glob.escape(folder), "Replicate Data (*).csv")); got = [x for x in (number(r[-1]) for r in (table(f[0])[1] if f else [])) if x is not None]; n = sum(1 for x in got if low is not None and x < low or high is not None and x > high)
    return "%d of %d %s %s beyond the axis and %s drawn." % (n, len(got), {"": "values", "cell": "cells", "nucleus": "nuclei"}.get(one, one + "s"), "lies" if n == 1 else "lie", "isn't" if n == 1 else "aren't") if n else ""
def save(path, head, rows):
    with open(path, "w", encoding="utf-8", newline="") as f: w = csv.writer(f, lineterminator="\n"); w.writerow(head); w.writerows(rows)
def named(path, word):
    """Where the kept rows of a table go: _Nuclei Results.csv becomes _Nuclei kept Results.csv"""
    d, b = os.path.split(path); m = NAMED.fullmatch(b); return os.path.join(d, "%s %s %s.csv" % (m.group(1), word, m.group(2)) if m else "%s %s.csv" % (os.path.splitext(b)[0], word))
def whole(path):
    """The table that a kept one was made from, or None when the name is not that of a kept table"""
    d, b = os.path.split(path); m = re.fullmatch(r"(_.+?) kept ((?:Object |Nucleus |Merged )?(?:Results|Traces|Objects|Tracks|Events)\.csv)", b); return os.path.join(d, m.group(1) + " " + m.group(2)) if m else None
def listing(path):
    """Where the cells that went are listed, for a table or a kept one"""
    d, b = os.path.split(whole(path) or path); m = NAMED.fullmatch(b); return os.path.join(d, (m.group(1) + (" Nucleus" if m.group(2).startswith("Nucleus") else "") if m else os.path.splitext(b)[0]) + " left out.csv")
def current(path):
    """Whether a kept table still fits the results it was made from: each of its rows is there, letter for letter"""
    full = whole(path)
    if not full or not os.path.isfile(full): return False
    (h, k), (g, f) = table(path), table(full); f = {tuple(q) for q in f}; return h == g and all(tuple(q) in f for q in k)
def short(x): return "-" if x is None else "%d" % x if x == int(x) and abs(x) < 1e6 else "%.3g" % x


def widths(tables):
    """The width of the background of every image, by condition, image without its ending, and channel"""
    out = {}
    for d in dict.fromkeys(os.path.dirname(os.path.dirname(os.path.abspath(t))) for t in tables):
        f = os.path.join(d, "_FluoroMAP Documentation", "Diagnostics", "Field background.csv")
        if not os.path.isfile(f): sys.exit("PROBLEM  BackgroundWidth is read from this file, which is not there: " + f)
        head, rows = table(f); at = {h: i for i, h in enumerate(head)}
        for r in rows:
            w = number(r[at["BackgroundWidth"]])
            if w is not None: out.setdefault((r[at["Condition"]], re.sub(r"\.[^.]*$", "", r[at["Image"]]), r[at["Channel"]]), []).append(w)
    return {k: statistics.median(v) for k, v in out.items()}


def rule(text, over, tables):
    """The cells that a rule on a readout takes: cell -> (why, its value, the limit)"""
    m = re.fullmatch(r"\s*(?:Channel(\d+)\s+)?(\S+?)\s*=\s*(BackgroundWidth|[-+]?[\d.]+(?:[eE][-+]?\d+)?)\s*", text)
    if not m: sys.exit('PROBLEM  a rule reads "<readout>=<limit>", such as "Mean_Intensity=12" or "Channel2 Mean_Intensity=BackgroundWidth", not "%s"' % text)
    ch, name, limit = m.groups(); mine = [(f, h, r) for f, (h, r) in tables.items() if name in h]
    if not mine: sys.exit("PROBLEM  none of these tables has a column %s. They have %s" % (name, ", ".join(dict.fromkeys(c for h, _ in tables.values() for c in h if c not in ID))))
    f, head, rows = mine[0]; at = {h: i for i, h in enumerate(head)}; rows = [r for r in rows if ch in (None, r[at["Channel"]])]; chans = sorted({r[at["Channel"]] for r in rows if number(r[at[name]]) is not None})
    if not rows: sys.exit("PROBLEM  %s was not measured on channel %s" % (name, ch))
    if len(chans) > 1: sys.exit('PROBLEM  %s was measured on channels %s. Say which: "Channel%s %s=%s"' % (name, " and ".join(chans), chans[0], name, limit))
    wide = widths([f]) if limit == "BackgroundWidth" else {}; out, blank = {}, 0; said = "%s%s %s %s" % ("Channel%s " % ch if ch else "", name, "above" if over else "below", "the width of the background" if wide else limit)
    if wide:
        s = NAMED.sub(r"\1 Settings.csv", os.path.basename(f)); s = [q for q in glob.glob(os.path.join(glob.escape(os.path.dirname(f)), "*Settings.csv")) if os.path.basename(q) in (s, s[1:])]
        if s and re.search(r'^"?Subtract field background"?,"?No', open(s[0], encoding="utf-8", errors="replace").read(), re.M): sys.exit("PROBLEM  %s still has the field background in it, so it can't be held against BackgroundWidth. Give a number in gray levels, or measure again with SubtractFieldBackground=1" % name)
    for r in rows:
        key, x = (r[at["Condition"]], r[at["Image"]], r[at["Selection"]]), number(r[at[name]]); to = wide.get((key[0], key[1], r[at["Channel"]])) if wide else float(limit)
        if to is None: sys.exit("PROBLEM  Field background.csv has no width for %s/%s, channel %s" % (key[0], key[1], r[at["Channel"]]))
        if x is None: blank += 1
        elif x > to if over else x < to: out[key] = ("with " + said, short(x), short(to))
    if blank: print("NOTE     %d cells have no value for %s, so this rule can't judge them, and they stay" % (blank, name))
    if wide:
        used = sorted((wide[k], k) for k in {(r[at["Condition"]], r[at["Image"]], r[at["Channel"]]) for r in rows}); lo, hi = used[0], used[-1]
        print("NOTE     the width of the background runs from %s in %s/%s to %s in %s/%s%s" % (short(lo[0]), lo[1][0], lo[1][1], short(hi[0]), hi[1][0], hi[1][1], ". That is no longer one rule for all images: where little empty ground is left, the width is read off dim cells. Agree with the person on a number of gray levels instead" if hi[0] >= 3 * lo[0] and hi[0] - lo[0] > 3 else ""))
    if not out: print("NOTE     no cell has %s" % said)
    return out


def edges(path, results, cells):
    """The cells on the runner's list, once it is sure that the list was made for these outlines"""
    head, rows = table(path); at = {h: i for i, h in enumerate(head)}; f = os.path.join(results, "_FluoroMAP Documentation", "Diagnostics", "Cell positions.csv"); now = {}
    if "Condition" not in at or "Selection" not in at: sys.exit("PROBLEM  this is not the runner's list of cells near the edge: " + path)
    if os.path.isfile(f) and "Width" in at:
        h, q = table(f); to = {k: i for i, k in enumerate(h)}; now = {(r[to["Condition"]], r[to["Selection"]]): [r[to[k]] for k in ("X", "Y", "Width", "Height")] for r in q}
    out = [(r[at["Condition"]], r[at["Image"]], r[at["Selection"]]) for r in rows]
    other = [k for k, r in zip(out, rows) if (now.get((k[0], "Selection %s %s.zip" % (k[2], k[1]))) != [r[at[c]] for c in ("X", "Y", "Width", "Height")] if now else k not in cells)]
    if other: sys.exit("PROBLEM  %d of the %d cells in that list are not the ones in this table, such as %s. Take the list from the work folder of the run that made these outlines, or draw them again with --do pictures and take the list from there" % (len(other), len(out), "/".join(other[0])))
    bare = [k for k in out if k not in cells]  # nothing was measured in them, so they have no row to leave out
    if bare: print("NOTE     %d of the %d cells near the edge have no row in these tables anyway" % (len(bare), len(out)))
    return {k: ("that stop just short of the image's edge, so may be cut off", "", "") for k in out if k in cells}


def chosen(text, why, cells):
    out = {}
    for q in [q for q in text.split(";") if q.strip()]:
        m = re.fullmatch(r"\s*([^/]+)/(.+)/#?(\d+|\*)\s*", q); hit = [k for k in cells if m and k[0] == m.group(1).strip() and k[1] == m.group(2) and m.group(3) in ("*", k[2])]
        if not hit: sys.exit('PROBLEM  no cell in these tables is called "%s". A name is condition/image/number, by the first three columns, or condition/image/* for every cell of an image' % q.strip())
        for k in hit: out[k] = (why or "named by hand", "", "")
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--tables", nargs="+", required=True); p.add_argument("--edge", default=""); p.add_argument("--below", nargs="*", default=[]); p.add_argument("--above", nargs="*", default=[]); p.add_argument("--cells", default=""); p.add_argument("--why", default=""); a = p.parse_args(); ok = True
    files = [os.path.abspath(f) for f in a.tables]; tables, kinds, sets = {}, set(), set()
    for f in files + [a.edge] * bool(a.edge):
        if not os.path.isfile(f): sys.exit("PROBLEM  there is no file " + f)
    for f in files:
        if whole(f): sys.exit("PROBLEM  give FluoroMAP's own table, %s, not the kept one. All rules go into one command, because each run starts from all cells again" % os.path.basename(whole(f)))
        head, rows = table(f)
        if tuple(head[:3]) != ID[:3]: sys.exit("PROBLEM  %s has no row for each cell. Give the Results table that lies beside it: what belongs to its cells goes with them" % os.path.basename(f))
        tables[f] = (head, rows); at = head.index("Selection_Set") if "Selection_Set" in head else -1; mine = {r[at] for r in rows} if at >= 0 else set(); sets |= mine; kinds.add(any(s.startswith("N") for s in mine))
    if len(kinds) > 1: sys.exit("PROBLEM  a Nucleus Results table numbers the nuclei, and the others the outlines, so they can't share a rule. Run this once for each")
    if len(sets - {"", "Unknown"}) > 1: sys.exit("PROBLEM  these tables were measured on different outlines, whose numbers mean different cells. Measure both on the same outlines first")
    if len({os.path.dirname(os.path.dirname(f)) for f in files}) > 1: sys.exit("PROBLEM  these tables are from different experiments. Run this once for each")
    nuclei = True in kinds; what = "nuclei" if nuclei else "cells"; cells = list(dict.fromkeys((r[0], r[1], r[2]) for _, rows in tables.values() for r in rows)); every = set(cells); gone = {}
    if a.edge and nuclei: sys.exit('PROBLEM  the list of --edge names outlines, and this table has a row for each nucleus. For nuclei cut off by their outline there is --above "QC_Touches_Selection_Edge=0"')
    took = ([edges(a.edge, os.path.dirname(os.path.dirname(files[0])), every)] if a.edge else []) + [rule(t, over, tables) for over, all_ in ((False, a.below), (True, a.above)) for t in all_] + ([chosen(a.cells, a.why, cells)] if a.cells else [])
    if not took: sys.exit("PROBLEM  no rule was given. There are --edge, --below, --above and --cells")
    for t in took:
        for k, v in t.items(): gone.setdefault(k, []).append(v)
    # what goes, condition by condition
    conds = sorted({k[0] for k in cells}, key=natural); share = {}
    for c in conds:
        n = [k for k in cells if k[0] == c]; out = [k for k in n if k in gone]; why = {}; share[c] = len(out) / len(n)
        for k in out: why[gone[k][0][0]] = why.get(gone[k][0][0], 0) + 1
        print("KEPT     %s: %d of %d %s%s" % (c, len(n) - len(out), len(n), what, ". Left out: " + ", ".join("%d %s" % (v, w) for w, v in why.items()) if out else "")); bare = [i for i in dict.fromkeys(k[1] for k in n) if all(k in gone for k in n if k[1] == i)]
        if bare: print("NOTE     no %s are left in %s" % (what, ", ".join(c + "/" + i for i in bare)))
    if len(conds) > 1 and max(share.values()) - min(share.values()) > 0.1 and max(share.values()) > 2 * min(share.values()):
        hi, lo = max(share, key=share.get), min(share, key=share.get); print("CHECK    this takes %.0f%% of the %s of %s and %.0f%% of %s. A rule that takes more from one condition can make a difference, or hide one, by itself. Tell the person, and give the result with and without" % (100 * share[hi], what, hi, 100 * share[lo], lo))
    if len(gone) == len(every): sys.exit("PROBLEM  nothing is left. No table was written")
    lines = {"%s Selection %s %s" % (k[0], k[2], k[1]) for k in gone}; wrote = []
    for f, (head, rows) in tables.items():
        for h in [h for h in head if h not in ID][:8]:
            at = head.index(h); chans = sorted({r[3] for r in rows if number(r[at]) is not None}, key=natural) if len(head) > 3 and head[3] == "Channel" else [None]
            for ch in chans:
                both = []
                for c in conds:
                    v = [(number(r[at]), (r[0], r[1], r[2]) in gone) for r in rows if r[0] == c and ch in (None, r[3])]; v = [q for q in v if q[0] is not None]; m = lambda q: statistics.mean(q) if q else None
                    both.append("%s %s (all %s)" % (c, short(m([x for x, g in v if not g])), short(m([x for x, _ in v]))))
                print("MEANS    %s%s: %s" % ("channel %s " % ch if len(chans) > 1 else "", h, ", ".join(both)))
        save(named(f, "kept"), head, [r for r in rows if (r[0], r[1], r[2]) not in gone]); wrote.append(named(f, "kept")); m = NAMED.fullmatch(os.path.basename(f))
        save(listing(f), ["Condition", "Image", "Selection", "Reason", "Value", "Limit"], [list(k) + list(v) for k in sorted(gone, key=natural) for v in gone[k][:1]]); wrote.append(listing(f))
        for b in BESIDE if m and m.group(2).lower() == "results" else ():
            q = os.path.join(os.path.dirname(f), "%s %s.csv" % (m.group(1), b))
            if not os.path.isfile(q): continue
            h, rs = table(q)
            if h[0] == "Label": keep = [r for r in rs if re.sub(r"^Channel\d+ Measurement\d+ ", "", r[0]) not in lines]
            elif tuple(h[:3]) == ID[:3]: keep = [r for r in rs if (r[0], r[1], r[2]) not in gone]
            else: print("PROBLEM  this table names no cells, so nothing was left out of it: " + q); ok = False; continue
            save(named(q, "kept"), h, keep); wrote.append(named(q, "kept"))
    for f in wrote: print("wrote    " + f.replace("\\", "/"))
    print("next     give the kept tables to run_app.py. draw_curves.py and draw_tracks.py take them by themselves, and make_brief.py says in the brief what was left out")
    sys.exit(0 if ok else 1)


if __name__ == "__main__": main()
