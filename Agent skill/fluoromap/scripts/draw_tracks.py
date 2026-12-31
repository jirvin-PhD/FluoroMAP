# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Sums up a column of an object tracking's Tracks file: the middle track of every outline, as a table and a picture.

  python draw_tracks.py --measurement "<results>/_Measurement - Object_Tracking-Puncta_Mask_Channel1" --readout Mean_Speed_um_per_s --work <folder>
                        [--frames 10] [--times 3600] [--order "Ctrl;Drug"] [--label "Speed (µm/h)"] [--all]

--measurement  the folder that holds the Results and Tracks files. The tracking must have run with Output=tracks or objecttraces
--readout      a column of the Tracks file. Without it the script lists them
--frames       leave out tracks that were seen on fewer frames than this. 3 unless you say so
--times        multiply every value by this, such as 3600 to turn µm a second into µm an hour
--order        the conditions to draw, in this order. The others are left out
--label        what to write beside the axis
--all          every outline, also those that leave_out.py took out. Without it they stay out
In the picture every outline has a column of its own: a dot is a track, and the bar the middle track. With more than
12 outlines in a condition a dot is an outline, at its middle track, and the bar the middle outline.
Needs the Python packages pandas and matplotlib.
"""
import argparse, os, sys
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from draw_curves import COLOURS, chosen, matched, packages
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--measurement", required=True); p.add_argument("--readout", default=""); p.add_argument("--work", default="."); p.add_argument("--frames", type=int, default=3); p.add_argument("--times", type=float, default=1); p.add_argument("--order", default=""); p.add_argument("--label", default=""); p.add_argument("--all", action="store_true"); a = p.parse_args(); pd, plt = packages(); import numpy as np
    t, cells = matched(pd, a.measurement, "Tracks", "Only object tracking writes one, when it runs with Output=tracks or objecttraces", a.all); can = [c for c in t.columns if c not in ("Label", "Condition", "Image", "Selection", "Channel") and pd.api.types.is_numeric_dtype(t[c])]
    if a.readout not in can: sys.exit("The columns in this file are " + ", ".join(can))
    names = chosen(t, a.order); t = t[t.Condition.isin(names)]; long = t[t.Frames_Present >= a.frames]; t = long[["Condition", "Image", "Selection", a.readout]].dropna(); t[a.readout] *= a.times
    if len(t) == 0: sys.exit("No track was seen on %d frames or more" % a.frames)
    middle = a.readout + "_Median"; one = t.groupby(["Condition", "Image", "Selection"], sort=False)[a.readout].agg(["count", "median"]).reset_index().rename(columns={"count": "Tracks", "median": middle}); os.makedirs(a.work, exist_ok=True); base = os.path.join(a.work, a.readout).replace("\\", "/"); one.to_csv(base + " by outline.csv", index=False)
    print("%d tracks on %d frames or more, in %d of the %d outlines in the results table" % (len(t), a.frames, len(one), len(cells)))
    few = one.groupby("Condition").size().max() <= 12; fig, ax = plt.subplots(figsize=(max(3.4, min(9, 1.2 + (0.55 if few else 1.1) * (len(one) if few else len(names)) + 0.4 * len(names))), 3.6)); rng = np.random.default_rng(1); x, at = 0.0, []
    def column(values, x, colour, size):
        ax.scatter(x + rng.uniform(-0.3, 0.3, len(values)), values, s=size, color=colour, alpha=0.45, lw=0); ax.plot([x - 0.38, x + 0.38], [np.median(values)] * 2, color="#222222", lw=2, solid_capstyle="butt", zorder=3)
    for name, colour in zip(names, COLOURS):
        mine = one[one.Condition == name]
        if len(mine) == 0: print("%s: no track long enough" % name); continue
        print("%s: %s" % (name, ("the middle track of each outline is " + ", ".join("%.4g" % v for v in mine[middle])) if few else "%d outlines, the middle one %.4g" % (len(mine), mine[middle].median()))); start = x
        if few:
            for _, q in mine.iterrows(): column(t[(t.Condition == name) & (t.Image == q.Image) & (t.Selection == q.Selection)][a.readout].to_numpy(), x, colour, 7); x += 1
        else: column(mine[middle].to_numpy(), x, colour, 10); x += 1
        at.append(((start + x - 1) / 2, "%s\n%d outline%s, %d tracks" % (name, len(mine), "" if len(mine) == 1 else "s", mine.Tracks.sum()))); x += 0.6
    ax.spines[["top", "right"]].set_visible(False); ax.set_xticks([q[0] for q in at], [q[1] for q in at], fontsize=8, rotation=0 if len(at) < 5 else 30, ha="center" if len(at) < 5 else "right"); ax.tick_params(axis="x", length=0); ax.set_ylabel(a.label or a.readout.replace("_", " "))
    if t[a.readout].min() >= 0: ax.set_ylim(bottom=0)
    fig.savefig(base + ".png", dpi=300, bbox_inches="tight"); plt.close(fig); print("wrote  " + base + ".png, and the numbers beside it\nnext   look at it. The person still needs the brief (step 13 in SKILL.md): scripts/make_brief.py takes this picture as --pictures")
if __name__ == "__main__": main()
