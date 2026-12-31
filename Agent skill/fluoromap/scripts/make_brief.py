# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Draft a brief of a finished analysis: the answer, FluoroMAP's plots, the outlines, and what was measured inside them.

  python make_brief.py --fiji <Fiji folder> --experiment <folder> --plots <folder> [<folder> ...] --work <folder>
                       [--text <text.json>] [--pictures <png> ...] [--name "Puncta"] [--to <folder>] [--browser <program>]

--experiment  the experiment with its finished results in it: the person's own folder, not a work copy
--plots       what scripts/run_app.py --app measurement wrote, one folder for each readout, the main one first
--work        a new folder for the pictures while the brief is made
--text        the words, which are yours to write. Leave it out the first time: this then prints the numbers and writes
              "Brief text to edit.json" to the work folder, with everything filled in that the results know
--pictures    more pictures: Plot.png of the Multi-replicate analysis app, which comes first with its numbers and its test,
              and anything else to show after the plots, such as the curves of draw_curves.py
--name        the name of the brief's folder. The title unless you say otherwise
--to          where that folder goes. "_RESULTS - Brief" in the results folder unless you say otherwise

The brief is one page after another in Brief.pdf, and the same in Brief.html. The pictures are beside them, for slides.
Of each condition it shows the image and the cell that lie closest to the middle, chosen by the numbers and not by eye.
Prints what it found and ends with exit code 0 only when nothing is left to settle.
"""
import argparse, base64, csv, glob, html, json, math, os, re, shutil, statistics, struct, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True
import leave_out, run_app, run_fluoromap, sort_images
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")
OURS = re.compile(r"Brief\.(pdf|html)|Brief text\.json|Pictures")
MOST = 6  # conditions shown in pictures
COUNTED = {"Cell": "cells", "Nucleus": "nuclei"}


def rows(path):
    with open(path, encoding="utf-8-sig", errors="replace", newline="") as f: return list(csv.DictReader(f))


def number(v):
    try: x = float(v)
    except (TypeError, ValueError): return None
    return x if math.isfinite(x) else None


def short(x, whole=False):
    """Three digits that count, and no more. whole: a count, which has no digits after the point"""
    if x is None: return "-"
    if x == 0 or whole and x == int(x): return "%d" % x
    d = max(0, 2 - math.floor(math.log10(abs(x)))); return "%.*f" % (d, x) if abs(x) >= 1e-3 else re.sub(r"e-0*", "e-", "%.2e" % x)


def natural(s): return [int(p) if p.isdigit() else p.lower() for p in re.split(r"(\d+)", s)]


class Plot:
    """One results folder of the Measurement processing app"""
    def __init__(self, folder, results):
        self.folder, self.name = folder, os.path.basename(os.path.abspath(folder)); need = lambda f: f if os.path.isfile(f) else sys.exit("PROBLEM  %s holds no %s. Give the folders that scripts/run_app.py --app measurement wrote" % (folder, os.path.basename(f)))
        self.settings = json.load(open(need(os.path.join(folder, "Settings.json")), encoding="utf-8")); self.summary = rows(need(os.path.join(folder, "Summary.csv")))
        pics = glob.glob(os.path.join(glob.escape(folder), "Plot*.png")); data = glob.glob(os.path.join(glob.escape(folder), "Replicate Data (*).csv"))
        if not pics: sys.exit('PROBLEM  %s holds no Plot.png. Set "format" to "png" under "export" in its settings file and run the app again' % folder)
        if not data: sys.exit("PROBLEM  %s holds no Replicate Data file" % folder + (". It is from the Multi-replicate analysis app: give its Plot.png to --pictures, and to --plots what the Measurement processing app wrote" if os.path.isfile(os.path.join(folder, "Replicate means.csv")) else ""))
        self.png, self.data = pics[0], rows(data[0]); known = ("Group", "Condition", "Experiment_Date", "Replicate", "Image", "CellNumber", "Outlier_Test", "Object")
        self.value = next(k for k in reversed(list(self.data[0])) if k not in known) if self.data else ""; self.readout = self.settings.get("selected_measurement", "")
        g = self.settings.get("groups") or {}; self.groups = {str(k): v for k, v in (g.get("names") or {}).items()} if int(g.get("count") or 1) > 1 else {}
        self.conds = {}  # (group, name shown) -> the folders it stands for
        for raw, c in (self.settings.get("conditions") or {}).items():
            if c.get("plot_include", True): self.conds.setdefault((self.groups.get(str(c.get("group")), "") if self.groups else "", c.get("display_name") or raw), []).append(raw)
        self.home = self.homes()
        self.files = [f for f in glob.glob(os.path.join(glob.escape(results), "_Measurement - *", "*.csv")) if os.path.basename(f) in [s.get("file") for s in self.settings.get("sources") or []]]
        self.nuclei = any(f.endswith("Nucleus Results.csv") for f in self.files)
        if len(self.files) < len(self.settings.get("sources") or []): sys.exit("PROBLEM  %s was made from %s, which is not among the results in this experiment" % (self.name, ", ".join(s.get("file", "?") for s in self.settings["sources"])))
        self.used = [u for u in dict.fromkeys([self.readout] + [str(m.get(k) or "") for m in self.settings.get("math_operations") or [] if m.get("within") == "Measurements" for k in ("operand1", "operand2")]) if u]
        self.channels = sorted({int(n) for u in self.used for n in re.findall(r"(?:^|_with_)Channel(\d+)", u)})
        self.table = {f: rows(f) for f in self.files}; got = [number(r[self.value]) for r in self.data if number(r[self.value]) is not None]; self.whole = bool(got) and all(x == int(x) for x in got)
        if not self.channels: self.channels = sorted({int(r["Channel"]) for t in self.table.values() for r in t if (r.get("Channel") or "").isdigit()})[:2]

    def homes(self):
        """The folder that each row of the figure's table is from, which only its Source data still says. Days shown as one condition can hold images of the same name"""
        f = os.path.join(self.folder, "Source data.csv"); had, out = {}, []
        for r in rows(f) if os.path.isfile(f) else []: had.setdefault((r.get("Image"), r.get("CellNumber")), []).append((r.get("Condition"), number(r.get(self.readout))))
        for r in self.data:
            raws = self.conds.get((r["Group"] if self.groups else "", r["Condition"]), []); mine = had.get((r["Image"], r["CellNumber"]), []); x = number(r[self.value]); can = [q for q in mine if q[0] in raws]
            q = next((q for q in can if q[1] is not None and x is not None and abs(q[1] - x) <= 1e-6 * max(1, abs(x))), can[0] if can else None)
            if q: mine.remove(q)
            out.append(q[0] if q else raws[0] if raws else "")
        return out

    def values(self, cond):
        """Every cell of a condition that has a value: (image, number, folder) -> value"""
        return {(r["Image"], r["CellNumber"], h): number(r[self.value]) for r, h in zip(self.data, self.home) if r["Condition"] == cond[1] and (not self.groups or r["Group"] == cond[0]) and number(r[self.value]) is not None}

    def stale(self):
        """Whether the plot was made from the numbers that are in the experiment now"""
        f = os.path.join(self.folder, "Source data.csv"); src = rows(f) if os.path.isfile(f) else []; m = re.match(r"(?:Channel(\d+) )?(.+)$", self.readout); now = {}
        for t in self.table.values():
            for r in t:
                if m.group(2) in r and (not m.group(1) or r.get("Channel") == m.group(1)): now[(r["Condition"], r["Image"], r["Selection"])] = number(r[m.group(2)])
        pairs = [(number(r.get(self.readout)), now[k]) for r in src for k in [(r.get("Condition"), r.get("Image"), r.get("CellNumber"))] if k in now and self.readout in r]
        off = [1 for x, y in pairs if (x is None) != (y is None) or x is not None and abs(x - y) > 1e-4 * max(1e-9, abs(x), abs(y)) + 1e-6]
        return bool(src) and self.readout in src[0] and bool(now) and (len(pairs) < len(src) or bool(off)) or any(leave_out.whole(f) and not leave_out.current(f) for f in self.files)

    def lost(self):
        """Cells that were measured and have no value in the plot"""
        shown = {raw for raws in self.conds.values() for raw in raws}; measured = {(r["Condition"], r["Image"], r["Selection"]) for t in list(self.table.values())[:1] for r in t if r["Condition"] in shown}; out = os.path.join(self.folder, "Outliers.csv")
        cut = len(rows(out)) if os.path.isfile(out) else 0; return len(measured) - sum(len(self.values(c)) for c in self.conds) - cut, cut


