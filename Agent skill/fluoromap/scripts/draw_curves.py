# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Draws a readout over time from a measurement's Traces file: a thin line for each image, a thick one for each condition.

  python draw_curves.py --measurement "<results>/_Measurement - Puncta_Channel1 T" --readout Puncta_Count --work <folder>
                        [--order "Ctrl;Drug"] [--label "Spots in a cell"] [--median] [--cells] [--doubling] [--all]

--measurement  the folder that holds the Results and Traces files. The measurement must have run with Output=traces
--readout      a column of the Traces file. Without it the script lists them
--order        the conditions to draw, in this order. The others are left out
--label        what to write beside the axis
--median       an image's line is the median of its cells, not their mean. For ratios, which a few cells can pull far up
--cells        a thin line for each cell instead of each image. Good for up to about 30 cells
--doubling     an axis on which every doubling is the same step, for counts of cells that divide. It can't show 0
--all          every cell, also those that leave_out.py took out. Without it they stay out
Writes a picture for each channel, and beside it a table with the value of every image on every frame.
An image's line is the mean of its cells, and a condition's line the mean of its images, so an image with many cells
doesn't count for more. Needs the Python packages pandas and matplotlib.
"""
import argparse, glob, os, sys
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import leave_out
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")
COLOURS = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]  # apart for colour-blind readers too, in this order
def packages():
    try: import pandas as pd, matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt; return pd, plt
    except ImportError as e:
        own = os.path.join(os.path.expanduser("~"), ".local", "share", "appose", "fluoromap", "nellie", ".pixi", "envs", "default", *(["python.exe"] if os.name == "nt" else ["bin", "python"]))
        sys.exit("This script needs the Python packages pandas and matplotlib: %s. %s" % (e, "The Python that FluoroMAP's Nellie uses has both, so run the script with that one: " + own if os.path.isfile(own) else "Ask the person before you install them"))
def matched(pd, folder, what, when, every=False):
    """The rows of a measurement's Traces or Tracks file, each with its condition, image and selection from the results table"""
    found = [f for f in glob.glob(os.path.join(glob.escape(folder), "_* %s.csv" % what)) if not f.endswith("Object Traces.csv")]; kept = [f for f in found if leave_out.whole(f)]; found = kept if kept and not every else [f for f in found if f not in kept]
    if kept and not every:
        if not leave_out.current(kept[0]): sys.exit("PROBLEM  %s was not made from the results that are beside it now. Run scripts/leave_out.py on them again" % kept[0])
        print("Without the cells that leave_out.py took out. They are listed in " + os.path.basename(leave_out.listing(kept[0])))
    if len(found) != 1: sys.exit("No %s file in %s. %s" % (what, folder, when))
    table = found[0][:-len(what + ".csv")] + "Results.csv"
    if not os.path.isfile(table): sys.exit("Not there: " + table)
    t, cells = pd.read_csv(found[0]), pd.read_csv(table, dtype={"Condition": str, "Image": str}); cells["Label"] = ["Channel%s Measurement%s %s Selection %s %s" % q for q in zip(cells.Channel, cells.Measurement, cells.Condition, cells.Selection, cells.Image)]
    return t.merge(cells[["Label", "Condition", "Image", "Selection", "Channel"]].drop_duplicates("Label"), on="Label"), cells
def chosen(t, order):
    names = [n.strip() for n in order.split(";") if n.strip()] or sorted(t.Condition.unique()); lost = [n for n in names if n not in set(t.Condition)]
    if lost: sys.exit("No condition is called " + ", ".join(lost) + ". They are " + ", ".join(sorted(t.Condition.unique())))
    if len(names) > len(COLOURS): sys.exit("%d conditions are too many for one picture. Name up to %d with --order" % (len(names), len(COLOURS)))
    return names
def many(n, what): return "%d %s%s" % (n, what, "" if n == 1 else "s")
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--measurement", required=True); p.add_argument("--readout", default=""); p.add_argument("--work", default="."); p.add_argument("--order", default=""); p.add_argument("--label", default=""); p.add_argument("--median", action="store_true"); p.add_argument("--cells", action="store_true"); p.add_argument("--doubling", action="store_true"); p.add_argument("--all", action="store_true"); a = p.parse_args(); middle = "median" if a.median else "mean"
    pd, plt = packages(); t, cells = matched(pd, a.measurement, "Traces", "Only a measurement over time writes one, when it runs with Output=traces", a.all); clock = t.columns[2]; can = [c for c in t.columns[3:] if c not in ("Condition", "Image", "Selection", "Channel")]
    if a.readout not in can: sys.exit("The readouts in this file are " + ", ".join(can))
    t[a.readout] = pd.to_numeric(t[a.readout], errors="coerce"); print("%d of the %d cells in the results table have a curve" % (t.Label.nunique(), len(cells))); names = chosen(t, a.order)
    most = t[clock].max(); by, unit = (1, "Frame") if clock != "Time_s" else (1, "Time (s)") if most <= 300 else (60, "Time (min)") if most <= 3 * 3600 else (3600, "Time (h)")
    os.makedirs(a.work, exist_ok=True)
    for ch, of in t.groupby("Channel"):
        end = " channel %s" % ch if t.Channel.nunique() > 1 else ""; images = of.groupby(["Condition", "Image", "Frame"]).agg(Time=(clock, "first"), Mean=(a.readout, middle), Cells=(a.readout, "count")).reset_index()
        fig, ax = plt.subplots(figsize=(5.5, 3.6))
        for name, colour in zip(names, COLOURS):
            mine, whose = images[images.Condition == name], of[of.Condition == name]
            for _, g in (whose.groupby("Label") if a.cells else mine.groupby("Image")): ax.plot(g[clock if a.cells else "Time"] / by, g[a.readout if a.cells else "Mean"], color=colour, lw=0.7, alpha=0.45)
            m = mine.groupby("Frame")[["Time", "Mean"]].mean(); ax.plot(m.Time / by, m.Mean, color=colour, lw=2.2, label="%s (%s, %s)" % (name, many(mine.Image.nunique(), "image"), many(whose.Label.nunique(), "cell")))
        if a.doubling:
            ax.set_yscale("log", base=2); ax.yaxis.set_major_formatter(lambda v, _: "%g" % v); low = int((images[images.Condition.isin(names)].Mean <= 0).sum())
            if low: print("%s of 0 or below can't be drawn on this axis. The table has them" % many(low, "value"))
        ax.spines[["top", "right"]].set_visible(False); ax.set_xlabel(unit); ax.set_ylabel(a.label or a.readout.replace("_", " ")); ax.legend(frameon=False, loc="lower left", bbox_to_anchor=(0, 1), ncols=1 if len(names) > 4 or max(map(len, names)) > 14 else 2, borderaxespad=0.2, fontsize=8)
        fig.savefig(os.path.join(a.work, a.readout + end + ".png"), dpi=300, bbox_inches="tight"); plt.close(fig); images[images.Condition.isin(names)].rename(columns={"Time": clock, "Mean": a.readout + "_" + middle.capitalize()}).to_csv(os.path.join(a.work, a.readout + end + " by image.csv"), index=False)
        print("wrote  " + os.path.join(a.work, a.readout + end + ".png").replace("\\", "/") + ", and the numbers beside it")
    print("next   look at it. This is not the end: the person still needs the brief (step 13 in SKILL.md), so make it now. scripts/make_brief.py takes this picture as --pictures")
if __name__ == "__main__": main()