class Picture:
    """A picture given beside the plots. The one of the Multi-replicate analysis app lies with its numbers and its tests"""
    def __init__(self, png):
        self.png, self.folder = png, os.path.dirname(os.path.abspath(png)); self.app = os.path.basename(png).startswith("Plot") and os.path.isfile(os.path.join(self.folder, "Replicate means.csv")); get = lambda f: rows(os.path.join(self.folder, f)) if self.app and os.path.isfile(os.path.join(self.folder, f)) else []
        self.name = os.path.basename(self.folder) if self.app else os.path.splitext(os.path.basename(png))[0]; self.means, self.summary, self.tests = get("Replicate means.csv"), get("Summary.csv"), get("Test results.csv")
        f = os.path.join(self.folder, "Settings.json"); self.settings = json.load(open(f, encoding="utf-8")) if self.app and os.path.isfile(f) else {}; self.value = (self.settings.get("plot") or {}).get("y_axis_title") or self.name; self.groups = len({r["Group"] for r in self.summary}) > 1
        d = open(png, "rb").read(4096); i = d.find(b"pHYs"); self.width = 1000 * struct.unpack(">I", d[16:20])[0] / struct.unpack(">I", d[i + 4:i + 8])[0] if d[1:4] == b"PNG" and i > 0 and d[i + 12] == 1 and any(d[i + 4:i + 8]) else None  # in mm, as large as it was drawn

    def label(self, r, n=""): return (r["Group" + n] + ", " if self.groups else "") + r["Condition" + n]

    def each(self, r):
        """The mean of every replicate, for one row of the summary"""
        return [x for q in self.means if q["Condition"] == r["Condition"] and q["Group"] == r["Group"] for x in [number(q["Mean"])] if x is not None]

    def tested(self):
        """What was compared, the p-value to report, which is the corrected one, and how it was tested"""
        out = []
        for r in self.tests:
            p, fix = number(r.get("P_Value_Corrected")), r.get("P_Value_Correction") or "None"; n = "%s replicates" % r["Replicates_1"] if r["Replicates_1"] == r["Replicates_2"] else "%s and %s replicates" % (r["Replicates_1"], r["Replicates_2"])
            out.append(("%s and %s" % (self.label(r, "_1"), self.label(r, "_2")), p, "%s, %s%s" % (r["Test"], n, "" if fix == "None" else ", corrected by " + fix) + (". " + r["Note"] if r.get("Note") else "")))
        return out

    def explain(self):
        """What the marks of the figure stand for"""
        if not self.app: return ""
        q = self.settings.get("plot") or {}; on = lambda k, d=True: q.get(k, d) is True; kind = q.get("plot_type", "superplot")
        out = [{"bar": "bars are the mean of the replicates", "box": "the box holds the middle half of the cells and its line is their median"}.get(kind, "")] + ["each small dot is one cell"] * on("include_beeswarm") + ["the shape is wide where many cells lie"] * (kind == "violin" or on("include_violin"))
        if on("dots"): out.append("each large dot is the mean of one replicate" + (", and a line joins those of one replicate" if on("replicate_lines", False) else ""))
        if on("errorbars"): out.append("error bars are the standard error of the replicates (SEM)" if kind == "bar" else "the line across is the mean of the replicates with its standard error (SEM)")
        text = ", ".join(o for o in out if o); return text[:1].upper() + text[1:] + ". Mean and SD are those of the replicates."

    def others(self, plots):
        """The figures given with it that hold other values than the file of the same name that it was made from"""
        had = {re.sub(r"^Replicate \d+ - ", "", os.path.basename(f)): f for f in glob.glob(os.path.join(glob.escape(self.folder), "Source data", "*.csv"))} if self.app else {}; read = lambda f: open(f, "rb").read(); out = []
        for n, f in had.items():
            now = [(p, q) for p in plots for q in [os.path.join(p.folder, n)] if os.path.isfile(q) and p.value == list(rows(f)[0])[-1]]
            if now and all(read(q) != read(f) for p, q in now): out.append((n, now[0][0].name))
        return out


def ordered(p):
    """The conditions in the order of the figure"""
    s = p.settings; names, groups = s.get("condition_order") or [], [g for g in (s.get("group_order") or [])] if isinstance(s.get("group_order"), list) else []
    c = lambda q: names.index(q[1]) if q[1] in names else len(names); g = lambda q: groups.index(q[0]) if q[0] in groups else len(groups)
    by_condition = (s.get("plot") or {}).get("plot_order_mode", "conditions") == "conditions" and p.groups
    return sorted(p.conds, key=(lambda q: (c(q), q[1], g(q), q[0])) if by_condition else (lambda q: (g(q), q[0], c(q), q[1])))


def label(c): return (c[0] + ", " if c[0] else "") + c[1]


def by_image(v):
    """A condition's values, image by image, in the order of the images' names"""
    out = {}
    for k in sorted(v, key=lambda k: (natural(k[2]), natural(k[0]))): out.setdefault((k[2], k[0]), []).append(v[k])
    return out


def folders(plots, c):
    """The folders that a condition stands for in all the figures"""
    return list(dict.fromkeys(r for p in plots for r in p.conds.get(c, [])))


def sizes(results):
    """How large each outline is: the area of the box around it, by condition, image and number"""
    f = os.path.join(results, "_FluoroMAP Documentation", "Diagnostics", "Cell positions.csv"); out = {}
    for r in list(csv.reader(open(f, encoding="utf-8", errors="replace", newline="")))[1:] if os.path.isfile(f) else []:
        m = re.match(r"Selection (\d+) (.*)\.zip$", r[2]) if len(r) > 6 else None
        if m and number(r[5]) and number(r[6]): out[(r[0], m.group(2), m.group(1))] = float(r[5]) * float(r[6])
    return out


def middle(plots, cond, large):
    """The cell that lies closest to the middle of its condition in every readout shown, and in size, from the image that does. The middle is the median, and of a count the mean, for many counts have a median of 0"""
    alike = [p for p in plots if p.nuclei == plots[0].nuclei and cond in p.conds]; sets = [p.values(cond) for p in alike if set(p.conds[cond]) & set(alike[0].conds[cond])]; both = set(sets[0]).intersection(*sets[1:]) if sets else set()
    if not both: return None
    rank, aim = [], []
    for s in sets:
        v = sorted(s[k] for k in both); n = len(v); rank.append({k: (sum(x < s[k] for x in v) + sum(x == s[k] for x in v) / 2) / n for k in both} if n < 3000 else {k: (v.index(s[k]) + 0.5) / n for k in both})
        aim.append(rank[-1][min(both, key=lambda k: (abs(s[k] - statistics.mean(v)), s[k]))] if all(x == int(x) for x in v) else 0.5)
    off = lambda k: sum(abs(r[k] - m) for r, m in zip(rank, aim)); by = {}
    for k in both: by.setdefault((k[2], k[0]), []).append(k)
    most = max(len(v) for v in by.values()); few = max(3, statistics.median(len(v) for v in by.values()) / 3); fair = {i: v for i, v in by.items() if len(v) >= min(few, most)}  # an image with a handful of cells says little about the others
    image = min(fair, key=lambda i: (round(sum(abs(statistics.mean(r[k] for k in fair[i]) - 0.5) for r in rank), 9), natural("/".join(i))))
    size = lambda k: large.get((k[2].replace(",", "_"), k[0].replace(",", "_"), k[1])); usual = [size(k) for k in both if size(k)] if not plots[0].nuclei else []
    best = min(off(k) for k in fair[image]); near = [k for k in fair[image] if off(k) <= best + 0.04 * len(rank)]  # several lie about as close, such as all cells with the same count
    return min(near, key=lambda k: (abs(math.log(size(k) / statistics.median(usual))) if usual and size(k) else 0, off(k), natural(k[1])))


def called(mask):
    """A mask's folder in words"""
    n = re.sub(r"_Mask(_Channel\d+)?$", "", mask); return {"Puncta": "puncta", "Mitochondrial": "mitochondria", "Nellie_Mitochondrial": "mitochondria", "Nuclear": "nuclei", "Many_Nuclei": "nuclei"}.get(n, n.replace("_", " "))


def from_file(p, f):
    """The readouts of a figure that this results file holds. The app puts the file's name in front of one that two files share"""
    have = set(p.table[f][0]) if p.table[f] else set(); name = re.sub(r"^_| Results\.csv$", "", os.path.basename(f)); bare = lambda u: re.sub(r"^Channel\d+ ", "", u)
    return [u for u in p.used if bare(u) in have or bare(u).startswith(name + "_") and bare(u)[len(name) + 1:] in have]


def layers(plots, results):
    """What to show of each measurement: its channels, and the masks of what it found, or was measured in"""
    out = []; every = {os.path.basename(d): d for d in glob.glob(os.path.join(glob.escape(results), "_Measurement - *", "Masks", "*")) if os.path.isdir(d)}
    for p in plots:
        for f in [f for f in p.files if from_file(p, f)] or p.files:
            d = os.path.dirname(f); said = glob.glob(os.path.join(glob.escape(d), "*Settings.csv")); stain = re.search(r'^"?Nuclear channel"?,"?Channel (\d+)', open(said[0], encoding="utf-8", errors="replace").read(), re.M) if said else None; own = [q for q in glob.glob(os.path.join(glob.escape(d), "Masks", "*")) if os.path.isdir(q)]; inside = next((q for n, q in every.items() if d.endswith("-" + n)), None)
            mask = (own or [inside or ""])[0].replace("\\", "/"); ch = p.channels if len(p.files) == 1 else sorted({int(r["Channel"]) for r in p.table[f] if (r.get("Channel") or "").isdigit()})[:2]
            if stain and not any(re.search("Intens|Density", u) for u in from_file(p, f)): ch = [int(stain.group(1))]  # the size and shape of nuclei are read off their own stain
            key = (tuple(ch), mask); old = next((q for q in out if q["key"] == key), None)
            if old: old["plots"].append(p.name)
            else: out.append({"key": key, "channels": ch, "mask": mask, "finds": called(os.path.basename(mask)) if mask else "", "within": bool(mask) and not own, "plots": [p.name], "event": next((int(float(r["Excitation_Frame"])) for r in p.table[f] if number(r.get("Excitation_Frame"))), 0), "pulse": "activation" if any(number(r.get("Decay_Model")) for r in p.table[f]) else "bleach"})
    return out


def draw(a, results, plan):
    """The runner draws the pictures, once for each choice of cells"""
    work = os.path.join(os.path.abspath(a.work), "pictures"); note = os.path.join(work, "plan.txt"); text = "\n".join("\t".join(l) for l in plan) + "\n"; made = os.path.join(work, "run", "brief", "pictures.txt")
    if not (os.path.isfile(made) and os.path.isfile(note) and open(note, encoding="utf-8").read() == text):
        shutil.rmtree(os.path.join(work, "run", "brief"), ignore_errors=True); os.makedirs(work, exist_ok=True); open(note, "w", encoding="utf-8", newline="\n").write(text)
        q = subprocess.run([sys.executable, "-B", os.path.join(HERE, "run_fluoromap.py"), "--fiji", a.fiji, "--experiment", a.experiment, "--settings", os.path.join(results, "_FluoroMAP Documentation"), "--work", os.path.join(work, "run"), "--do", "pictures", "--brief", note, "--minutes", str(a.minutes)], capture_output=True, encoding="utf-8", errors="replace")
        said = [l for l in (q.stdout + q.stderr).splitlines() if l.startswith(("PROBLEM", "END failed")) or q.returncode and l.strip()]
        if said: print("\n".join(said))
        if not os.path.isfile(made): sys.exit("The pictures could not be drawn")
    out = []
    for l in open(made, encoding="utf-8").read().splitlines():
        q = l.split("\t"); out.append(dict(zip(("id", "kind", "layer", "channel", "plane", "frame", "file", "lined", "count", "planes", "frames", "boxed", "part", "gap"), q)))
    return os.path.join(work, "run", "brief"), out


def when(frame, gap, last, event=0, pulse=""):
    """A frame's time in words, or its number when the images don't say. Around a bleach, counted from the first frame after it"""
    unit, by = ("h", 3600) if (last - 1) * gap >= 7200 else ("min", 60) if (last - 1) * gap >= 600 else ("s", 1); at = lambda f: "%s %s" % (("%.3g" % (f * gap / by)), unit)
    if event: return "before the " + pulse if frame <= event else "first frame after the " + pulse if frame == event + 1 else at(frame - event - 1) + " later" if gap > 0 else "frame %d" % frame
    return at(frame - 1) if gap > 0 else "frame %d" % frame


def explain(p, one):
    """What the marks of a figure stand for"""
    q = p.settings.get("plot") or {}; tool, kind = q.get("plot_tool", "comparison"), q.get("plot_type", "bar")
    if tool == "distribution": return "How the values spread in each condition."
    if tool == "scatter": return "Each dot is one %s, by two of its readouts." % one
    out = [{"bar": "Bars are the mean", "box": "The box holds the middle half of the values and its line is the median", "violin": "Wide parts hold many values"}.get(kind, "")]
    if q.get("plot_dots"): out.append("each dot is one " + one)
    if q.get("plot_errorbars", True): out.append("error bars are the standard error of the mean (SEM)" if kind == "bar" else "the short line with bars is the mean and its standard error (SEM)" if kind == "box" else "the line across is the mean with its standard error (SEM)")
    return ", ".join(o for o in out if o) + "."


def left_out(results, plots, shown):
    """What FluoroMAP and the app left out by themselves, in words"""
    out = []; f = os.path.join(results, "_Segmentation record.txt"); said = open(f, encoding="utf-8", errors="replace").read() if os.path.isfile(f) else ""
    for n, what in ((r"(\d+) objects? at the image edge excluded", "at the edge of the image, so cut off"), (r"(\d+) objects? with no nucleus removed", "without a nucleus"), (r"(\d+) objects? with more than one nucleus removed", "with more than one nucleus")):
        m = re.findall(n, said)
        if m and int(m[-1]): out.append("%s outlined %s %s" % (m[-1], "object" if m[-1] == "1" else "objects", what))
    for f in glob.glob(os.path.join(glob.escape(results), "_FluoroMAP Documentation", "Diagnostics", "Skipped images - *.csv")):
        n = [l for l in open(f, encoding="utf-8", errors="replace").read().splitlines()[1:] if l.strip() and not (",Image list," in l and not holds(os.path.join(os.path.dirname(results), l.split(",")[0])))]
        if n: out.append("%d %s: %s" % (len(n), "image" if len(n) == 1 else "images", "; ".join(" ".join(x for x in l.split(",") if x) for l in n[:4]) + (" and more" if len(n) > 4 else "")))
    for f in dict.fromkeys(leave_out.listing(f) for p in plots for f in p.files if leave_out.whole(f)):  # by the rules of leave_out.py
        by = {}; what = "nuclei" if f.endswith("Nucleus left out.csv") else "cells"
        for r in rows(f) if os.path.isfile(f) else []: by.setdefault(r["Reason"], []).append(r["Condition"])
        out += [q for why, c in by.items() for q in ["%d %s %s (%s)" % (len(c), what if len(c) > 1 else {"cells": "cell", "nuclei": "nucleus"}[what], why, ", ".join("%s %d" % (k, c.count(k)) for k in sorted(set(c), key=natural)))] if q not in out]
    for p in plots:
        gone, cut = p.lost()
        if gone > 0: out.append("%d %s that got no value for %s" % (gone, "cell" if gone == 1 else "cells", p.value))
        if cut: out.append("%d %s as extreme values of %s, by the %s fence" % (cut, "cell" if cut == 1 else "cells", p.value, p.settings["outlier_test"]["fence"]))
        off = [r for r in p.settings.get("conditions") or {} if not any(r in raws for q in plots for raws in q.conds.values())]
        if off and p is plots[0]: out.append("the conditions " + ", ".join(off) + ", which are not in the plots")
    return out


def holds(folder):
    """Whether a folder has an image in it"""
    return os.path.isdir(folder) and any(sort_images.ending(f) in sort_images.IMAGE for f in os.listdir(folder))


def cites(results):
    out = []
    for f in [os.path.join(results, "_Segmentation record.txt"), os.path.join(results, "_Measurement record.txt")] + glob.glob(os.path.join(glob.escape(results), "_Measurement - *", "*Settings.csv")):
        for l in open(f, encoding="utf-8", errors="replace").read().splitlines() if os.path.isfile(f) else []:
            m = re.match(r'\s*"?Cite:?"?[:,]?\s*"?(.+?)"?\s*$', l)
            if m and m.group(1) not in out: out.append(m.group(1))
    return out


P_VALUE = re.compile(r"\bp(?:[ -]?values?)?\s*(=|<|>|\u2264|\u2265|\u2248|~|:|\bof\b|\bis\b|\bwas\b)\s*(\d+(?:\.\d+)?(?:e[-+]?\d+)?)", re.I)


def written(words):
    """The words as one text, with 4 \u00d7 10\u207b\u2075 as 4e-5"""
    return re.sub(r"\s*[x\u00d7\u00b7]\s*10\s*\^?\s*([-\u2212\u207b]?)\s*([\d\u2070\u00b9\u00b2\u00b3\u2074-\u2079]+)", lambda m: "e%s%d" % ("-" if m.group(1) else "", int(m.group(2).translate(str.maketrans("\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079", "0123456789")))), " ".join(words))


def untested(words, pictures):
    """The p-values in the words that no test gave"""
    got = [p for q in pictures for _, p, _ in q.tested() if p is not None]; out = []
    for m in P_VALUE.finditer(written(words)):
        x = float(m.group(2)); base, _, power = m.group(2).lower().partition("e"); half = 0.5 * 10 ** (int(power or 0) - len(base.partition(".")[2])) * (1 + 1e-9)
        if not any(p < x if m.group(1) in "<\u2264" else p > x if m.group(1) in ">\u2265" else abs(p - x) <= half for p in got): out.append(m.group())
    return out


def unknown(words, plots, pictures=()):
    """Numbers in the words that are in none of the tables, nor a ratio or a share of two of their numbers"""
    have, text, doses = [], P_VALUE.sub(" ", written(words)), set()
    for p in plots:
        for c in p.conds:
            v = p.values(c); img = by_image(v)
            if v: have += [[statistics.mean(v.values()), statistics.median(v.values()), len(v), len(img), min(map(statistics.mean, img.values())), max(map(statistics.mean, img.values()))]]
            for r in p.summary:
                if r["Condition"] == c[1]: have[-1:] = [have[-1] + [number(r.get("SD")) or 0]] if v else []
        text = text.replace(p.value, " "); doses |= {float(n) for c in p.conds for n in re.findall(r"\d+(?:\.\d+)?", label(c))}
    flat = [x for h in have for x in h] + [0.05, 0.01, 0.001] * any(q.tests for q in pictures); mids = [x for h in have for x in h[:2]] + [x for q in pictures for r in q.summary for x in [number(r["Mean"])] + q.each(r) if x is not None]; total = [sum(h[2] for h in have), sum(h[3] for h in have)] if have else []
    flat += total + [x * 100 for x in flat] + [a / b for a in mids for b in mids if b] + [100 * a / b for a in mids for b in mids if b] + [100 * (a / b - 1) for a in mids for b in mids if b] + [a - b for a in mids for b in mids]
    for d in {q.folder for q in pictures}:
        for f in glob.glob(os.path.join(glob.escape(d), "*.csv")): flat += [y for r in rows(f)[:5000] for q in r.values() for y in [number(q)] if y is not None]
    out = []
    for m in re.finditer(r"(?<![\w.])\d+(?:\.\d+)?(?:[eE][-+]?\d+)?(?![\w]*\d)", text):
        x = float(m.group()); base, _, power = m.group().lower().partition("e"); d = len(base.partition(".")[2]) - int(power or 0)
        if x in doses or x in (0, 1, 2, 3) and d == 0 or any(abs(abs(y) - x) <= 0.5 * 10 ** -d + 1e-9 for y in flat): continue
        out.append(m.group())
    return out


STYLE = """
@page { size: 210mm 279mm; margin: 12mm 14mm 13mm; @bottom-right { content: counter(page) " of " counter(pages); font: 7.5pt "Segoe UI", "Helvetica Neue", Arial, sans-serif; color: #666 } }
* { box-sizing: border-box } html { background: #fff }
body { font: 9.6pt/1.4 "Segoe UI", "Helvetica Neue", Arial, sans-serif; color: #1a1a1a; margin: 0 auto; max-width: 182mm; -webkit-print-color-adjust: exact; print-color-adjust: exact }
@media screen { body { padding: 10mm 0 } }
h1 { font-size: 18pt; line-height: 1.2; margin: 0.6mm 0 1.6mm; font-weight: 650 } h2 { font-size: 11.5pt; margin: 4.6mm 0 1.4mm; padding-top: 1.6mm; border-top: 0.35mm solid #cfcfcf; font-weight: 650; break-after: avoid }
p { margin: 0 0 1.4mm } .status { color: #555; font-size: 8.4pt; margin: 0 } .question { color: #444; font-size: 10.5pt; margin-bottom: 2mm } .keep { break-inside: avoid }
.answer { border-left: 1.1mm solid #1f6f8b; background: #eef5f7; padding: 2.4mm 3.6mm; font-size: 11pt; margin: 0 0 2mm; white-space: pre-line } .warn { border-left: 1.1mm solid #b3541e; background: #fbf1ea; padding: 1.6mm 3.6mm; margin: 0 0 2mm }
.plot { display: grid; column-gap: 5mm; row-gap: 1.5mm; align-items: center; break-inside: avoid; margin-bottom: 3mm } .plot img { width: 100%; display: block } .more { break-inside: avoid; margin-bottom: 3mm } .more img { max-width: 100%; max-height: 95mm; object-fit: contain; object-position: left top; display: block }
table { border-collapse: collapse; width: 100%; font-size: 8.2pt; line-height: 1.3; font-variant-numeric: tabular-nums } th { text-align: right; font-weight: 600; border-bottom: 0.3mm solid #888; padding: 0.5mm 0 0.5mm 1.6mm; vertical-align: bottom } td { text-align: right; padding: 0.6mm 0 0.6mm 1.6mm; border-bottom: 0.15mm solid #dedede; white-space: nowrap } td:last-child { white-space: normal } th:first-child, td:first-child { text-align: left; padding-left: 0; white-space: normal } tr.group td { font-weight: 600; border-bottom: 0; padding-top: 1.4mm }
.cap { color: #444; font-size: 8.3pt; line-height: 1.36; margin: 1.2mm 0 0 } .grid { display: grid; gap: 1.6mm 2.4mm; justify-content: start; align-items: start; break-inside: avoid; margin-bottom: 1.4mm } .grid img { width: 100%; max-height: 90mm; object-fit: contain; object-position: left top; display: block } .grid .t { font-size: 8.4pt; font-weight: 600; align-self: end; line-height: 1.25; overflow-wrap: anywhere } .grid .r { font-size: 8pt; color: #444 }
.side { display: grid; grid-template-columns: auto 1fr; column-gap: 5mm; align-items: start } .side .cap { margin-top: 4.6mm }
ul { margin: 0 0 1.4mm; padding-left: 4.5mm } li { margin-bottom: 0.6mm } .small { font-size: 8.3pt; color: #444; overflow-wrap: anywhere } .y { color: #8a7400; font-weight: 600 } .m { color: #b000b0; font-weight: 600 } .b { color: #2f49c9; font-weight: 600 }
"""


def page(t, plots, conds, shown, cells, lays, folder, pics, extra, results, a, counted, scale=1.0):
    """The brief as a page. scale: how large the pictures are, against their usual size"""
    mm = lambda v: "%.1fmm" % (v * scale)
    e = lambda q: html.escape(str(q)); u = lambda q: e(re.sub(r"(?<![A-Za-z])um([23]?)(?![A-Za-z0-9])", lambda m: "\u00b5m" + {"2": "\u00b2", "3": "\u00b3"}.get(m.group(1), ""), re.sub(r"\b([pn]) ?([=<>\u2264\u2265]) ?(?=\d)", "\\1\u00a0\\2\u00a0", str(q)))); src = lambda f: "data:image/%s;base64,%s" % ("png" if f.lower().endswith("png") else "jpeg", base64.b64encode(open(f, "rb").read()).decode("ascii")); out = []; w = out.append
    pic = lambda f, says: '<div><img src="%s" alt="%s"></div>' % (src(os.path.join(folder, f)), e(says)); one = {"cells": "cell", "nuclei": "nucleus"}.get(counted, counted[:-1] if counted.endswith("s") else counted); listed = lambda v: v if isinstance(v, list) else [v] if v else []; bullets = lambda v: "<ul>%s</ul>" % "".join("<li>%s</li>" % u(x) for x in v)
    f = os.path.join(results, "_Measurement record.txt"); m = re.search(r"Analyzed with (FluoroMAP v?\S+)", open(f, encoding="utf-8", errors="replace").read()) if os.path.isfile(f) else None; made = (m.group(1) if m else "FluoroMAP").replace(" v", " ")
    place = lambda c: (cells[c][4] + "/" if len(folders(plots, c)) > 1 else "") + cells[c][0]; date = sorted({p.settings.get("experiment_date") for p in plots if p.settings.get("experiment_date")}); n = len(shown); hand = [label(c) for c in shown if cells[c][2]]
    w('<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>%s</title><style>%s</style></head><body>' % (e(t["title"]), STYLE))
    w('<p class="status">%s</p><h1>%s</h1><p class="question">%s</p><div class="answer">%s</div>' % (e(" | ".join(x for x in (t.get("status") or "", "Experiment of " + ", ".join(date) if date else "", "Written by an AI agent. The outlines, measurements and plots are %s's own." % made) if x)), u(t["title"]), u(t["question"]), u(t["answer"])))
    w('<p class="small">Approved by %s</p>' % u(re.sub(r"^\s*approved by:?\s*", "", t["approved"], flags=re.I)) if (t.get("approved") or "").strip() else '<p class="warn">Nobody has approved the outlines yet%s. Look at them below before you use the numbers.</p>' % (", nor what was found in them" if any(y["mask"] and not y["within"] for y in lays) else ""))
    w("<h2>Result</h2>"); captions = t.get("captions") or {}; beside = lambda size, f, says: '<div class="plot" style="grid-template-columns: %s"><img src="%s" alt="%s"%s><div>' % ("%.1fmm 1fr" % size if size <= 100 else "100%", src(f), e(says), "" if size <= 100 else ' style="width: %.1fmm"' % min(size, 182))
    for q in [q for q in extra if q.app]:  # the replicates come first, for only they can be tested
        w(beside(q.width or 139.7, q.png, q.value) + "<table><tr><th></th><th>Replicates</th><th>Mean</th><th>SD</th><th>Each replicate</th></tr>")
        for r in q.summary: w("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (e(q.label(r)), e(r["n"]), short(number(r["Mean"])), short(number(r["SD"])), ", ".join(map(short, q.each(r)[:8])) + (", ..." if len(q.each(r)) > 8 else "")))
        w('</table><p class="cap"><b>%s.</b> %s</p>%s</div></div>' % (u(q.value), u(captions.get(q.name) or q.explain()), '<p class="cap">%s</p>' % "<br>".join("%s: <b>%s</b>, %s" % (e(a), "no p-value" if p is None else "p\u00a0=\u00a0" + short(p), e(how)) for a, p, how in q.tested()) if q.tests else ""))
    for p in plots:
        w(beside(float((p.settings.get("export") or {}).get("width") or 5.5) * 25.4, p.png, p.value))  # as large as the app was asked to draw it, so its text is as large as it was meant to be
        w("<table><tr><th></th><th>Images</th><th>%s</th><th>Mean</th><th>SD</th><th>Median</th><th>Image means</th></tr>" % e(counted.capitalize())); group = None
        for c in [c for c in conds if c in p.conds]:
            if p.groups and c[0] != group and (p.settings.get("plot") or {}).get("plot_order_mode", "conditions") != "conditions": group = c[0]; w('<tr class="group"><td colspan="7">%s</td></tr>' % e(group))
            v = p.values(c); s = next((r for r in p.summary if r["Condition"] == c[1] and (not p.groups or r["Group"] == c[0])), {}); by = by_image(v)
            means = sorted(statistics.mean(x) for x in by.values())
            w("<tr><td>%s</td><td>%d</td><td>%d</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (e(c[1] if group is not None else label(c)), len(by), len(v), short(number(s.get("Mean"))), short(number(s.get("SD"))), short(number(s.get("Median")), p.whole), "-" if len(means) < 2 else "%s to %s" % (short(means[0]), short(means[-1]))))
        w('</table><p class="cap"><b>%s.</b> %s</p></div></div>' % (u(p.value + (", " + p.settings["experiment_date"] if len(date) > 1 and p.settings.get("experiment_date") else "")), u(" ".join(q for q in (captions.get(p.name) or explain(p, one), leave_out.beyond(p.folder, one)) if q))))
    w('<p class="small">The %s of one experiment are not independent repeats, so %s. Image means are the lowest and the highest mean of a single image.</p>' % (e(counted), "the test above compares the replicates" if any(q.tests for q in extra) else "no p-value goes with these plots"))
    for q in [q for q in extra if not q.app]: w('<div class="more"><img src="%s" alt=""%s><p class="cap">%s</p></div>' % (src(q.png), ' style="width: %.1fmm"' % min(q.width, 182) if q.width else "", u(captions.get(q.name) or "")))
    # one image of each condition, whole
    whole = {q["id"]: q for q in pics if q["kind"] == "whole"}; per = {1: 1, 2: 2, 4: 4}.get(n, 3); empty = lambda k: "<div></div>" * k; grid = lambda cols, size, inner: '<div class="grid" style="grid-template-columns: repeat(%d, %s)">%s</div>' % (cols, size, inner); heads = lambda row: "".join('<div class="t">%s</div>' % e(label(c)) for c in row) + empty(per - len(row))
    if n > 2 and max([int(q["count"] or 0) for q in whole.values()] or [0]) > 60: per = 2  # many small cells need larger pictures
    chunks = [shown[i:i + per] for i in range(0, n, per)]; sheets = [grid(per, mm({1: 88, 2: 80 if n == 2 else 89, 4: 43.6}.get(per, 58.7)), heads(row) + "".join(pic(whole[cells[c][3]]["file"], "Outlines in " + label(c)) if cells[c][3] in whole else empty(1) for c in row)) for row in chunks]; some = list(whole.values())
    says = ["One image of each condition%s, with every outline in <span class=\"y\">yellow</span>%s: %s." % ("" if hand else ", the one closest to the middle of it" if n > 1 else ", the one closest to its middle", " and the nuclei in <span class=\"b\">blue</span>" if a.nuclei else "", "; ".join("%s, %s, %s" % (e(label(c)), e(place(c)), "1 outline" if whole[cells[c][3]]["count"] == "1" else whole[cells[c][3]]["count"] + " outlines") for c in shown if cells[c][3] in whole))]
    if hand: says.append("Chosen by hand: %s." % e(", ".join(hand)) + (" The others are the ones closest to the middle of their condition." if len(hand) < n else ""))
    if len(conds) > n: says.append("%d of the %d conditions are shown." % (n, len(conds)))
    if some and int(some[0]["planes"]) > 1: says.append("The planes of a stack are laid over each other.")
    if some and int(some[0]["frames"]) > 1: says.append("The frames of a series are laid over each other, with the outlines of the first.")
    says.append("Each is brightened by itself to judge the outlines, so don't compare their brightness." + (" The white box is enlarged below." if any(x["boxed"] == "1" for x in some) else "")); cap = '<p class="cap">%s</p>' % " ".join(says)
    w('<div class="keep"><h2>What was outlined</h2>' + ('<div class="side">' + sheets[0] + cap + "</div></div>" if n == 1 else sheets[0] + (cap if len(sheets) == 1 else "") + "</div>" + "".join(sheets[1:-1]) + ('<div class="keep">' + sheets[-1] + cap + "</div>" if len(sheets) > 1 else "")))
    per = {1: 1, 2: 2, 4: 4}.get(n, 3); chunks = [shown[i:i + per] for i in range(0, n, per)]
    # the same cells, for each measurement
    for j, y in enumerate(lays):
        mine = [x for x in pics if x["kind"] != "whole" and x["layer"] == str(j + 1)]
        if not mine: continue
        T, Z, gap, found, chans = int(mine[0]["frames"]), int(mine[0]["planes"]), float(mine[0]["gap"] or 0), bool(y["mask"]), y["channels"]; looks = [("cell", str(c), k) for c in chans for k in (("file", "lined") if found else ("lined",))] + ([("both", None, "file")] if len(chans) == 2 else [])
        head = "<h2>%s</h2>" % e((("What was measured: " + y["finds"]) if found and not y["within"] else "Where it was measured: inside the " + y["finds"] if found else "What was measured") + (", for " + ", ".join(y["plots"]) if len(lays) > 1 else ""))
        find = lambda c, l, f: next((x[l[2]] for x in mine if x["id"] == cells[c][3] and x["kind"] == l[0] and (f is None or int(x["frame"]) == f) and (l[1] is None or x["channel"] == l[1])), None); told = lambda l: "both channels, %d in magenta and %d in green" % tuple(chans[:2]) if l[0] == "both" else "channel " + l[1] + ("" if l[2] == "file" else " with the outlines" + (" and the " + y["finds"] if found else ""))
        cut = lambda c, l, f: pic(find(c, l, f), label(c) + ", " + told(l)) if find(c, l, f) else empty(1); where = {x["id"]: x for x in mine}
        here = [p for p in plots if p.name in y["plots"]]; worth = lambda c: ", ".join(p.value + " " + short(v, p.whole) if len(here) > 1 else short(v, p.whole) for p in here if c in p.conds for v in [p.values(c).get((cells[c][0], cells[c][1].lstrip("#"), cells[c][4]))] if v is not None)
        says = [("From the %s: " % ("left" if n == 1 and T == 1 else "top") + "; ".join(told(l) for l in looks) + ".") if len(looks) > 1 else told(looks[0]).capitalize() + "."]
        says.append("Outlines are <span class=\"y\">yellow</span>" + (", and the %s %s <span class=\"m\">magenta</span>" % (e(y["finds"]), "in which it was measured are" if y["within"] else "that FluoroMAP found are") if found else "") + ".")
        plane = lambda c: ", plane %s of %d" % (where[cells[c][3]]["plane"], Z) if where.get(cells[c][3], {}).get("plane", "0") != "0" else ""
        if j == 0: says.append("Shown, with the thicker line: " + "; ".join("%s, %s %s of %s%s%s" % (e(label(c)), e(one), e(cells[c][1].lstrip("#")), e(place(c)), " (%s)" % u(worth(c)) if worth(c) else "", plane(c)) for c in shown) + ".")
        else: says.append("The same %s as above: " % e(counted) + "; ".join(e(label(c)) + (", " + u(worth(c)) if worth(c) else "") + plane(c) for c in shown) + ".")
        if Z > 1: says.append("The planes are laid over each other." if all(x["plane"] == "0" for x in mine) else "One plane of each stack is shown, so not all that was found in it.")
        if j == 0 and len(hand) < n: says.append("%s the %s closest to the middle of its condition, by value%s%s." % ("It is" if n == 1 else "Each is", e(one), "s" if len(plots) > 1 else "", "" if plots[0].nuclei else " and size"))
        if j == 0 and any(x["part"] == "1" for x in mine): says.append("Only a part of a large %s is shown%s." % (e(one), ", one that holds a usual share of what was found" if found else ""))
        if n > 1: says.append("All pictures have one scale, and one brightness range for each channel, so they can be compared by eye." if j == 0 else "Brightness can be compared between them.")
        cap = '<p class="cap">%s</p>' % " ".join(says)
        if T > 1:  # a row for each condition and look, a column for each frame
            for i, c in enumerate(shown):
                seen = sorted({int(x["frame"]) for x in mine if x["id"] == cells[c][3]}); inner = '<div class="t" style="grid-column: 1 / -1">%s</div>' % e(label(c)) + "".join('<div class="r">%s</div>' % e(when(f, gap, T, y["event"], y["pulse"])) for f in seen) + empty(4 - len(seen)) + "".join("".join(cut(c, l, f) for f in seen) + empty(4 - len(seen)) for l in looks)
                w('<div class="keep">' + (head if i == 0 else "") + grid(4, mm(43.6), inner) + (cap if i == n - 1 else "") + "</div>")
        elif n == 1: w('<div class="keep">' + head + grid(len(looks), mm(88 if len(looks) < 3 else 58.7), '<div class="t" style="grid-column: 1 / -1">%s</div>' % e(label(shown[0])) + "".join(cut(shown[0], l, None) for l in looks)) + cap + "</div>")
        else:
            sheets = [grid(per, mm({2: 60 if len(lays) == 1 else 52, 4: 43.6}.get(n, 58.7)), heads(row) + "".join("".join(cut(c, l, None) for c in row) + empty(per - len(row)) for l in looks)) for row in chunks]
            w('<div class="keep">' + head + ('<div class="side">' + sheets[0] + cap + "</div></div>" if n == 2 else sheets[0] + (cap if len(sheets) == 1 else "") + "</div>" + "".join(sheets[1:-1]) + ('<div class="keep">' + sheets[-1] + cap + "</div>" if len(sheets) > 1 else "")))
    part = lambda name, inner: w('<div class="keep"><h2>%s</h2>%s</div>' % (name, inner))
    part("How it was done", "<p>%s</p>" % u(listed(t["how"])[0]) if len(listed(t["how"])) == 1 else bullets(listed(t["how"])))
    if listed(t.get("left_out")): part("Left out", bullets(listed(t["left_out"])))
    if listed(t.get("to_check")): part("Still to check", bullets(listed(t["to_check"])))
    if cites(results): part("To cite, beside FluoroMAP", bullets(cites(results)))
    part("Where everything is", '<p class="small">Results: %s<br>Tables: %s<br>Every setting, in words: _Segmentation record.txt and _Measurement record.txt in the same folder</p>' % (e(os.path.abspath(results)), e(", ".join(sorted({os.path.basename(f) for p in plots for f in p.files})))))
    w("</body></html>"); return "\n".join(out)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for q in ("--fiji", "--experiment", "--work"): p.add_argument(q, required=True)
    p.add_argument("--plots", nargs="+", required=True); p.add_argument("--pictures", nargs="*", default=[])
    for q in ("--text", "--name", "--to", "--browser"): p.add_argument(q, default="")
    p.add_argument("--minutes", type=float, default=20); a = p.parse_args(); ok = True
    a.experiment = os.path.abspath(a.experiment); found = [d for d in glob.glob(os.path.join(glob.escape(a.experiment), "_FluoroMAP Results*")) if os.path.isdir(d)]
    if not found: sys.exit("There are no FluoroMAP results in " + a.experiment)
    own = run_fluoromap.home(a.experiment)
    if own: print("CHECK    these results are still in a run's own copy, which that run clears when it is started again. Hand them over first: copy the folder %s into %s%s, and give that as --experiment" % (os.path.basename(found[0]), own, ", which has results already, so ask the person" if glob.glob(glob.escape(own) + "/_FluoroMAP Results*") else ""))
    results = found[0]; plots = [Plot(f, results) for f in a.plots]; conds = ordered(plots[0]); conds += [c for q in plots[1:] for c in ordered(q) if c not in conds]
    for f in a.pictures:
        if not os.path.isfile(f): sys.exit("There is no picture " + f)
    a.pictures = [Picture(f) for f in a.pictures]; twice = [q.name for q in a.pictures]
    for q in a.pictures:
        if twice.count(q.name) > 1: q.name = os.path.basename(q.folder) + " - " + q.name
    for q in plots:
        if q.stale(): print("PROBLEM  %s was not made from the numbers that are in %s now. Run the app again on them" % (q.name, " and ".join(os.path.basename(f) for f in q.files))); ok = False
    seg = {}; f = os.path.join(results, "_FluoroMAP Documentation", "Repeat analysis settings", "Segmentation settings.txt")
    if os.path.isfile(f): seg = dict(l.split("=", 1) for l in open(f, encoding="utf-8", errors="replace").read().splitlines() if "=" in l)
    a.nuclei = next((int(k[14:]) for k, v in seg.items() if k.startswith("ChannelContent") and v == "Nucleus" and k[14:].isdigit()), int(number(seg.get("SplitNucChannel")) or 0)) not in (0, int(number(seg.get("CellMaskChannel")) or 1))  # shown in blue when the cells were outlined on another channel
    text = json.load(open(a.text, encoding="utf-8-sig")) if a.text else {}; lays = layers(plots, results)
    what = COUNTED.get(next((r.get("Object") for r in plots[0].data), ""), "selections"); large = sizes(results); auto = {c: middle(plots, c, large) for c in conds}; named = {label(c): c for c in conds}; asked = text.get("show") or {}
    for n in [k for k in asked if k not in named]: print("PROBLEM  no condition is called %s. They are %s" % (n, ", ".join(named))); ok = False
    shown = [c for c in conds if label(c) in asked] or [c for c in (conds if len(conds) <= MOST else [conds[round(i * (len(conds) - 1) / (MOST - 1))] for i in range(MOST)]) if auto[c]]; cells, plan = {}, []
    for i, c in enumerate(shown):
        mine = auto[c]; hand = False
        if asked.get(label(c)):
            m = re.fullmatch(r"\s*(?:(.+)/)?([^/]+)/#?(\d+)\s*", str(asked[label(c)]))
            if not m: sys.exit('PROBLEM  "show" names a cell as image/number, by the first columns of a results table, and %s has "%s"' % (label(c), asked[label(c)]))
            hand = mine is None or (m.group(2), m.group(3)) != mine[:2] or m.group(1) not in (None, mine[2]); mine = mine if not hand else (m.group(2), m.group(3), m.group(1))
        raw = next((r for q in plots for r in q.conds.get(c, []) if mine[2] in (None, r) for t in q.table.values() for x in t if x["Condition"] == r and x["Image"] == mine[0] and x["Selection"] == mine[1]), None)
        if raw is None: sys.exit("PROBLEM  %s has no %s/%s in its results table" % (label(c), mine[0], mine[1]))
        cells[c] = (mine[0], ("#" if plots[0].nuclei else "") + mine[1], hand, str(i + 1), raw); event = next((y["event"] for y in lays if y["event"]), 0)
        plan.append([str(i + 1), raw, mine[0], cells[c][1], "x%d" % event if event else ""] + ["%s=%s" % (",".join(map(str, y["channels"])), y["mask"]) for y in lays])
    folder, pics = draw(a, results, plan); gone = [label(c) for c in shown if not any(q["id"] == cells[c][3] for q in pics)]
    if gone: print("PROBLEM  no picture was drawn for " + ", ".join(gone)); ok = False
    for q in plots:
        print("NUMBERS  " + (q.name + ": " if len(plots) > 1 else "") + q.value + ("" if q.value == q.readout else " (%s)" % q.readout))
        for c in [c for c in conds if c in q.conds]:
            v = q.values(c); by = by_image(v)
            print("         %s: %d images, %d %s, mean %s, median %s%s" % (label(c), len(by), len(v), what, short(statistics.mean(v.values())), short(statistics.median(v.values()), q.whole), ", image means " + ", ".join(short(statistics.mean(x)) for x in list(by.values())[:8]) + (", ..." if len(by) > 8 else "")) if v else "         %s: nothing measured" % label(c))
    for q in [q for q in a.pictures if q.app]:
        print("NUMBERS  %s: %s, by replicate" % (q.name, q.value))
        for r in q.summary: print("         %s: %s replicates, mean %s, SD %s, each replicate %s" % (q.label(r), r["n"], short(number(r["Mean"])), short(number(r["SD"])), ", ".join(map(short, q.each(r)))))
        for what_, p, how in q.tested(): print("         %s: %s, %s" % (what_, "no p-value" if p is None else "p = " + short(p), how))
        for n, other in q.others(plots): print("CHECK    %s was made from another %s than the one in %s. If yours is the newer one, run Multi-replicate analysis again" % (q.name, n, other))
    blank = {"status": "Draft", "title": "", "question": "", "answer": "", "approved": "", "how": [], "counted": what, "captions": {**{q.name: explain(q, {"cells": "cell", "nuclei": "nucleus"}.get(what, "selection")) for q in plots}, **{q.name: q.explain() for q in a.pictures}}, "left_out": left_out(results, plots, shown), "to_check": [], "show": {label(c): "%s%s/%s" % (cells[c][4] + "/" if len(folders(plots, c)) > 1 else "", cells[c][0], cells[c][1].lstrip("#")) for c in shown}}
    if not a.text:
        f = os.path.join(os.path.abspath(a.work), "Brief text to edit.json"); open(f, "w", encoding="utf-8").write(json.dumps(blank, indent=1, ensure_ascii=False) + "\n"); print("pictures " + folder.replace("\\", "/") + "/\nwrote    " + f.replace("\\", "/")); print("END finished. Write the words, then run this again with --text" if ok else "END with problems, see above"); sys.exit(0 if ok else 1)
    for k in [k for k in text if k not in blank]: print("PROBLEM  %s is no part of a brief's text. The parts are %s" % (k, ", ".join(blank))); ok = False
    empty = [k for k in ("title", "question", "answer", "how") if not text.get(k)]
    if empty: sys.exit("PROBLEM  still blank in the text: " + ", ".join(empty))
    for q in a.pictures:
        if not ((text.get("captions") or {}).get(q.name) or q.explain()): print("PROBLEM  %s has no caption" % os.path.basename(q.png)); ok = False
    for n in untested([text["title"], text["answer"]], a.pictures): print("PROBLEM  the words say %s, and no test gave that. %s" % (n, "The ones to report are " + "; ".join("%s, %s" % (short(p), w) for q in a.pictures for w, p, _ in q.tested() if p is not None) if any(q.tests for q in a.pictures) else "A p-value comes from the Multi-replicate analysis app, over several experiments")); ok = False
    for n in unknown([text["title"], text["answer"]], plots, a.pictures): print("CHECK    the words say %s, which is not a number in these figures' tables, nor one of them against another. Correct it, or keep it if you know where it is from" % n)
    browser = a.browser or run_app.find_browser(); to = a.to or os.path.join(results, "_RESULTS - Brief"); name = re.sub(r"[^\w ,()+&.-]", "", a.name or text["title"]).strip(" .")[:60].strip(" .") or "Brief"; to = os.path.abspath(to); clean = lambda s: re.sub(r'[\\/:*?"<>|]', "_", s)
    named = {(q["id"], q[k]): clean(label(next(c for c in shown if cells[c][3] == q["id"]))) + re.sub(r"^\d+(\.\d+)?", lambda m: "" if len(lays) == 1 or q["kind"] == "whole" else " - " + clean(lays[int(q["layer"]) - 1]["plots"][0]), q[k]) for q in pics for k in ("file", "lined") if q[k]}
    drawn = {q.png: "Plot - " + clean(q.name) + os.path.splitext(q.png)[1].lower() for q in plots + a.pictures}; room = 255 - len(to) - len("//Pictures/") - max(map(len, list(named.values()) + list(drawn.values())))  # Windows stops at 260 characters
    if os.name == "nt" and len(name) > room:
        if room < 8: sys.exit("PROBLEM  the pictures of the brief would lie too deep for Windows, which stops at 260 characters. Give --to a folder with a shorter path, and move the brief beside the results afterwards if it fits, or give the plots shorter names")
        cut = name[:room + 1].rsplit(" ", 1)[0]; name = (cut if 8 <= len(cut) <= room else name[:room]).strip(" .-,(")  # between two words where it can
    to = os.path.join(to, name)
    others = [x for x in (os.listdir(to) if os.path.isdir(to) else []) if not OURS.fullmatch(x)]
    if others: sys.exit("%s holds something else: %s. Give the brief another --name" % (to, ", ".join(others[:4])))
    body = lambda k: page({**blank, **text}, plots, conds, shown, cells, lays, folder, pics, a.pictures, results, a, text.get("counted") or what, k)
    shutil.rmtree(os.path.join(to, "Pictures"), ignore_errors=True); os.makedirs(os.path.join(to, "Pictures"))
    for (_, f), n in named.items(): shutil.copyfile(os.path.join(folder, f), os.path.join(to, "Pictures", n))
    for f, n in drawn.items(): shutil.copyfile(f, os.path.join(to, "Pictures", n))
    page_file, pdf, shot = os.path.join(to, "Brief.html"), os.path.join(to, "Brief.pdf"), os.path.join(os.path.abspath(a.work), "Preview.png")
    write = lambda k: open(page_file, "w", encoding="utf-8").write(body(k)); write(1.0); open(os.path.join(to, "Brief text.json"), "w", encoding="utf-8").write(json.dumps({**blank, **text}, indent=1, ensure_ascii=False) + "\n")
    for f in (pdf, shot):
        if os.path.isfile(f): os.remove(f)
    url = "file:///" + page_file.replace("\\", "/").lstrip("/").replace("%", "%25").replace("#", "%23").replace("?", "%3F").replace(" ", "%20")
    if not browser: print("PROBLEM  no Chrome, Edge or Chromium was found, so there is only Brief.html and no Brief.pdf. Name a browser with --browser"); ok = False
    else:
        def prints(k):
            """Its pages, or 0 when there is no PDF"""
            write(k)
            if os.path.isfile(pdf): os.remove(pdf)
            return len(re.findall(rb"/Type\s*/Page(?![A-Za-z])", open(pdf, "rb").read())) or 1 if run_app.browse(browser, ["--no-pdf-header-footer", "--print-to-pdf=" + pdf], url, pdf) else 0
        full = prints(1.0); fits = next((k for k in (0.9, 0.8) if 0 < prints(k) < full), None) if full > 1 else None  # somewhat smaller pictures, when they save a page
        if full > 1 and fits is None: full = prints(1.0)
        if not full: print("PROBLEM  the browser wrote no PDF. Brief.html is there"); ok = False
        if run_app.browse(browser, ["--hide-scrollbars", "--window-size=820,6000", "--screenshot=" + shot], url, shot): run_app.trim(shot); print("look at  " + shot.replace("\\", "/"))
    print("brief    " + to.replace("\\", "/") + "/"); print("END finished" if ok else "END with problems, see above")
    if ok: print("next     look at Preview.png, against Is it right? in references/brief.md. Then show the person the brief as a draft, with the answer in two or three sentences, and ask what to change")
    sys.exit(0 if ok else 1)


if __name__ == "__main__": main()
