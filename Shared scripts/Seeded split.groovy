// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Seeded split - splits the objects of a 0/255 cell mask along a landscape,
 * from seeds, by a priority flood; finds the nuclei to seed it from; measures
 * the noise width and the typical object radius its settings are scaled by.
 *
 * Reached as the size gate and the seeded table are: compiled once per ImageJ
 * session by Image processing's SplitLoad, kept in ImageJ's property store,
 * called through SplitCall's call() with the arguments in the system property
 * fluoromap.split.args (read and cleared). Every answer starts OK| or ERROR|.
 * Image IDs are ImagePlus IDs; a hidden batch-mode image is found by ID from
 * any thread (rulebook, Batch mode).
 *
 * The two methods, as plain steps (By shape's and By dim borders' shape and
 *   nuclei-change
 *            By nuclei, Dim or bright borders (the only
 *            flood By nuclei keeps). Seeds: the nuclei of a 16-bit label image
 *            (regions|...), each a region, never a point; each pixel goes to
 *            the nucleus it reaches most cheaply, a step costing its change on
 *            the landscape in noise widths and a little for its length
 *            (propagate, below), so neighbours meet where the landscape
 *            changes most, a dim or a bright border or a step, and a seed is
 *            never shut in by a dim ring round its own nucleus
 *   cellpose-change
 *            Cellpose borders: the same flood, seeded by
 *            Cellpose's cells (a 16-bit label image) instead of nuclei, so the
 *            thresholded mask keeps its extent and Cellpose says where touching
 *            cells meet. Each cell is cut to the mask's objects with their
 *            holes filled and, of what is left, its largest 4-connected piece
 *            seeds (the first in raster order on a tie): Cellpose's pixels
 *            outside the mask are not the cell's here, and the rule below that
 *            seeds a nucleus whole is the nucleus method's alone. Lambda is
 *            (kappa / r)^2, r the median seed's equivalent radius, sqrt(area /
 *            pi), so it needs no nucleus. No edge cells and no reach. The
 *            pieces are the mask's own pixels: the filled holes take part in
 *            the flood only, and a seed's pixels there go again
 * The nucleus method SEEDS AND FLOODS THE OBJECTS WITH THEIR HOLES FILLED: a
 * stain that outlines its cells, or a thresholding that found only their
 * edges, leaves rings whose nuclei sit in the holes, outside the mask; seeded
 * on the mask alone, every ring would be removed as having no nucleus.
 * EACH NUCLEUS THE FILLED OBJECTS REACH SEEDS WHOLE, and is part of its cell
 * where it touches the cell's own pixels: a cell mask can
 * miss part of its own nucleus, and the seed cut to the mask left that part
 * out of the cell. The holes take
 * part in the flood only: the pieces are the mask's own pixels and their
 * nuclei, a nucleus floating in a ring's hole left out.
 *
 * nuclei-change's flood (propagate; Jones, Carpenter & Golland 2005, the rule
 * CellProfiler calls Propagation): Dijkstra's from every
 * seed pixel at cost 0, a step between 8-neighbours p, q costing
 * sqrt(((V(q) - V(p)) / noise width)^2 + lambda x |p - q|^2), each pixel
 * labelled with the seed of its cheapest path. Crossing a dim line or a bright
 * one costs twice its depth or height, a step its height, and lambda makes a
 * long walk round a border dearer than a short one across it.
 *
 * The nucleus finder's shape split (Meyer's flood, the seeds imposed as
 * minima): every seed pixel is labelled and queued at the lowest level,
 * whatever its own height; then the lowest queued pixel is taken first, first
 * in first out within a level, and labels each unlabelled 8-neighbour inside
 * the mask, queued at its own level or the current one, whichever is higher.
 * The landscape is quantised to 65536 levels over its range inside the mask
 * (FIFO order breaks ties, so the result is deterministic). An object holding
 * no seed is kept whole, or removed as asked.
 *
 * Small pieces: a piece under minPx pixels that touches another piece of its
 * object is merged into the one it shares the longest border with (then the
 * larger, then the lower label), smallest first, until none is left. An object
 * under minPx that touches nothing is left for the size gate after this step.
 * A piece holding a nucleus is never merged into one holding a nucleus:
 * it goes into its longest-bordered neighbour holding
 * none, or with none it stays, and the size gate takes it. Merged, the two
 * would be one object owning two nuclei, which the one-nucleus cleanup removes
 * whole, the neighbour's cell with it.
 *
 * Lines: a pixel of label a with an 8-neighbour of a higher label b is set to
 * background, so no two pieces are 8-connected and Cell separation's Analyze
 * Particles (8-connected) finds each piece alone. The line is one pixel wide
 * and lies on the lower label's side.
 *
 * Commands (fields separated by |; a number may be a decimal or
 * String.format("%a") hex, which Double.parseDouble reads exactly):
 *   noise|<32-bit id>
 *       OK|<width>: 1.4826 x the median absolute deviation of the image minus
 *       its 1 px Gaussian blur, over every finite pixel. The image is a 2*sqrt
 *       one, so this is the camera's noise width on the scale the
 *       prominences are given in
 *   regions|<32-bit nuclear landscape id>|<16-bit out id>|<minPx>|<level>|<extent>|<split px>|<trim px>|<sigma px>
 *       the nucleus finder, every nucleus a run reads:
 *       the pixels at or above the landscape's local mean + level, in the
 *       landscape's own units, holes filled. The local mean is the landscape
 *       blurred at sigma px (ImageJ's Gaussian at 0.0002, as the cell
 *       chain's local mean): the cell chain's local threshold,
 *       so a field whose nuclei are all dim is cut lower than one
 *       whose nuclei are bright. With extent > 0 each one grown, bright
 *       first, and trimmed to the connected pixels at or above background +
 *       extent x (its 95th percentile - background), the background the
 *       median, so the threshold decides which nuclei are found and the
 *       extent where each one's outline lies; a candidate holding several
 *       nuclei is parted at its peaks first (parted) and each part outlined
 *       at its own height, and what the outlines leave of a candidate is a
 *       nucleus where a typical one fits in it (leftover); with extent < 0 the
 *       extent is measured from the field (steepest: where its nuclei's
 *       edges are steepest, as a share of each one's height); after the
 *       extent each region opened (a minimum then a maximum, ImageJ's, of
 *       radius trim px) and of the pieces that leaves only those at least
 *       TRIM_DIM of the region's brightest piece's height kept: what hangs
 *       off a nucleus by a neck narrower than the disc and is dimmer goes,
 *       its outline rounded; with split px > 0 touching
 *       nuclei split as a shape split, at that prominence on their distance
 *       map, once the dark lines across them are cut (darkLines: a line
 *       between two touching nuclei is a neck the outline often lacks); every
 *       8-connected region of at least minPx labelled 1..K into out. No
 *       Otsu: a field with nothing standing level above its local mean has
 *       no nucleus. A NaN pixel is never a nucleus and
 *       never grown into. sigma px must be above 0
 *   regions|<landscape>|<out>|<minPx>|<level>|<extent>|<split px>|<trim px>|<sigma px>|<stages id>
 *       the same, each stage's mask also written as 0/255 into the 8-bit
 *       stack of REGION_STAGES slices, the landscape's size: the threshold
 *       with holes filled, the extent, the trim, the split, the regions kept
 *       (at least minPx); a stage that does not run repeats the one before
 *       (the nucleus path's debug walk)
 *   regions|<landscape>|<out>|<minPx>|<level>|<extent>|<split px>|lower
 *       one cell's nucleus: the pixels at or above background + level x
 *       (Otsu - background), Otsu over 256 bins of the finite range (level 1
 *       is Otsu itself), the background the mean of Otsu's lower class; NaN
 *       outside the cell's outline; not parted, and no leftover
 *       OK|<regions>|<threshold>|<typical radius px: the median of each region's largest distance-map value>|<regions
 *       the split parted, each counted once; 0 with no split>|<the extent
 *       used, the measured one with extent < 0; 0 with no candidate>
 *   labelmask|<16-bit label id>|<8-bit out id>
 *       the labels as a 0/255 mask, a line between two that touch, so each
 *       is its own 8-connected object (the nucleus step's panels)
 *       OK|<the highest label>|<mask px>
 *   shownuc|<mask id>|<16-bit nucleus label id>[|<minPx>]
 *       the nuclei as one overlay region on the mask, NUCLEI_ROI, any earlier
 *       one replaced and every other kept, a line between two that touch;
 *       the painted windows tint it under the objects' outlines. With minPx,
 *       only the nuclei with over half their pixels in 8-connected objects of at
 *       least minPx pixels: those that end in an object the size gate will keep
 *       OK|<the highest label drawn>
 *   split|<mask id>|nuclei-change|<landscape id>|<seed label id>|<edge prominence>|<minPx>|<keep seedless 0/1>|<lines id or 0>|<far px>|<noise width>|<lambda>|<reach lambda>|<lobe px>
 *       the reach (changeFlood): the nuclei's flood again at the reach
 *       lambda, its labels taken on each region it changes at least lobe px
 *       wide; the edge cells' flood at the reach lambda
 *       rewrites the mask in place as the split mask (0/255); lines, an 8-bit
 *       image of the same size, gets 255 on the split lines and 0 elsewhere.
 *       nuclei-change's prominence, when over 0, is the edge cells' (below):
 *       the landscape's maxima at it, at least far px from every nucleus,
 *       seed cells at the image's edge whose nucleus is outside it; a piece
 *       one grows that is a nucleus's own cell goes back to it (the edge
 *       cells given back, below)
 *       OK|<objects in>|<pieces out>|<objects split>|<seeds>|<pieces merged>|<objects removed>|<pieces joined>|<edge cells>
 *       objects split and objects removed count only objects of at least
 *       minPx pixels: the specks under it go at the size gate after this
 *       whatever is done to them here. Pieces joined is always 0
 *   split|<mask id>|cellpose-change|<landscape id>|<Cellpose label id>|0|<minPx>|<keep seedless 0/1>|<lines id or 0>|0|<noise width>|<kappa>|0|0
 *       the same split from Cellpose's cells (the head's cellpose-change):
 *       the twelfth field is kappa, lambda measured on the seeds; the
 *       prominence, far px, reach lambda and lobe px are 0, as it has no edge
 *       cells and no reach
 *       OK|<objects in>|<pieces out>|<objects split>|<seeds>|<pieces merged>|<objects removed>|0|0|<seedless kept>|<mask px>|<px outside the seeds>|<of those, px given to a seed>
 *       seedless kept counts the objects of at least minPx that hold no seed
 *       and were kept whole; the three pixel counts are over the mask as it
 *       came in: all of it, the part no seed covers, and of that the part the
 *       flood gave to a seed (the rest lies in objects holding none)
 *
 *   edge|<mask id>|<mode>|<nucleus label id or 0>|<margin fraction>|<margin floor px>|<share cap>|<minPx>|<area fraction>|<draw 0/1>
 *       judges every piece of the split mask (an 8-connected object) of at
 *       least minPx that touches the image's edge, and removes the excluded
 *       ones from the mask (the rule below). With draw 1
 *       the excluded pieces become one overlay region named EDGE_ROI (none
 *       when nothing was excluded), any earlier one replaced and any other
 *       region kept, which the splitting search's windows fill in light red
 *       OK|<touching>|<kept>|<excluded>|<close to the cutoff>|<rows>
 *       rows: one per touching piece, joined by ";", each
 *       x,y,area px,K or E,reason,nucleus distance px or -1,close 0/1
 *   nonuc|<mask id>|<16-bit nucleus label id>|<minPx>|<draw 0/1>[|<one 0/1>]
 *       the nucleus cleanup, after the split and the edge: every 8-connected
 *       object of the mask of at least minPx that, with its holes filled, owns
 *       no nucleus (holds over half of none) is removed. With one 1 an object
 *       owning more than one goes too, and an object nested in another's hole
 *       is judged by itself. With draw 1 the removed objects become one
 *       overlay region named NONUC_ROI, any earlier one replaced and an edge
 *       region kept, which the painted windows fill in light red too
 *       OK|<objects judged>|<removed for no nucleus>|<removed for more than one>
 *   pieces|<mask id>
 *       the per-object fill after the split, before the edge: every hole
 *       enclosed by ONE piece is filled (a hole touching two pieces is left,
 *       as is background reaching the image's edge)
 *       OK|<holes filled>|<hole px>
 *   pieces|<mask id>|<32-bit landscape id>|<16-bit nucleus label id or 0>|<reach px>|<dark share>|<min hole px>
 *       the same, and By nuclei's per-object fill: a one-piece hole of at least min
 *       hole px that holds no nucleus pixel, and whose median on the landscape
 *       is at most dark share of the way from the gaps' level to its piece's
 *       own median, is left empty, all but its pixels within reach px + 1 of a
 *       nucleus. The gaps' level is dimtrim's, read on the mask with every
 *       one-piece hole filled. The piece's median is of its pixels outside its
 *       holes. The holes left empty are not among the holes filled
 *       OK|<holes filled>|<hole px>|<holes left empty>|<their px left empty>
 *   dimtrim|<mask id>|<32-bit landscape id>|<16-bit nucleus label id or 0>|<share>[|<reach px>[|<gap mask id or 0>]]
 *       dim area removal, after the split: each
 *       8-connected object of the mask loses the dim pixels joined to its
 *       outside. The gap level is the landscape's median over the pixels more
 *       than DIMTRIM_GAP_PX (4-connected steps) from every object (of the gap
 *       mask, when one is given: the mask before the edge rule took cells
 *       out, so their pixels are not read as gaps); an object's
 *       level is the gap level + share x (its own median - the gap level). Its
 *       pixels under that level, never a nucleus pixel nor one within reach
 *       px + 1 of a nucleus (the dark rim the nuclei's join bridges, so a
 *       nucleus is never cut off from its cell), form 8-connected dim parts
 *       within it, and a part with a pixel on the object's border (an
 *       8-neighbour outside the object, or the frame) is removed; a dim part
 *       the object encloses stays. Then only each object's largest 8-connected
 *       piece is kept. The removed pixels are set to 0 in the mask
 *       OK|<pixels removed>|<objects changed>|<hex gap level>
 *   dimedges|<mask id>|<32-bit 2*sqrt landscape id, unblurred>|<16-bit nucleus label id or 0>|<pixel width>
 *       Neighbors meet at dim edges, By nuclei's option,
 *       on the split, filled mask before anything else reads it: the border
 *       between two neighbors redrawn, flooding from bright to dim (the rule
 *       above dimedges, below), but never so that a piece holding a nucleus
 *       goes to the other. The mask is rewritten in place
 *       OK|<pairs of neighbors>|<pixels changed>
 *   dimnear|<mask id>|<32-bit landscape id>|<16-bit nucleus label id or 0>|<share>|<delta>|<range px>|<reach px>|<gap mask id or 0>
 *       Dim area removal stronger near neighbors (always on),
 *       By nuclei's, right after dimtrim on what it left: Dim
 *       area removal again, its share up to delta stronger within range px of
 *       another object (the rule above dimnear, below)
 *       OK|<pixels removed>|<objects changed>|<hex gap level>
 *   isolated|<mask id>|<32-bit landscape id>|<16-bit nucleus label id>|<radius px>
 *       Remove isolated nuclei (the rule at isolated, below): the labels of the
 *       nuclei that neither the mask nor the stain surrounds set to 0 in place,
 *       on a copy the caller made. Radius 0, no nucleus, or too little background
 *       to judge by: nothing changes
 *       OK|<nuclei removed>|<nuclei judged>|<no-cell spots>|<hex cut>
 *   showiso|<mask id>|<16-bit nucleus label id, all>|<16-bit label id, kept>
 *       the nuclei in the first set and not the second as one overlay region on
 *       the mask, ISOLATED_ROI, any earlier one replaced and every other kept;
 *       the painted windows fill it in light red
 *       OK|<pixels>
 *
 * The edge rule. A piece's frame share is its edges on the image's edge over
 * its outline, the outline's other edges counted at pi/4 (a 4-connected
 * boundary overstates a slanted edge by 4/pi on average).
 *   nucleus  a nucleus (a region of the label image) belongs to the piece
 *            holding over half its pixels. A
 *            touching piece is kept when a nucleus it owns lies at least its
 *            margin from the image's edge (the margin fraction of the
 *            nucleus's equivalent radius, never under the floor) and the
 *            frame share is at most the cap. Reasons: none (owns no
 *            nucleus), cut (its nucleus touches the edge), close (inside the
 *            margin), share, ok. Close to the cutoff: a nucleus between half
 *            and twice its margin from the edge
 *   size     no nucleus channel: kept when the piece is at least the area
 *            fraction of the median piece that does not touch the edge (of
 *            every piece, when all touch) and the frame share is at most the
 *            cap. Reasons: small, share, ok. Close: either ratio within 0.8
 *            to 1.25 of its cutoff
 *   all      every touching piece is excluded (reason touch): objects that
 *            are nuclei, where a touch is a cut, or the operator's choice
 *
 * The edge cells given back. A candidate, an extra seed's
 * piece that reaches the image's edge with minPx of the mask, is a nucleus's
 * own cell when its seed reaches the nucleus of its owner (the nucleus whose
 * first flood holds most of the piece) along a path through the flooded
 * objects never darker than EDGE_BACK_DEPTH of the way from the owner's median
 * down to the gaps' level: the seed is undone, each pixel of the piece going
 * back to the cell whose first flood held it, so nothing is flooded again and
 * no border moves. Of a piece given back, the pixels that reach the owner's
 * nucleus only below EDGE_BACK_FLOOR of the way up from the gaps (haze the
 * edge cell's flood carried along the frame) go as an edge cell's pixels do.
 * The owner's median is over its first-flood pixels of the mask outside every
 * candidate; the gaps' level is dim area removal's (gapLevel) on the mask the
 * split cuts; the landscape is the one the seeds were found on and the floods
 * read. A give-back changes only the piece, so it is refused when,
 * on the mask the split draws (each cell less its lines, with the holes it
 * alone encloses, as the fill and then the edge rule see it), a cell it goes
 * to would:
 *   - pass EDGE_BACK_SHARE of its outline on the frame from at or under it: the
 *     edge rule's cap for a cell with a nucleus, so a give-back never makes the
 *     edge rule exclude a whole cell it kept (7 of the scored pairs on
 *     BBBC020, 5 of them scored worse, before this guard);
 *   - enclose alone background outside the piece that was no such hole
 *     before: the fill would fill it, and the cell grow past the piece.
 * Candidates are judged in their seeds' order, each with the pieces given back
 * before it. No cap on a piece's size: of the scored pairs, one loss
 * (4.2 size cutoffs) stood above every win given back (2.8 at most), too few
 * to set one.
 *
 * @CompileStatic; no array subscripts in per-pixel or per-object loops: Groovy 4
 * compiles a[i] to INVOKEDYNAMIC even when static (rulebook). MaximumFinder keeps
 * its direction offsets from the first image it sees, so a new one is made per
 * call. The mask must have no selection (getHistogram reads only inside one).
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.WindowManager
import ij.gui.Overlay
import ij.gui.Roi
import ij.plugin.filter.EDM
import ij.plugin.filter.ThresholdToSelection
import ij.plugin.filter.GaussianBlur
import ij.plugin.filter.MaximumFinder
import ij.plugin.filter.RankFilters
import ij.process.ByteProcessor
import ij.process.FloatProcessor
import ij.process.ImageProcessor
import ij.process.ShortProcessor
import java.nio.ByteBuffer
import java.nio.DoubleBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.nio.ShortBuffer
import java.util.Arrays

@CompileStatic
class FluoroMapSeededSplit {

	static final String ARGS = "fluoromap.split.args"
	static final int NLEV = 65536
	static final byte FG = (byte) 255
	// The nucleus trim: a piece the opening leaves is kept at this share of its region's brightest piece's height
	static final double TRIM_DIM = 0.5d
	// The nucleus split's dark lines (darkLines): a pixel this share of its region's height under the
	// closed landscape is on a line; the disc is this share of the smallest nucleus's radius
	static final double CUT_DEPTH = 0.05d
	static final double CUT_SHARE = 0.5d
	/* The outline measured from the field (steepest): each candidate grown at
	 * OUTLINE_LOW of its height, its pixels' gradient binned by level in steps
	 * of OUTLINE_BIN, a bin counted from OUTLINE_MIN_PX pixels; the share
	 * clamped to OUTLINE_CLAMP_LO..OUTLINE_CLAMP_HI and pulled toward
	 * OUTLINE_FALLBACK (a blurred step's steepest point, half its height) by
	 * n / (n + OUTLINE_PRIOR) for n nuclei measured; a field with none, or no
	 * bin, takes OUTLINE_FALLBACK
	 */
	static final double OUTLINE_LOW = 0.15d
	static final double OUTLINE_BIN = 0.05d
	static final int OUTLINE_MIN_PX = 30
	static final double OUTLINE_CLAMP_LO = 0.2d
	static final double OUTLINE_CLAMP_HI = 0.95d
	static final double OUTLINE_FALLBACK = 0.5d
	static final double OUTLINE_PRIOR = 2.0d
	// The name of the overlay region an edge call draws the excluded pieces as,
	// which the painted windows fill in light red (Thresholding windows.js)
	static final String EDGE_ROI = "FluoroMAP excluded at the edge"
	// The same for the objects a nonuc call removed for their nucleus count
	static final String NONUC_ROI = "FluoroMAP excluded for its nucleus count"
	// The name of the overlay region a shownuc call draws the nuclei as, which
	// the painted windows tint blue under the objects' outlines
	static final String NUCLEI_ROI = "FluoroMAP nuclei"
	// The same for the nuclei an isolated call removed, which they fill in light red
	static final String ISOLATED_ROI = "FluoroMAP isolated nuclei"
	/* Remove isolated nuclei (isolated). All fixed ratios, nothing to tune: the
	 * ring and the opening of the mask in nucleus radii, the share of the ring
	 * the solid mask must cover, how far a no-cell spot stays from every nucleus
	 * in radii, how many widths over the spots' median the cut lies (a width is
	 * their median absolute deviation x ISO_MAD), the most spots read and the most
	 * pixels of each, how many make a yardstick, and the fewest ring pixels a
	 * nucleus is judged on
	 */
	static final double ISO_RING = 0.5d
	static final double ISO_OPEN = 0.5d
	static final double ISO_COVER = 0.5d
	static final double ISO_FAR = 2.0d
	static final double ISO_WIDTHS = 5.0d
	static final double ISO_MAD = 1.4826d
	static final int ISO_SPOTS = 1600
	static final int ISO_ANNULUS = 1024
	static final int ISO_MIN_SPOTS = 50
	static final int ISO_MIN_RING = 10
	// A spot's annulus must be under this share in the solid mask
	static final double ISO_SPOT_SOLID = 0.5d
	// regions' stages for the debug walk: threshold, extent, trim, split, kept
	static final int REGION_STAGES = 5
	/* The nucleus finder's parts (parted): a peak standing at least PEAK_SHARE
	 * of the finding threshold (its level) over the saddle to a brighter one is a nucleus
	 * of its own. What the outlines leave of a candidate is a nucleus
	 * (leftover) where a disc of LEFTOVER_FIT x the field's typical nucleus
	 * radius fits in it.
	 */
	static final double PEAK_SHARE = 1.0d / 3.0d
	static final double LEFTOVER_FIT = 0.85d
	/* The edge cells given back (backToCell), as shares of the owner's median
	 * over the gaps' level: the deepest a seed's path to the owner's nucleus may
	 * dip, and the floor a pixel of a piece given back must reach the nucleus
	 * at (under 1 - the depth, so a seed under it never goes back); and the
	 * frame share no give-back takes a cell past, the edge rule's cap for a cell
	 * with a nucleus (Image processing's SP_EDGE_SHARE_NUC)
	 */
	static final double EDGE_BACK_DEPTH = 0.15d
	static final double EDGE_BACK_FLOOR = 0.3d
	static final double EDGE_BACK_SHARE = 0.25d
	// Dim area removal (dimtrim): the gaps' level is read this many 4-connected
	// steps clear of every object, past the split's one-pixel lines
	static final int DIMTRIM_GAP_PX = 2

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP seeded split (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK"
			if (t[0] == "noise" && t.length == 2) return noise(id(t[1]))
			if (t[0] == "regions" && t.length == 8 && t[7] == "lower")
				return regions(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]), num(t[5]), num(t[6]), true, 0.0d, 0.0d, 0)
			if (t[0] == "regions" && t.length == 9)
				return regions(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]), num(t[5]), num(t[6]), false, num(t[7]), num(t[8]), 0)
			if (t[0] == "regions" && t.length == 10)
				return regions(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]), num(t[5]), num(t[6]), false, num(t[7]), num(t[8]), id(t[9]))
			if (t[0] == "shownuc" && t.length == 3) return shownuc(id(t[1]), id(t[2]), 0)
			if (t[0] == "shownuc" && t.length == 4) return shownuc(id(t[1]), id(t[2]), (int) num(t[3]))
			if (t[0] == "split" && t.length == 14)
				return split(id(t[1]), t[2].trim(), id(t[3]), id(t[4]), num(t[5]), (int) num(t[6]), num(t[7]) != 0.0d, id(t[8]), num(t[9]), num(t[10]), num(t[11]),
					num(t[12]), num(t[13]))
			if (t[0] == "labelmask" && t.length == 3) return labelmask(id(t[1]), id(t[2]))
			if (t[0] == "edge" && t.length == 10)
				return edge(id(t[1]), t[2].trim(), id(t[3]), num(t[4]), num(t[5]), num(t[6]), (int) num(t[7]), num(t[8]), num(t[9]) != 0.0d)
			if (t[0] == "nonuc" && t.length == 5) return nonuc(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]) != 0.0d, false)
			if (t[0] == "nonuc" && t.length == 6) return nonuc(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]) != 0.0d, num(t[5]) != 0.0d)
			if (t[0] == "pieces" && t.length == 2) return pieces(id(t[1]))
			if (t[0] == "pieces" && t.length == 7)
				return pieces(id(t[1]), id(t[2]), id(t[3]), num(t[4]), num(t[5]), (int) num(t[6]))
			if (t[0] == "dimtrim" && t.length == 5) return dimtrim(id(t[1]), id(t[2]), id(t[3]), num(t[4]), 0.0d, 0)
			if (t[0] == "dimtrim" && t.length == 6) return dimtrim(id(t[1]), id(t[2]), id(t[3]), num(t[4]), num(t[5]), 0)
			if (t[0] == "dimtrim" && t.length == 7) return dimtrim(id(t[1]), id(t[2]), id(t[3]), num(t[4]), num(t[5]), id(t[6]))
			if (t[0] == "dimedges" && t.length == 5) return dimedges(id(t[1]), id(t[2]), id(t[3]), num(t[4]))
			if (t[0] == "dimnear" && t.length == 9)
				return dimnear(id(t[1]), id(t[2]), id(t[3]), num(t[4]), num(t[5]), num(t[6]), num(t[7]), id(t[8]))
			if (t[0] == "isolated" && t.length == 5) return isolated(id(t[1]), id(t[2]), id(t[3]), num(t[4]))
			if (t[0] == "showiso" && t.length == 4) return showiso(id(t[1]), id(t[2]), id(t[3]))
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int id(String s) { return (int) Double.parseDouble(s.trim()) }
	static double num(String s) { return Double.parseDouble(s.trim()) }

	static ImagePlus img(int id, String what) {
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) throw new IllegalArgumentException("no image with ID " + id + " (" + what + ")")
		return imp
	}

	// The 0/255 mask of an 8-bit image with no selection; 255 is the object.
	static ByteBuffer maskOf(ImagePlus imp) {
		if (imp.getBitDepth() != 8) throw new IllegalArgumentException(imp.getTitle() + " is not 8-bit")
		if (imp.getRoi() != null) throw new IllegalArgumentException(imp.getTitle() + " has a selection")
		ImageProcessor ip = imp.getProcessor()
		int[] hist = ip.getHistogram()
		if (hist[0] + hist[255] != ip.getWidth() * ip.getHeight())
			throw new IllegalArgumentException(imp.getTitle() + " is not a 0/255 mask")
		return ByteBuffer.wrap((byte[]) ip.getPixels())
	}

	static FloatBuffer floatsOf(ImagePlus imp, int w, int h, String what) {
		ImageProcessor ip = imp.getProcessor()
		if (!(ip instanceof FloatProcessor)) throw new IllegalArgumentException(what + " " + imp.getTitle() + " is not 32-bit")
		if (ip.getWidth() != w || ip.getHeight() != h) throw new IllegalArgumentException(what + " is another size")
		return FloatBuffer.wrap((float[]) ip.getPixels())
	}

	// ---------------------------------------------------------------- noise

	String noise(int aid) {
		ImagePlus imp = img(aid, "noise image")
		ImageProcessor ip = imp.getProcessor()
		if (!(ip instanceof FloatProcessor)) return "ERROR|" + imp.getTitle() + " is not 32-bit"
		int n = ip.getWidth() * ip.getHeight()
		FloatProcessor b = (FloatProcessor) ip.duplicate()
		b.resetRoi()
		new GaussianBlur().blurGaussian(b, 1.0d, 1.0d, 0.0002d)
		FloatBuffer A = FloatBuffer.wrap((float[]) ip.getPixels())
		FloatBuffer B = FloatBuffer.wrap((float[]) b.getPixels())
		FloatBuffer R = FloatBuffer.allocate(n)
		int m = 0
		for (int i = 0; i < n; i++) {
			float d = A.get(i) - B.get(i)
			if (!Float.isNaN(d) && !Float.isInfinite(d)) { R.put(m, d); m++ }
		}
		if (m == 0) return "OK|0"
		double nw = widthOf(R, m)
		/* More than half the image at one level, as a detector's offset or a
		 * background subtraction clips it at 0, gives a width of 0, which no split
		 * can use. The pixels above that level are read then, and alone.
		 */
		if (!(nw > 0.0d)) {
			float low = Float.POSITIVE_INFINITY
			for (int i = 0; i < n; i++) if (A.get(i) < low) low = A.get(i)
			m = 0
			for (int i = 0; i < n; i++) {
				float d = A.get(i) - B.get(i)
				if (!Float.isNaN(A.get(i)) && A.get(i) > low && !Float.isNaN(d) && !Float.isInfinite(d)) { R.put(m, d); m++ }
			}
			if (m > 0) nw = widthOf(R, m)
		}
		return "OK|" + String.format("%a", nw)
	}

	// 1.4826 times the median distance of the first m values from their median (R is overwritten)
	static double widthOf(FloatBuffer R, int m) {
		float med = median(R, m)
		for (int i = 0; i < m; i++) R.put(i, Math.abs(R.get(i) - med))
		return 1.4826d * (double) median(R, m)
	}

	// The median of the first m values (sorts them in place).
	static float median(FloatBuffer R, int m) {
		float[] arr = R.array()
		java.util.Arrays.sort(arr, 0, m)
		if ((m & 1) == 1) return R.get((int) (m / 2))
		return (float) (0.5d * ((double) R.get((int) (m / 2) - 1) + (double) R.get((int) (m / 2))))
	}

	// ---------------------------------------------------------------- shownuc

	// The nuclei of a 16-bit label image as one overlay region on the mask,
	// NUCLEI_ROI, any earlier one replaced and every other region kept; a line
	// between two that touch, so each shows as its own. The painted windows tint it.
	// minPx over 0: only the nuclei that end in an object (nucleiHeld).
	String shownuc(int mid, int nucId, int minPx) {
		ImagePlus mimp = img(mid, "mask")
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		ShortBuffer NU = shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels")
		IntBuffer L = IntBuffer.allocate(n)
		int k = 0
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			L.put(i, v)
			if (v > k) k = v
		}
		if (minPx > 0 && k > 0) k = nucleiHeld(maskOf(mimp), L, k, minPx, w, n)
		ByteProcessor ex = new ByteProcessor(w, h)
		drawPieces(L, ByteBuffer.wrap((byte[]) ex.getPixels()), w, h)
		Overlay ov = mimp.getOverlay()
		if (ov != null) {
			int r = ov.getIndex(NUCLEI_ROI)
			while (r >= 0) { ov.remove(r); r = ov.getIndex(NUCLEI_ROI) }
		}
		if (k > 0) {
			ex.setThreshold(255.0d, 255.0d, ImageProcessor.NO_LUT_UPDATE)
			Roi roi = new ThresholdToSelection().convert(ex)
			if (roi != null) {
				roi.setName(NUCLEI_ROI)
				if (ov == null) ov = new Overlay()
				ov.add(roi)
			}
		}
		mimp.setOverlay(ov != null && ov.size() > 0 ? ov : null)
		return "OK|" + k
	}

	/* L's labels 1..k less each nucleus without over half its pixels in M's 8-connected
	 * objects of at least minPx pixels, the objects the size gate keeps. Returns the
	 * highest label left, 0 with none.
	 */
	static int nucleiHeld(ByteBuffer M, IntBuffer L, int k, int minPx, int w, int n) {
		IntBuffer C = IntBuffer.allocate(n)
		int c = labelComponents(M, C, IntBuffer.allocate(n), w, n)
		IntBuffer AREA = IntBuffer.allocate(c + 1)
		for (int i = 0; i < n; i++) {
			int o = C.get(i)
			if (o > 0) AREA.put(o, AREA.get(o) + 1)
		}
		IntBuffer ALL = IntBuffer.allocate(k + 1)
		IntBuffer HELD = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int v = L.get(i)
			if (v == 0) continue
			ALL.put(v, ALL.get(v) + 1)
			int o = C.get(i)
			if (o > 0 && AREA.get(o) >= minPx) HELD.put(v, HELD.get(v) + 1)
		}
		int top = 0
		for (int i = 0; i < n; i++) {
			int v = L.get(i)
			if (v == 0) continue
			if (2 * HELD.get(v) > ALL.get(v)) {
				if (v > top) top = v
			} else L.put(i, 0)
		}
		return top
	}

	// ---------------------------------------------------------------- split

	String split(int mid, String mode, int lid, int sid, double prom, int minPx, boolean keepSeedless, int linesId, double farPx,
			double nw, double lam, double lamReach, double lobePx) {
		boolean nuc = mode == "nuclei-change"
		// cellpose-change: Cellpose's cells seed, and lam is kappa (the head)
		boolean cp = mode == "cellpose-change"
		if (!nuc && !cp) return "ERROR|unknown mode [" + mode + "]"
		if (!(nw > 0.0d && lam > 0.0d)) return "ERROR|" + mode + " needs a noise width and a lambda over 0"
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		ByteBuffer Lines = null
		ImagePlus limp = null
		if (linesId != 0) {
			limp = img(linesId, "lines")
			if (limp.getBitDepth() != 8 || limp.getWidth() != w || limp.getHeight() != h)
				return "ERROR|the lines image must be 8-bit and the mask's size"
			Lines = ByteBuffer.wrap((byte[]) limp.getProcessor().getPixels())
		}

		// the objects as they come in, and their areas: the counts reported
		// are of objects at least minPx, the ones the size gate after keeps
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int nIn = labelComponents(M, C, q, w, n)
		q = null
		IntBuffer cArea = IntBuffer.allocate(nIn + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) cArea.put(c, cArea.get(c) + 1) }

		// the seeds, and D, the domain flooded: the objects with their holes filled
		IntBuffer L = IntBuffer.allocate(n)
		ByteBuffer D = M
		int seeds = 0
		// nuclei-change's landscape, flooded by propagate instead of by levels
		FloatBuffer CV = null
		// nuclei-change's labels, the highest, and which of them seed
		ShortBuffer SN = null
		int seedTop = 0
		ByteBuffer seedIn = null
		ImagePlus simp = img(sid, cp ? "Cellpose labels" : "nucleus labels")
		if (simp.getBitDepth() != 16 || simp.getWidth() != w || simp.getHeight() != h)
			return "ERROR|the " + (cp ? "Cellpose" : "nucleus") + " label image must be 16-bit and the mask's size"
		ShortBuffer S = ShortBuffer.wrap((short[]) simp.getProcessor().getPixels())
		SN = S
		// seeded and flooded over the objects with their holes filled, so a
		// nucleus in a ring's hole seeds the ring and its flood crosses the
		// hole to reach it. A nucleus the filled objects reach seeds WHOLE,
		// its pixels outside them added to the flood (a
		// cell mask can miss part of its own nucleus, and the seed was cut
		// to the mask); the pieces are the mask's own pixels and the nuclei
		// that touch them (below)
		D = filled(M, w, h)
		for (int i = 0; i < n; i++) {
			int v = S.get(i) & 0xffff
			if (v > seedTop) seedTop = v
		}
		seedIn = ByteBuffer.allocate(seedTop + 1)
		// cellpose-change's mask pixels, those no seed covers, and its lambda off the seeds
		int maskPx = 0, leftPx = 0
		if (cp) {
			seeds = cellposeSeeds(S, D, L, seedIn, seedTop, w, h)
			for (int i = 0; i < n; i++) {
				if (M.get(i) != FG) continue
				maskPx++
				if (L.get(i) == 0) leftPx++
			}
			double r = seedRadius(L, seedTop, n)
			lam = r > 0.0d ? (lam / r) * (lam / r) : 0.0d
		} else {
			for (int i = 0; i < n; i++) {
				int v = S.get(i) & 0xffff
				if (v > 0 && D.get(i) == FG && seedIn.get(v) == (byte) 0) { seedIn.put(v, (byte) 1); seeds++ }
			}
			for (int i = 0; i < n; i++) {
				int v = S.get(i) & 0xffff
				if (v > 0 && seedIn.get(v) != (byte) 0) { L.put(i, v); D.put(i, FG) }
			}
		}
		CV = floatsOf(img(lid, "landscape"), w, h, "the landscape")

		// the edge cells' rule needs the nuclei's own seeds again after the flood
		boolean edgeCells = nuc && prom > 0.0d
		IntBuffer L0 = null
		if (edgeCells) {
			L0 = IntBuffer.allocate(n)
			for (int i = 0; i < n; i++) L0.put(i, L.get(i))
		}
		// cellpose-change with no seed in the mask floods nothing: every object holds none
		if (!cp || seeds > 0) changeFlood(D, L, CV, nw, lam, lamReach, lobePx, w, h)
		// cellpose-change's pieces are the mask's own pixels: the filled holes go again
		int givenPx = 0
		if (cp) {
			for (int i = 0; i < n; i++) if (M.get(i) != FG) L.put(i, 0)
			int inMask = 0
			for (int i = 0; i < n; i++) if (M.get(i) == FG && L.get(i) > 0) inMask++
			givenPx = inMask - (maskPx - leftPx)
		}
		/* Only the mask's own pixels keep a label, and a seeding nucleus's
		 * where it touches its piece: in the mask, or 8-next to a mask pixel
		 * of its own label. The filled holes go again, and so does a nucleus
		 * floating in a ring's hole, or Cell separation would find it alone.
		 */
		if (nuc) {
			ByteBuffer touch = ByteBuffer.allocate(seedTop + 1)
			for (int i = 0; i < n; i++) {
				int v = SN.get(i) & 0xffff
				if (v == 0 || seedIn.get(v) == (byte) 0 || touch.get(v) != (byte) 0) continue
				if (M.get(i) == FG) { touch.put(v, (byte) 1); continue }
				int y = Math.floorDiv(i, w), x = i - y * w
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						int j = yy * w + xx
						if (M.get(j) == FG && L.get(j) == v) touch.put(v, (byte) 1)
					}
				}
			}
			for (int i = 0; i < n; i++) {
				if (M.get(i) == FG) continue
				int v = SN.get(i) & 0xffff
				boolean keepNuc = v > 0 && seedIn.get(v) != (byte) 0 && touch.get(v) != (byte) 0
				if (!keepNuc) L.put(i, 0)
			}
		}
		/* CELLS AT THE IMAGE EDGE WITH NO NUCLEUS IN IT:
		 * every pixel of an object holding a nucleus joins one, so a cell whose
		 * nucleus is outside the image was flooded from its neighbour's. The
		 * landscape's maxima at the prominence, in the filled objects and at least farPx from every seeding nucleus, seed a
		 * second flood beside the nuclei; a piece one of them grows that reaches
		 * the image's edge and has minPx of the mask is a cell of its own (or
		 * removed, when seedless objects are), unless it is a nucleus's own cell
		 * and goes back (the head's The edge cells given back); the rest stays
		 * the nuclei's.
		 */
		int edgeN = 0
		if (edgeCells) {
			// the edge cells flood at the reach lambda (changeFlood), when there is one
			edgeN = edgeCellsOf(M, D, L, L0, img(lid, "landscape"), prom, farPx, minPx, keepSeedless, seedTop, w, h,
				CV, nw, lamReach > 0.0d ? lamReach : lam)
		}
		L0 = null

		// objects with no seed: kept whole, or (a nucleus method, asked) removed
		int nextLab = 0
		for (int i = 0; i < n; i++) if (L.get(i) > nextLab) nextLab = L.get(i)
		int removed = 0
		int seedlessKept = 0
		IntBuffer seedless = IntBuffer.allocate(nIn + 1)   // component -> its new label, or -1 removed
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || L.get(i) != 0) continue
			int c = C.get(i)
			int s = seedless.get(c)
			if (s == 0) {
				if (!keepSeedless) { s = -1; if (cArea.get(c) >= minPx) removed++ }
				else { nextLab++; s = nextLab; if (cArea.get(c) >= minPx) seedlessKept++ }
				seedless.put(c, s)
			}
			L.put(i, s > 0 ? s : 0)
		}
		// an edge cell removed as seedless was marked -1, so it is not counted
		// as an object with no seed above; it is background from here, as are
		// the pixels a piece given back left out under its floor
		if (edgeCells) {
			for (int i = 0; i < n; i++) if (L.get(i) < 0) L.put(i, 0)
		}

		// small pieces into their neighbours, never a nucleus's piece into
		// another's: labels 1..seedTop are the seeding nuclei's own pieces, the
		// edge cells' and the seedless objects' lie above
		IntBuffer parent = IntBuffer.allocate(nextLab + 1)
		for (int k = 0; k <= nextLab; k++) parent.put(k, k)
		ByteBuffer nucOf = ByteBuffer.allocate(nextLab + 1)
		for (int v = 1; v <= Math.min(seedTop, nextLab); v++) nucOf.put(v, seedIn.get(v))
		int merged = minPx > 0 ? mergeSmall(L, parent, w, h, nextLab, minPx, nucOf) : 0

		// render: pieces, less a line on the lower label's side
		int fg = 0
		for (int i = 0; i < n; i++) {
			int a = root(parent, L.get(i))
			L.put(i, a)
		}
		// pieces joined: always 0; the answer keeps its field
		int joined = 0
		IntBuffer firstLab = IntBuffer.allocate(nIn + 1)
		ByteBuffer multi = ByteBuffer.allocate(nIn + 1)
		ByteBuffer pieceSeen = ByteBuffer.allocate(nextLab + 1)
		int pieces = 0
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			boolean line = false
			if (a > 0) {
				int y = Math.floorDiv(i, w), x = i - y * w
				for (int dy = -1; dy <= 1 && !line; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						if (L.get(yy * w + xx) > a) { line = true; break }
					}
				}
				int c = C.get(i)
				int f = firstLab.get(c)
				if (f == 0) firstLab.put(c, a)
				else if (f != a) multi.put(c, (byte) 1)
				if (pieceSeen.get(a) == (byte) 0) { pieceSeen.put(a, (byte) 1); pieces++ }
			}
			boolean on = a > 0 && !line
			M.put(i, on ? FG : (byte) 0)
			if (Lines != null) Lines.put(i, line ? FG : (byte) 0)
		}
		int nSplit = 0
		for (int c = 1; c <= nIn; c++) if (multi.get(c) != (byte) 0 && cArea.get(c) >= minPx) nSplit++
		mimp.updateAndDraw()
		if (limp != null) limp.updateAndDraw()
		String ans = "OK|" + nIn + "|" + pieces + "|" + nSplit + "|" + seeds + "|" + merged + "|" + removed + "|" + joined + "|" + edgeN
		if (cp) ans = ans + "|" + seedlessKept + "|" + maskPx + "|" + leftPx + "|" + givenPx
		return ans
	}

	/* cellpose-change's seeds (the head's cellpose-change): each label of S cut
	 * to D, the mask's objects with their holes filled, and of what is left its
	 * largest 4-connected piece, the first in raster order on a tie, written
	 * into L under its own label; seedIn marks the labels that seed. Returns
	 * their count.
	 */
	static int cellposeSeeds(ShortBuffer S, ByteBuffer D, IntBuffer L, ByteBuffer seedIn, int seedTop, int w, int h) {
		int n = w * h
		IntBuffer P = IntBuffer.allocate(n)          // pixel -> its piece, 1..k
		IntBuffer q = IntBuffer.allocate(n)
		IntBuffer best = IntBuffer.allocate(seedTop + 1)
		IntBuffer bestSize = IntBuffer.allocate(seedTop + 1)
		int k = 0
		for (int i = 0; i < n; i++) {
			int v = S.get(i) & 0xffff
			if (v == 0 || D.get(i) != FG || P.get(i) != 0) continue
			k++
			int head = 0, tail = 0
			P.put(i, k)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int y = Math.floorDiv(j, w), x = j - y * w
				for (int t = 0; t < 4; t++) {
					int m
					if (t == 0) { if (x == 0) continue; m = j - 1 }
					else if (t == 1) { if (x == w - 1) continue; m = j + 1 }
					else if (t == 2) { if (y == 0) continue; m = j - w }
					else { if (y == h - 1) continue; m = j + w }
					if (P.get(m) != 0 || D.get(m) != FG || (S.get(m) & 0xffff) != v) continue
					P.put(m, k)
					q.put(tail++, m)
				}
			}
			if (tail > bestSize.get(v)) { bestSize.put(v, tail); best.put(v, k) }
		}
		int seeds = 0
		for (int v = 1; v <= seedTop; v++) if (best.get(v) > 0) { seedIn.put(v, (byte) 1); seeds++ }
		for (int i = 0; i < n; i++) {
			int p = P.get(i)
			if (p == 0) continue
			int v = S.get(i) & 0xffff
			if (best.get(v) == p) L.put(i, v)
		}
		return seeds
	}

	/* The median seed's equivalent radius, sqrt(area / pi) in pixels, over the
	 * labels 1..seedTop of L (cellposeSeeds), the two middle ones averaged for an
	 * even count. 0 with none.
	 */
	static double seedRadius(IntBuffer L, int seedTop, int n) {
		IntBuffer area = IntBuffer.allocate(seedTop + 1)
		for (int i = 0; i < n; i++) { int v = L.get(i); if (v > 0) area.put(v, area.get(v) + 1) }
		int m = 0
		for (int v = 1; v <= seedTop; v++) if (area.get(v) > 0) m++
		if (m == 0) return 0.0d
		FloatBuffer R = FloatBuffer.allocate(m)
		int at = 0
		for (int v = 1; v <= seedTop; v++) if (area.get(v) > 0) { R.put(at, (float) area.get(v)); at++ }
		double med = (double) median(R, m)
		return Math.sqrt(med / Math.PI)
	}

	/* The edge cells of the nucleus flood (split's CELLS AT THE IMAGE EDGE WITH
	 * NO NUCLEUS IN IT). L holds the nuclei's flood, L0 its seeds alone, CV the
	 * landscape land holds: the second flood is propagate on CV at nw and lam,
	 * as the first. A candidate that is a nucleus's own cell goes back
	 * (backToCell), its pixels keeping their first-flood labels but for those
	 * under its floor; each pixel of an edge cell, and each such pixel under a
	 * floor, gets a label above seedTop in L, or -1 when seedless objects are
	 * removed. Returns the count of edge cells.
	 */
	static int edgeCellsOf(ByteBuffer M, ByteBuffer D, IntBuffer L, IntBuffer L0, ImagePlus land,
			double prom, double farPx, int minPx, boolean keepSeedless, int seedTop, int w, int h,
			FloatBuffer CV, double nw, double lam) {
		int n = w * h
		FloatProcessor fc = (FloatProcessor) land.getProcessor().duplicate()
		fc.resetRoi()
		ByteProcessor pts = new MaximumFinder().findMaxima(fc, prom, ImageProcessor.NO_THRESHOLD, MaximumFinder.SINGLE_POINTS, false, false)
		ByteBuffer P = ByteBuffer.wrap((byte[]) pts.getPixels())
		// the distance from every pixel to the nearest seeding nucleus
		ByteProcessor away = new ByteProcessor(w, h)
		ByteBuffer A = ByteBuffer.wrap((byte[]) away.getPixels())
		for (int i = 0; i < n; i++) A.put(i, L0.get(i) > 0 ? (byte) 0 : FG)
		FloatBuffer E = FloatBuffer.wrap((float[]) new EDM().makeFloatEDM(away, 0, false).getPixels())
		IntBuffer L2 = IntBuffer.allocate(n)
		int k = 0
		for (int i = 0; i < n; i++) {
			int v = L0.get(i)
			L2.put(i, v)
			if (v == 0 && P.get(i) == FG && D.get(i) == FG && (double) E.get(i) >= farPx) { k++; L2.put(i, seedTop + k) }
		}
		if (k == 0) return 0
		// each extra seed's pixel
		IntBuffer seedAt = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int e = L2.get(i) - seedTop; if (e > 0) seedAt.put(e, i) }
		propagate(D, L2, CV, nw, lam, w, h)
		// each extra seed's piece in the mask: its area and whether it reaches the image's edge
		IntBuffer area = IntBuffer.allocate(k + 1)
		ByteBuffer edge = ByteBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int e = L2.get(i) - seedTop
			if (e <= 0 || M.get(i) != FG) continue
			area.put(e, area.get(e) + 1)
			int y = Math.floorDiv(i, w), x = i - y * w
			if (x == 0 || y == 0 || x == w - 1 || y == h - 1) edge.put(e, (byte) 1)
		}
		// the candidates, numbered 1..nc, and those that go back
		IntBuffer ci = IntBuffer.allocate(k + 1)
		int nc = 0
		for (int e = 1; e <= k; e++) if (edge.get(e) != (byte) 0 && area.get(e) >= minPx) { nc++; ci.put(e, nc) }
		if (nc == 0) return 0
		ByteBuffer OUT = ByteBuffer.allocate(n)
		IntBuffer back = backToCell(M, D, L, L0, L2, seedAt, ci, nc, k, seedTop, CV, keepSeedless, OUT, w, h)
		// the rest are edge cells; a piece given back has its pixels under the floor go as one's
		ByteBuffer hasOut = ByteBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) if (OUT.get(i) != (byte) 0) hasOut.put(L2.get(i) - seedTop, (byte) 1)
		IntBuffer lab = IntBuffer.allocate(k + 1)
		int cells = 0
		for (int e = 1; e <= k; e++) {
			if (ci.get(e) == 0 || (back.get(e) > 0 && hasOut.get(e) == (byte) 0)) continue
			cells++
			lab.put(e, keepSeedless ? seedTop + cells : -1)
		}
		for (int i = 0; i < n; i++) {
			int e = L2.get(i) - seedTop
			if (e <= 0 || M.get(i) != FG || lab.get(e) == 0) continue
			if (back.get(e) == 0 || OUT.get(i) != (byte) 0) L.put(i, lab.get(e))
		}
		return cells
	}

	/* The edge cells given back (the head's The edge cells given back): which
	 * candidates of edgeCellsOf (ci, numbered 1..nc) go back. L holds the first
	 * flood, L0 the nuclei's own seeds, L2 the second flood (an extra seed's
	 * label above seedTop), seedAt each extra seed's pixel, V the landscape the
	 * seeds were found on. Returns each given-back
	 * candidate's owner (0 for none); OUT marks the given-back pieces' pixels
	 * under the floor.
	 */
	static IntBuffer backToCell(ByteBuffer M, ByteBuffer D, IntBuffer L, IntBuffer L0, IntBuffer L2, IntBuffer seedAt, IntBuffer ci, int nc,
			int k, int seedTop, FloatBuffer V, boolean keepSeedless, ByteBuffer OUT, int w, int h) {
		int n = w * h
		IntBuffer own = IntBuffer.allocate(k + 1)
		ByteBuffer inCand = ByteBuffer.allocate(n)
		IntBuffer owner = edgeOwners(M, L, L2, ci, nc, seedTop, n, inCand)
		IntBuffer start = IntBuffer.allocate(seedTop + 2)
		FloatBuffer S = ownerValues(M, L, V, inCand, owner, nc, seedTop, n, start)
		// A mask with no gap wide enough to read gives no level, and "med > NaN" is
		// true under @CompileStatic: the image's low end then, as dimnear reads it
		double gap = gapLevel(M, V, w, h)
		if (Double.isNaN(gap)) gap = nearFifth(V, n)
		if (Double.isNaN(gap)) return own
		// the cells as the shipped rule left them: every candidate out, or a cell of its own
		int outV = keepSeedless ? Integer.MAX_VALUE : -1
		IntBuffer LT = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) LT.put(i, inCand.get(i) != (byte) 0 ? outV : L.get(i))
		ByteBuffer ENC = ByteBuffer.allocate(n)
		ByteBuffer SEEN = ByteBuffer.allocate(n)
		ByteBuffer HO = ByteBuffer.allocate(n)
		ByteBuffer BG = ByteBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		IntBuffer box = IntBuffer.allocate(4)
		IntBuffer recv = IntBuffer.allocate(seedTop + 1)
		ByteBuffer isRecv = ByteBuffer.allocate(seedTop + 1)
		for (int e = 1; e <= k; e++) {
			int c = ci.get(e)
			if (c == 0) continue
			int o = owner.get(c)
			if (o == 0 || start.get(o + 1) == start.get(o)) continue
			double med = sortedMedian(S, start.get(o), start.get(o + 1))
			if (!(med > gap)) continue
			double floor = gap + EDGE_BACK_FLOOR * (med - gap)
			DoubleBuffer best = widest(V, D, L0, o, floor, w, h)
			if (!(best.get(seedAt.get(e)) > med - EDGE_BACK_DEPTH * (med - gap))) continue
			int nr = receivers(L, L2, M, best, floor, e, seedTop, n, recv, isRecv)
			if (nr == 0) continue
			box.put(0, h); box.put(1, 0); box.put(2, w); box.put(3, 0)
			for (int j = 0; j < nr; j++) boxAdd(LT, L2, M, recv.get(j), e, seedTop, w, h, box)
			boolean give = judged(LT, L, L2, M, best, floor, e, seedTop, keepSeedless, recv, nr, box, BG, ENC, SEEN, HO, q, w, h)
			for (int i = 0; i < n; i++) {
				if (L2.get(i) - seedTop != e || M.get(i) != FG) continue
				if (!give) LT.put(i, outV)
				else if (!(best.get(i) >= floor)) OUT.put(i, FG)
			}
			if (give) own.put(e, o)
		}
		return own
	}

	// Each candidate's owner (by number 1..nc): the commonest first-flood
	// nucleus label over its mask pixels, which inCand marks
	static IntBuffer edgeOwners(ByteBuffer M, IntBuffer L, IntBuffer L2, IntBuffer ci, int nc, int seedTop, int n, ByteBuffer inCand) {
		int top1 = seedTop + 1
		IntBuffer votes = IntBuffer.allocate((nc + 1) * top1)
		for (int i = 0; i < n; i++) {
			int e = L2.get(i) - seedTop
			if (e <= 0 || M.get(i) != FG || ci.get(e) == 0) continue
			inCand.put(i, (byte) 1)
			int v = L.get(i)
			if (v > 0 && v <= seedTop) { int b = ci.get(e) * top1 + v; votes.put(b, votes.get(b) + 1) }
		}
		IntBuffer owner = IntBuffer.allocate(nc + 1)
		for (int c = 1; c <= nc; c++) {
			int o = 0
			for (int v = 1; v <= seedTop; v++) if (votes.get(c * top1 + v) > (o == 0 ? 0 : votes.get(c * top1 + o))) o = v
			owner.put(c, o)
		}
		return owner
	}

	// The owners' values of V over their first-flood pixels of the mask outside
	// every candidate, gathered by label: owner v's from start[v] to start[v + 1]
	static FloatBuffer ownerValues(ByteBuffer M, IntBuffer L, FloatBuffer V, ByteBuffer inCand, IntBuffer owner, int nc, int seedTop, int n, IntBuffer start) {
		ByteBuffer isOwner = ByteBuffer.allocate(seedTop + 1)
		for (int c = 1; c <= nc; c++) if (owner.get(c) > 0) isOwner.put(owner.get(c), (byte) 1)
		for (int i = 0; i < n; i++) {
			int v = L.get(i)
			if (v > 0 && v <= seedTop && isOwner.get(v) != (byte) 0 && M.get(i) == FG && inCand.get(i) == (byte) 0 && !Float.isNaN(V.get(i)))
				start.put(v + 1, start.get(v + 1) + 1)
		}
		for (int v = 1; v <= seedTop + 1; v++) start.put(v, start.get(v) + start.get(v - 1))
		FloatBuffer S = FloatBuffer.allocate(Math.max(1, start.get(seedTop + 1)))
		IntBuffer at = IntBuffer.allocate(seedTop + 1)
		for (int v = 0; v <= seedTop; v++) at.put(v, start.get(v))
		for (int i = 0; i < n; i++) {
			int v = L.get(i)
			if (v > 0 && v <= seedTop && isOwner.get(v) != (byte) 0 && M.get(i) == FG && inCand.get(i) == (byte) 0 && !Float.isNaN(V.get(i))) {
				S.put(at.get(v), V.get(i))
				at.put(v, at.get(v) + 1)
			}
		}
		return S
	}

	// The cells candidate e's kept pixels (best at the floor or above) go back
	// to, their first-flood labels, into recv in the order met; returns how many
	static int receivers(IntBuffer L, IntBuffer L2, ByteBuffer M, DoubleBuffer best, double floor, int e, int seedTop, int n, IntBuffer recv, ByteBuffer isRecv) {
		int nr = 0
		for (int i = 0; i < n; i++) {
			if (L2.get(i) - seedTop != e || M.get(i) != FG || !(best.get(i) >= floor)) continue
			int r = L.get(i)
			if (r > 0 && r <= seedTop && isRecv.get(r) == (byte) 0) { isRecv.put(r, (byte) 1); recv.put(nr, r); nr++ }
		}
		for (int j = 0; j < nr; j++) isRecv.put(recv.get(j), (byte) 0)
		return nr
	}

	/* Candidate e put back into LT (its kept pixels to their first-flood
	 * labels, the rest left out) when no cell it goes to would, on the mask the
	 * split draws (BG, bgMap's), pass EDGE_BACK_SHARE of its outline on the
	 * frame from at or under it, nor enclose alone background outside the
	 * piece that was no such hole before (ENC). Returns whether it goes back;
	 * LT is left with it put back either way (backToCell takes it out again
	 * when not).
	 */
	static boolean judged(IntBuffer LT, IntBuffer L, IntBuffer L2, ByteBuffer M, DoubleBuffer best, double floor, int e, int seedTop, boolean keepSeedless,
			IntBuffer recv, int nr, IntBuffer box, ByteBuffer BG, ByteBuffer ENC, ByteBuffer SEEN, ByteBuffer HO, IntBuffer q, int w, int h) {
		int n = w * h
		bgMap(LT, M, keepSeedless, box, BG, w, h)
		clearBox(ENC, box, w)
		holesOf(LT, M, keepSeedless, BG, 0, box, null, SEEN, q, w, L2, seedTop, e, ENC)
		DoubleBuffer sh0 = DoubleBuffer.allocate(nr)
		for (int j = 0; j < nr; j++) {
			holesOf(LT, M, keepSeedless, BG, recv.get(j), box, null, SEEN, q, w, L2, seedTop, e, HO)
			sh0.put(j, shareOf(LT, BG, recv.get(j), box, HO, w, h))
			clearBox(HO, box, w)
		}
		for (int i = 0; i < n; i++) {
			if (L2.get(i) - seedTop == e && M.get(i) == FG && best.get(i) >= floor) LT.put(i, L.get(i))
		}
		bgMap(LT, M, keepSeedless, box, BG, w, h)
		boolean give = true
		for (int j = 0; j < nr && give; j++) {
			int fresh = holesOf(LT, M, keepSeedless, BG, recv.get(j), box, ENC, SEEN, q, w, L2, seedTop, e, HO)
			double sh = shareOf(LT, BG, recv.get(j), box, HO, w, h)
			clearBox(HO, box, w)
			if (fresh > 0 || (sh > EDGE_BACK_SHARE && !(sh0.get(j) > EDGE_BACK_SHARE))) give = false
		}
		return give
	}

	// box (first row, last row + 1, first column, last column + 1) grown round
	// label o of LT and candidate e's mask pixels, 1 px round them, in the image
	static void boxAdd(IntBuffer LT, IntBuffer L2, ByteBuffer M, int o, int e, int seedTop, int w, int h, IntBuffer box) {
		int n = w * h
		int y0 = h, y1 = 0, x0 = w, x1 = 0
		for (int i = 0; i < n; i++) {
			if (LT.get(i) != o && (L2.get(i) - seedTop != e || M.get(i) != FG)) continue
			int y = Math.floorDiv(i, w), x = i - y * w
			if (y < y0) y0 = y
			if (y + 1 > y1) y1 = y + 1
			if (x < x0) x0 = x
			if (x + 1 > x1) x1 = x + 1
		}
		box.put(0, Math.min(box.get(0), Math.max(0, y0 - 1)))
		box.put(1, Math.max(box.get(1), Math.min(h, y1 + 1)))
		box.put(2, Math.min(box.get(2), Math.max(0, x0 - 1)))
		box.put(3, Math.max(box.get(3), Math.min(w, x1 + 1)))
	}

	// The label the split will draw pixel i of LT with: 0 for out (-1) or
	// unlabelled background; an unlabelled mask pixel kept as a cell of its own
	// (keepSeedless) above every label
	static int drawnAs(IntBuffer LT, ByteBuffer M, boolean keepSeedless, int i) {
		int v = LT.get(i)
		if (v == 0 && keepSeedless && M.get(i) == FG) return Integer.MAX_VALUE
		return v < 0 ? 0 : v
	}

	// BG 1 on box's background in the mask the split will draw from LT: no
	// label, or a line pixel (an 8-neighbour drawn with a higher label); 0 on
	// the rest of the box
	static void bgMap(IntBuffer LT, ByteBuffer M, boolean keepSeedless, IntBuffer box, ByteBuffer BG, int w, int h) {
		for (int y = box.get(0); y < box.get(1); y++) {
			for (int x = box.get(2); x < box.get(3); x++) {
				int i = y * w + x
				int a = drawnAs(LT, M, keepSeedless, i)
				boolean bg = a == 0
				for (int dy = -1; dy <= 1 && !bg; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						if (drawnAs(LT, M, keepSeedless, yy * w + xx) > a) { bg = true; break }
					}
				}
				BG.put(i, bg ? (byte) 1 : (byte) 0)
			}
		}
	}

	// Pixel i of cell o as the split will draw it (BG its background), with
	// HO, the holes it alone encloses
	static boolean inCell(IntBuffer LT, ByteBuffer BG, int o, ByteBuffer HO, int i) {
		if (HO.get(i) != (byte) 0) return true
		return LT.get(i) == o && BG.get(i) == (byte) 0
	}

	// edge's frame share of cell o (inCell), every pixel of it inside box
	static double shareOf(IntBuffer LT, ByteBuffer BG, int o, IntBuffer box, ByteBuffer HO, int w, int h) {
		int fe = 0, oe = 0
		for (int y = box.get(0); y < box.get(1); y++) {
			for (int x = box.get(2); x < box.get(3); x++) {
				int i = y * w + x
				if (!inCell(LT, BG, o, HO, i)) continue
				if (x == 0) fe++; else if (!inCell(LT, BG, o, HO, i - 1)) oe++
				if (x == w - 1) fe++; else if (!inCell(LT, BG, o, HO, i + 1)) oe++
				if (y == 0) fe++; else if (!inCell(LT, BG, o, HO, i - w)) oe++
				if (y == h - 1) fe++; else if (!inCell(LT, BG, o, HO, i + w)) oe++
			}
		}
		double per = (double) fe + Math.PI / 4.0d * (double) oe
		return per > 0.0d ? (double) fe / per : 0.0d
	}

	static void clearBox(ByteBuffer B, IntBuffer box, int w) {
		for (int y = box.get(0); y < box.get(1); y++) for (int x = box.get(2); x < box.get(3); x++) B.put(y * w + x, (byte) 0)
	}

	// SEEN 1 on the background (BG) of box 4-connected to its border; returns
	// how many, listed first in q
	static int openFrom(ByteBuffer BG, IntBuffer box, ByteBuffer SEEN, IntBuffer q, int w) {
		int y0 = box.get(0), y1 = box.get(1), x0 = box.get(2), x1 = box.get(3)
		int tail = 0
		for (int y = y0; y < y1; y++) {
			for (int x = x0; x < x1; x++) {
				if (y != y0 && y != y1 - 1 && x != x0 && x != x1 - 1) continue
				int i = y * w + x
				if (SEEN.get(i) == (byte) 0 && BG.get(i) != (byte) 0) { SEEN.put(i, (byte) 1); q.put(tail, i); tail++ }
			}
		}
		int head = 0
		while (head < tail) {
			int j = q.get(head)
			head++
			int y = Math.floorDiv(j, w), x = j - y * w
			for (int d = 0; d < 4; d++) {
				int u = d == 0 ? (x > x0 ? j - 1 : -1) : d == 1 ? (x < x1 - 1 ? j + 1 : -1) : d == 2 ? (y > y0 ? j - w : -1) : (y < y1 - 1 ? j + w : -1)
				if (u < 0 || SEEN.get(u) != (byte) 0 || BG.get(u) == (byte) 0) continue
				SEEN.put(u, (byte) 1)
				q.put(tail, u)
				tail++
			}
		}
		return tail
	}

	/* The holes cell o alone encloses in box (o 0: any one cell), marked in
	 * HO: each 4-connected part of the background (BG, bgMap's) not open to
	 * the box's border whose drawn 8-neighbours are all o, the hole of one piece
	 * the fill fills. With ENC (the holes before), returns the pixels of those
	 * holes that hold background outside candidate e and were no hole before
	 * (a hole the piece closed); 0 without. SEEN is left 0 in the box.
	 */
	static int holesOf(IntBuffer LT, ByteBuffer M, boolean keepSeedless, ByteBuffer BG, int o, IntBuffer box, ByteBuffer ENC, ByteBuffer SEEN, IntBuffer q, int w,
			IntBuffer L2, int seedTop, int e, ByteBuffer HO) {
		int y0 = box.get(0), y1 = box.get(1), x0 = box.get(2), x1 = box.get(3)
		int open = openFrom(BG, box, SEEN, q, w)
		int found = 0
		for (int y = y0; y < y1; y++) {
			for (int x = x0; x < x1; x++) {
				int i = y * w + x
				if (SEEN.get(i) != (byte) 0 || BG.get(i) == (byte) 0) continue
				int head = open, tail = open
				boolean alone = true, fresh = false
				int one = o
				SEEN.put(i, (byte) 2)
				q.put(tail, i)
				tail++
				while (head < tail) {
					int j = q.get(head)
					head++
					if (ENC != null && ENC.get(j) == (byte) 0 && (L2.get(j) - seedTop != e || M.get(j) != FG)) fresh = true
					int jy = Math.floorDiv(j, w), jx = j - jy * w
					for (int dy = -1; dy <= 1; dy++) {
						int yy = jy + dy
						if (yy < y0 || yy >= y1) continue
						for (int dx = -1; dx <= 1; dx++) {
							int xx = jx + dx
							if (xx < x0 || xx >= x1 || (dx == 0 && dy == 0)) continue
							int u = yy * w + xx
							if (BG.get(u) == (byte) 0) {
								int d = drawnAs(LT, M, keepSeedless, u)
								if (one == 0) one = d
								else if (d != one) alone = false
								continue
							}
							if ((dx == 0 || dy == 0) && SEEN.get(u) == (byte) 0) { SEEN.put(u, (byte) 2); q.put(tail, u); tail++ }
						}
					}
				}
				if (alone) {
					for (int m = open; m < tail; m++) HO.put(q.get(m), (byte) 1)
					if (fresh) found += tail - open
				}
			}
		}
		clearBox(SEEN, box, w)
		return found
	}

	/* The widest-path level from label o's pixels of L0 through D: for every
	 * pixel, the highest level at which it joins them, the lowest V on its best
	 * path (Dijkstra's with the minimum for the sum, 8-connected); pixels that
	 * join them only under lev are left at -infinity, the flood stopped there
	 */
	static DoubleBuffer widest(FloatBuffer V, ByteBuffer D, IntBuffer L0, int o, double lev, int w, int h) {
		int n = w * h
		DoubleBuffer best = DoubleBuffer.allocate(n)
		MinHeap heap = new MinHeap(4096)
		for (int i = 0; i < n; i++) {
			best.put(i, Double.NEGATIVE_INFINITY)
			if (L0.get(i) == o) { best.put(i, (double) V.get(i)); heap.push(-(double) V.get(i), i) }
		}
		while (heap.size > 0) {
			double key = -heap.topKey()
			if (key < lev) break
			int p = heap.pop()
			if (key < best.get(p)) continue
			int y = Math.floorDiv(p, w), x = p - y * w
			for (int dy = -1; dy <= 1; dy++) {
				int yy = y + dy
				if (yy < 0 || yy >= h) continue
				for (int dx = -1; dx <= 1; dx++) {
					int xx = x + dx
					if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue
					int j = yy * w + xx
					if (D.get(j) != FG) continue
					float fv = V.get(j)
					if (Float.isNaN(fv)) continue
					double v = Math.min(key, (double) fv)
					if (v > best.get(j)) { best.put(j, v); heap.push(-v, j) }
				}
			}
		}
		return best
	}

	/* The gaps' level dim area removal reads and the edge cells given back
	 * measure against: V's median over the pixels more than DIMTRIM_GAP_PX
	 * 4-connected steps clear of every object of GM; NaN when there is none
	 */
	static double gapLevel(ByteBuffer GM, FloatBuffer V, int w, int h) {
		int n = w * h
		ByteBuffer G = ByteBuffer.allocate(n)
		ByteBuffer G2 = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) G.put(i, GM.get(i))
		for (int s = 0; s < DIMTRIM_GAP_PX; s++) {
			for (int i = 0; i < n; i++) {
				int x = i - Math.floorDiv(i, w) * w
				boolean on = G.get(i) == FG
				if (!on && x > 0 && G.get(i - 1) == FG) on = true
				if (!on && x < w - 1 && G.get(i + 1) == FG) on = true
				if (!on && i >= w && G.get(i - w) == FG) on = true
				if (!on && i + w < n && G.get(i + w) == FG) on = true
				G2.put(i, on ? FG : (byte) 0)
			}
			ByteBuffer sw = G
			G = G2
			G2 = sw
		}
		FloatBuffer S = FloatBuffer.allocate(n)
		int m = 0
		for (int i = 0; i < n; i++) {
			float v = V.get(i)
			if (G.get(i) != FG && !Float.isNaN(v)) { S.put(m, v); m++ }
		}
		return m > 0 ? sortedMedian(S, 0, m) : Double.NaN
	}

	/* The exact Euclidean distance from every pixel to the nearest 255 pixel
	 * of F, and which pixel that is (Felzenszwalb and Huttenlocher's lower
	 * envelope, columns then rows; a tie goes to the first found): D2 the
	 * squared distance, NI the nearest's index, both -1 with none.
	 */
	static void nearest(ByteBuffer F, int w, int h, IntBuffer D2, IntBuffer NI) {
		int n = w * h
		IntBuffer G = IntBuffer.allocate(n)
		IntBuffer FY = IntBuffer.allocate(n)
		for (int x = 0; x < w; x++) {
			int last = -1
			for (int y = 0; y < h; y++) {
				int i = y * w + x
				if (F.get(i) == FG) last = y
				G.put(i, last >= 0 ? y - last : -1)
				FY.put(i, last)
			}
			last = -1
			for (int y = h - 1; y >= 0; y--) {
				int i = y * w + x
				if (F.get(i) == FG) last = y
				if (last >= 0) {
					int d = last - y
					if (G.get(i) < 0 || d < G.get(i)) { G.put(i, d); FY.put(i, last) }
				}
			}
		}
		IntBuffer vv = IntBuffer.allocate(w)
		DoubleBuffer z = DoubleBuffer.allocate(w + 1)
		for (int y = 0; y < h; y++) {
			int k = -1
			double s = 0.0d
			for (int qx = 0; qx < w; qx++) {
				int gq = G.get(y * w + qx)
				if (gq < 0) continue
				double fq = (double) gq * (double) gq
				if (k < 0) {
					k = 0
					vv.put(0, qx)
					z.put(0, Double.NEGATIVE_INFINITY)
					z.put(1, Double.POSITIVE_INFINITY)
					continue
				}
				while (true) {
					int vk = vv.get(k)
					int gv = G.get(y * w + vk)
					double fv = (double) gv * (double) gv
					s = ((fq + (double) qx * (double) qx) - (fv + (double) vk * (double) vk)) / (2.0d * (double) qx - 2.0d * (double) vk)
					if (s <= z.get(k)) { k--; continue }
					break
				}
				k++
				vv.put(k, qx)
				z.put(k, s)
				z.put(k + 1, Double.POSITIVE_INFINITY)
			}
			for (int x = 0; x < w; x++) {
				int i = y * w + x
				D2.put(i, -1)
				NI.put(i, -1)
			}
			if (k < 0) continue
			int kk = 0
			for (int x = 0; x < w; x++) {
				while (z.get(kk + 1) < (double) x) kk++
				int vx = vv.get(kk)
				int gx = G.get(y * w + vx)
				D2.put(y * w + x, (x - vx) * (x - vx) + gx * gx)
				NI.put(y * w + x, FY.get(y * w + vx) * w + vx)
			}
		}
	}

	// ---------------------------------------------------------------- labelmask

	// The labels of a 16-bit image into an 8-bit one as a 0/255 mask, less a line
	// on the lower label's side where two meet, so each is its own object
	String labelmask(int lid, int oid) {
		ImagePlus limp = img(lid, "labels")
		int w = limp.getWidth(), h = limp.getHeight(), n = w * h
		ShortBuffer S = shortsOf(limp, w, h, "the labels")
		ImagePlus oimp = img(oid, "mask")
		if (oimp.getBitDepth() != 8 || oimp.getWidth() != w || oimp.getHeight() != h)
			return "ERROR|the mask must be 8-bit and the labels' size"
		IntBuffer L = IntBuffer.allocate(n)
		int k = 0
		for (int i = 0; i < n; i++) { int v = S.get(i) & 0xffff; L.put(i, v); if (v > k) k = v }
		ByteBuffer O = ByteBuffer.wrap((byte[]) oimp.getProcessor().getPixels())
		drawPieces(L, O, w, h)
		int px = 0
		for (int i = 0; i < n; i++) if (O.get(i) == FG) px++
		oimp.updateAndDraw()
		return "OK|" + k + "|" + px
	}

	// ---------------------------------------------------------------- edge

	String edge(int mid, String mode, int nucId, double frac, double floorPx, double cap, int minPx, double areaFrac, boolean draw) {
		if (!(mode == "nucleus" || mode == "size" || mode == "all")) return "ERROR|unknown edge mode [" + mode + "]"
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(M, C, q, w, n)
		q = null
		// per piece: area, centroid sums, frame edges and other boundary edges
		IntBuffer area = IntBuffer.allocate(k + 1)
		DoubleBuffer sx = DoubleBuffer.allocate(k + 1)
		DoubleBuffer sy = DoubleBuffer.allocate(k + 1)
		IntBuffer fe = IntBuffer.allocate(k + 1)
		IntBuffer oe = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			int y = Math.floorDiv(i, w), x = i - y * w
			area.put(c, area.get(c) + 1)
			sx.put(c, sx.get(c) + (double) x)
			sy.put(c, sy.get(c) + (double) y)
			int f = 0, o = 0
			if (x == 0) f++; else if (C.get(i - 1) != c) o++
			if (x == w - 1) f++; else if (C.get(i + 1) != c) o++
			if (y == 0) f++; else if (C.get(i - w) != c) o++
			if (y == h - 1) f++; else if (C.get(i + w) != c) o++
			if (f > 0) fe.put(c, fe.get(c) + f)
			if (o > 0) oe.put(c, oe.get(c) + o)
		}
		// the frame's share of each outline: a 4-connected boundary overstates a
		// slanted edge's length by 4/pi on average, the frame's edges are straight
		DoubleBuffer share = DoubleBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			double per = (double) fe.get(c) + Math.PI / 4.0d * (double) oe.get(c)
			share.put(c, per > 0.0d ? (double) fe.get(c) / per : 0.0d)
		}
		// nucleus mode: each nucleus's owner (the piece holding over half of it),
		// its distance to the frame and its margin; per piece the owned nucleus
		// farthest inside, as a multiple of its own margin (-1 for none)
		DoubleBuffer best = DoubleBuffer.allocate(k + 1)
		IntBuffer bestD = IntBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) { best.put(c, -1.0d); bestD.put(c, -1) }
		if (mode == "nucleus") {
			ShortBuffer NU = shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels")
			int nNuc = 0
			for (int i = 0; i < n; i++) { int v = NU.get(i) & 0xffff; if (v > nNuc) nNuc = v }
			IntBuffer nArea = IntBuffer.allocate(nNuc + 1)
			IntBuffer x0 = IntBuffer.allocate(nNuc + 1), y0 = IntBuffer.allocate(nNuc + 1)
			IntBuffer x1 = IntBuffer.allocate(nNuc + 1), y1 = IntBuffer.allocate(nNuc + 1)
			for (int v = 1; v <= nNuc; v++) { x0.put(v, w); y0.put(v, h); x1.put(v, -1); y1.put(v, -1) }
			for (int i = 0; i < n; i++) {
				int v = NU.get(i) & 0xffff
				if (v == 0) continue
				int y = Math.floorDiv(i, w), x = i - y * w
				nArea.put(v, nArea.get(v) + 1)
				if (x < x0.get(v)) x0.put(v, x)
				if (x > x1.get(v)) x1.put(v, x)
				if (y < y0.get(v)) y0.put(v, y)
				if (y > y1.get(v)) y1.put(v, y)
			}
			// the piece holding over half of each nucleus, if one does: the only
			// candidate is the majority of its pixels' pieces (background 0 among
			// them), found by a majority vote in one pass and counted in a second
			IntBuffer cand = IntBuffer.allocate(nNuc + 1)
			IntBuffer vote = IntBuffer.allocate(nNuc + 1)
			for (int i = 0; i < n; i++) {
				int v = NU.get(i) & 0xffff
				if (v == 0) continue
				int c = C.get(i)
				if (vote.get(v) == 0) { cand.put(v, c); vote.put(v, 1) }
				else if (cand.get(v) == c) vote.put(v, vote.get(v) + 1)
				else vote.put(v, vote.get(v) - 1)
			}
			IntBuffer held = IntBuffer.allocate(nNuc + 1)
			for (int i = 0; i < n; i++) {
				int v = NU.get(i) & 0xffff
				if (v != 0 && C.get(i) == cand.get(v)) held.put(v, held.get(v) + 1)
			}
			for (int v = 1; v <= nNuc; v++) {
				int c = cand.get(v)
				if (c == 0 || 2 * held.get(v) <= nArea.get(v)) continue
				int d = Math.min(Math.min(x0.get(v), y0.get(v)), Math.min(w - 1 - x1.get(v), h - 1 - y1.get(v)))
				double margin = Math.max(floorPx, frac * Math.sqrt((double) nArea.get(v) / Math.PI))
				double r = (double) d / margin
				if (r > best.get(c)) { best.put(c, r); bestD.put(c, d) }
			}
		}
		// the reference size for size mode: the median of the pieces of at least
		// minPx that do not touch the frame, or of all of them when every one does
		double ref = 0.0d
		if (mode == "size") {
			FloatBuffer A = FloatBuffer.allocate(k + 1)
			int m = 0
			for (int c = 1; c <= k; c++) if (area.get(c) >= minPx && fe.get(c) == 0) { A.put(m, (float) area.get(c)); m++ }
			if (m == 0) for (int c = 1; c <= k; c++) if (area.get(c) >= minPx) { A.put(m, (float) area.get(c)); m++ }
			if (m > 0) ref = (double) median(A, m)
		}
		// the decision, piece by piece: only pieces of at least minPx that touch
		// the frame are judged; the specks under it go at the size gate after
		ByteBuffer out = ByteBuffer.allocate(k + 1)
		int touching = 0, kept = 0, excluded = 0, near = 0
		StringBuilder rows = new StringBuilder()
		for (int c = 1; c <= k; c++) {
			if (fe.get(c) == 0 || area.get(c) < minPx) continue
			touching++
			boolean keep = false, close = false
			String why = "touch"
			if (mode == "nucleus") {
				double r = best.get(c)
				if (r < 0.0d) why = "none"
				else if (bestD.get(c) == 0) why = "cut"
				else if (r < 1.0d) why = "close"
				else if (share.get(c) > cap) why = "share"
				else { keep = true; why = "ok" }
				close = bestD.get(c) > 0 && r >= 0.5d && r < 2.0d
			}
			if (mode == "size") {
				double a = ref > 0.0d ? (double) area.get(c) / (areaFrac * ref) : 0.0d
				double s = share.get(c) / cap
				if (a < 1.0d) why = "small"
				else if (s > 1.0d) why = "share"
				else { keep = true; why = "ok" }
				close = (a >= 0.8d && a <= 1.25d) || (s >= 0.8d && s <= 1.25d)
			}
			if (keep) kept++
			else { excluded++; out.put(c, (byte) 1) }
			if (close) near++
			if (rows.length() > 0) rows.append(";")
			rows.append(String.format(Locale.ROOT, "%.1f,%.1f,%d,%s,%s,%d,%d", sx.get(c) / (double) area.get(c), sy.get(c) / (double) area.get(c),
				area.get(c), keep ? "K" : "E", why, bestD.get(c), close ? 1 : 0))
		}
		// the excluded pieces leave the mask; drawn, they become the mask's overlay
		ByteProcessor ex = draw ? new ByteProcessor(w, h) : null
		ByteBuffer X = ex != null ? ByteBuffer.wrap((byte[]) ex.getPixels()) : null
		if (excluded > 0) {
			for (int i = 0; i < n; i++) {
				int c = C.get(i)
				if (c == 0 || out.get(c) == (byte) 0) continue
				M.put(i, (byte) 0)
				if (X != null) X.put(i, FG)
			}
			mimp.updateAndDraw()
		}
		if (draw) {
			// Its own region replaced, any other kept: one a pieces call drew
			// before the edge runs stays
			Overlay ov = mimp.getOverlay()
			if (ov != null) {
				int r = ov.getIndex(EDGE_ROI)
				while (r >= 0) { ov.remove(r); r = ov.getIndex(EDGE_ROI) }
			}
			if (excluded > 0) {
				ex.setThreshold(255.0d, 255.0d, ImageProcessor.NO_LUT_UPDATE)
				Roi roi = new ThresholdToSelection().convert(ex)
				if (roi != null) {
					roi.setName(EDGE_ROI)
					if (ov == null) ov = new Overlay()
					ov.add(roi)
				}
			}
			mimp.setOverlay(ov != null && ov.size() > 0 ? ov : null)
		}
		return "OK|" + touching + "|" + kept + "|" + excluded + "|" + near + "|" + rows.toString()
	}

	// ---------------------------------------------------------------- nonuc

	// The nucleus cleanup: every object of the mask, its holes filled so a nucleus
	// in a ring's hole is the ring's, that owns no nucleus (holds over half of
	// none, the ownership rule of edge) and has at least minPx of its own pixels
	// leaves the mask. With one, an object owning more than one leaves too, as
	// a piece under the size cutoff merged into its neighbour carries its nucleus
	// in. Drawn, the removed objects become one overlay region, NONUC_ROI, beside
	// any edge region already there.
	String nonuc(int mid, int nucId, int minPx, boolean draw, boolean one) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		ShortBuffer NU = shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels")
		ByteBuffer D = filled(M, w, h)
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(D, C, q, w, n)
		if (one) k = alone(M, C, k, q, w, n)
		q = null
		// each object's own pixels, its holes not counted
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && M.get(i) == FG) area.put(c, area.get(c) + 1)
		}
		int nNuc = 0
		for (int i = 0; i < n; i++) { int v = NU.get(i) & 0xffff; if (v > nNuc) nNuc = v }
		// the object holding over half of each nucleus, if one does: the majority
		// candidate of its pixels' objects, counted in a second pass, as edge does
		IntBuffer nArea = IntBuffer.allocate(nNuc + 1)
		IntBuffer cand = IntBuffer.allocate(nNuc + 1)
		IntBuffer vote = IntBuffer.allocate(nNuc + 1)
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			if (v == 0) continue
			nArea.put(v, nArea.get(v) + 1)
			int c = C.get(i)
			if (vote.get(v) == 0) { cand.put(v, c); vote.put(v, 1) }
			else if (cand.get(v) == c) vote.put(v, vote.get(v) + 1)
			else vote.put(v, vote.get(v) - 1)
		}
		IntBuffer held = IntBuffer.allocate(nNuc + 1)
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			if (v != 0 && C.get(i) == cand.get(v)) held.put(v, held.get(v) + 1)
		}
		IntBuffer owns = IntBuffer.allocate(k + 1)
		for (int v = 1; v <= nNuc; v++) {
			int c = cand.get(v)
			if (c != 0 && 2 * held.get(v) > nArea.get(v)) owns.put(c, owns.get(c) + 1)
		}
		// only objects of at least minPx are judged; the specks go at the size gate
		ByteBuffer out = ByteBuffer.allocate(k + 1)
		int judged = 0, removed = 0, many = 0
		for (int c = 1; c <= k; c++) {
			if (area.get(c) < minPx) continue
			judged++
			if (owns.get(c) == 0) { removed++; out.put(c, (byte) 1) }
			else if (one && owns.get(c) > 1) { many++; out.put(c, (byte) 1) }
		}
		ByteProcessor ex = draw ? new ByteProcessor(w, h) : null
		ByteBuffer X = ex != null ? ByteBuffer.wrap((byte[]) ex.getPixels()) : null
		if (removed + many > 0) {
			for (int i = 0; i < n; i++) {
				int c = C.get(i)
				if (c == 0 || out.get(c) == (byte) 0 || M.get(i) != FG) continue
				M.put(i, (byte) 0)
				if (X != null) X.put(i, FG)
			}
			mimp.updateAndDraw()
		}
		if (draw) {
			Overlay ov = mimp.getOverlay()
			if (ov != null) {
				int r = ov.getIndex(NONUC_ROI)
				while (r >= 0) { ov.remove(r); r = ov.getIndex(NONUC_ROI) }
			}
			if (removed + many > 0) {
				ex.setThreshold(255.0d, 255.0d, ImageProcessor.NO_LUT_UPDATE)
				Roi roi = new ThresholdToSelection().convert(ex)
				if (roi != null) {
					roi.setName(NONUC_ROI)
					if (ov == null) ov = new Overlay()
					ov.add(roi)
				}
			}
			mimp.setOverlay(ov != null && ov.size() > 0 ? ov : null)
		}
		return "OK|" + judged + "|" + removed + "|" + many
	}

	/* The objects of C for counting each one's nuclei: C holds the mask's objects
	 * with their holes filled, so an object nested in another's hole shares its
	 * label. Each of the mask's own objects gets its own label here, and each
	 * hole pixel goes to the outermost object of its filled object, the object
	 * of that filled object's first pixel in scan order, which no hole can be.
	 * Returns how many objects. */
	static int alone(ByteBuffer M, IntBuffer C, int k, IntBuffer q, int w, int n) {
		IntBuffer P = IntBuffer.allocate(n)
		int km = labelComponents(M, P, q, w, n)
		IntBuffer outer = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			if (outer.get(c) == 0) outer.put(c, P.get(i))
			C.put(i, M.get(i) == FG ? P.get(i) : outer.get(c))
		}
		return km
	}

	static ShortBuffer shortsOf(ImagePlus imp, int w, int h, String what) {
		if (imp.getBitDepth() != 16) throw new IllegalArgumentException(what + " " + imp.getTitle() + " is not 16-bit")
		if (imp.getWidth() != w || imp.getHeight() != h) throw new IllegalArgumentException(what + " is another size")
		return ShortBuffer.wrap((short[]) imp.getProcessor().getPixels())
	}

	// ---------------------------------------------------------------- pieces

	// The per-object fill: holes enclosed by one piece filled (the head's pieces
	// command).
	String pieces(int mid) {
		return pieces(mid, 0, 0, 0.0d, 0.0d, 0)
	}

	// The same, and with a landscape (lid) and a dark share over 0, By nuclei's
	// large holes as dark as the gaps left empty (darkHoles)
	String pieces(int mid, int lid, int nucId, double reachPx, double darkShare, int holeMin) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(M, C, q, w, n)
		// with the dark-hole rule, each filled hole's pixels in order (HP), where
		// it starts (HS) and its piece (HO), judged once every hole is filled
		boolean dark = lid != 0 && darkShare > 0.0d
		IntBuffer HP = IntBuffer.allocate(dark ? n : 1)
		IntBuffer HS = IntBuffer.allocate(dark ? n + 1 : 1)
		IntBuffer HO = IntBuffer.allocate(dark ? n + 1 : 1)
		int hpN = 0
		// the holes: background not 4-connected to the edge, each 4-connected
		// hole filled when every piece pixel among its 8-neighbours is one piece
		ByteBuffer F = filled(M, w, h)
		ByteBuffer seen = ByteBuffer.allocate(n)
		int holes = 0, holePx = 0
		for (int i = 0; i < n; i++) {
			if (F.get(i) != FG || M.get(i) == FG || seen.get(i) != (byte) 0) continue
			int head = 0, tail = 0, owner = 0
			boolean multi = false
			seen.put(i, (byte) 1)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int x = j - Math.floorDiv(j, w) * w
				for (int dy = -1; dy <= 1; dy++) {
					int r = j + dy * w
					if (r < 0 || r >= n) continue
					for (int dx = -1; dx <= 1; dx++) {
						if ((x == 0 && dx < 0) || (x == w - 1 && dx > 0)) continue
						int u = r + dx
						int c = C.get(u)
						if (c > 0) {
							if (owner == 0) owner = c
							else if (owner != c) multi = true
						} else if ((dx == 0 || dy == 0) && F.get(u) == FG && seen.get(u) == (byte) 0) {
							seen.put(u, (byte) 1)
							q.put(tail++, u)
						}
					}
				}
			}
			if (multi || owner == 0) continue
			if (dark) {
				HS.put(holes, hpN)
				HO.put(holes, owner)
				for (int m = 0; m < tail; m++) { HP.put(hpN, q.get(m)); hpN++ }
			}
			holes++
			holePx += tail
			for (int m = 0; m < tail; m++) { int u = q.get(m); M.put(u, FG); C.put(u, owner) }
		}
		int opened = 0, openedPx = 0
		if (dark && holes > 0) {
			HS.put(holes, hpN)
			IntBuffer dk = darkHoles(M, C, k, w, h, lid, nucId, reachPx, darkShare, holeMin, HP, HS, HO, holes)
			opened = dk.get(0)
			openedPx = dk.get(1)
			holes -= opened
			holePx -= dk.get(2)
		}
		mimp.updateAndDraw()
		String ans = "OK|" + holes + "|" + holePx
		if (dark) ans = ans + "|" + opened + "|" + openedPx
		return ans
	}

	/* By nuclei's large holes as dark as the gaps (pieces' dark-hole form): of
	 * the holes pieces filled, hole hh being HP's pixels from HS[hh] to
	 * HS[hh + 1] and its piece HO[hh], one of at least holeMin px holding no
	 * nucleus pixel, whose median on the landscape is at most darkShare of the
	 * way from the gaps' level to its piece's own median, is emptied again in M
	 * and C, all but its pixels within reachPx + 1 of a nucleus (exact
	 * Euclidean, as dimtrim keeps them). The gaps' level is gapLevel on M with
	 * every hole filled, the level dim area removal reads; the piece's median is
	 * of its pixels outside its holes. A NaN landscape pixel is in no median.
	 * Answers the holes emptied, the pixels emptied, and those holes' pixels.
	 */
	static IntBuffer darkHoles(ByteBuffer M, IntBuffer C, int k, int w, int h, int lid, int nucId, double reachPx, double darkShare,
			int holeMin, IntBuffer HP, IntBuffer HS, IntBuffer HO, int holes) {
		int n = w * h
		IntBuffer out = IntBuffer.allocate(3)
		FloatBuffer V = floatsOf(img(lid, "landscape"), w, h, "the landscape")
		ShortBuffer NU = null
		if (nucId != 0) NU = shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels")
		double gap = gapLevel(M, V, w, h)
		if (Double.isNaN(gap)) return out
		// each piece's median over its pixels outside its holes
		int hpN = HS.get(holes)
		ByteBuffer HM = ByteBuffer.allocate(n)
		for (int j = 0; j < hpN; j++) HM.put(HP.get(j), (byte) 1)
		IntBuffer st = IntBuffer.allocate(k + 2)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && HM.get(i) == (byte) 0 && !Float.isNaN(V.get(i))) st.put(c + 1, st.get(c + 1) + 1)
		}
		for (int c = 1; c <= k + 1; c++) st.put(c, st.get(c) + st.get(c - 1))
		IntBuffer at = IntBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) at.put(c, st.get(c))
		FloatBuffer S = FloatBuffer.allocate(Math.max(Math.max(st.get(k + 1), hpN), 1))
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			float v = V.get(i)
			if (c > 0 && HM.get(i) == (byte) 0 && !Float.isNaN(v)) { S.put(at.get(c), v); at.put(c, at.get(c) + 1) }
		}
		DoubleBuffer PM = DoubleBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) PM.put(c, st.get(c + 1) > st.get(c) ? sortedMedian(S, st.get(c), st.get(c + 1)) : Double.NaN)
		// the nuclei and their rims within reach: never emptied
		ByteBuffer KEEP = ByteBuffer.allocate(n)
		if (NU != null) {
			ByteBuffer NF = ByteBuffer.allocate(n)
			boolean any = false
			for (int i = 0; i < n; i++) {
				if (NU.get(i) != (short) 0) { NF.put(i, FG); KEEP.put(i, (byte) 1); any = true }
			}
			if (any && reachPx > 0.0d) {
				IntBuffer D2 = IntBuffer.allocate(n)
				IntBuffer NI = IntBuffer.allocate(n)
				nearest(NF, w, h, D2, NI)
				double r1 = (reachPx + 1.0d) * (reachPx + 1.0d)
				for (int i = 0; i < n; i++) {
					int d2 = D2.get(i)
					if (d2 >= 0 && (double) d2 <= r1) KEEP.put(i, (byte) 1)
				}
			}
		}
		int opened = 0, emptied = 0, openedHolePx = 0
		for (int hh = 0; hh < holes; hh++) {
			int a0 = HS.get(hh), a1 = HS.get(hh + 1)
			if (a1 - a0 < holeMin) continue
			boolean nuc = false
			int m = 0
			for (int j = a0; j < a1; j++) {
				int u = HP.get(j)
				if (NU != null && NU.get(u) != (short) 0) nuc = true
				float v = V.get(u)
				if (!Float.isNaN(v)) { S.put(m, v); m++ }
			}
			if (nuc || m == 0) continue
			double pm = PM.get(HO.get(hh))
			if (Double.isNaN(pm)) continue
			if (!(sortedMedian(S, 0, m) <= gap + darkShare * (pm - gap))) continue
			opened++
			openedHolePx += a1 - a0
			for (int j = a0; j < a1; j++) {
				int u = HP.get(j)
				if (KEEP.get(u) != (byte) 0) continue
				M.put(u, (byte) 0)
				C.put(u, 0)
				emptied++
			}
		}
		out.put(0, opened)
		out.put(1, emptied)
		out.put(2, openedHolePx)
		return out
	}

	// ---------------------------------------------------------------- dimtrim

	/* Dim area removal (the head's dimtrim command: remove
	 * the areas of the mask whose signal is particularly dim). The split's lines
	 * keep its pieces 8-apart, so each 8-connected piece is one object. Measured
	 * against each object's own median, not one level for the field: a field's
	 * level cut dim cells whole. Only the dim
	 * parts that reach the object's border go, so a nucleus that a cytoplasmic
	 * stain leaves dark inside its cell is never punched out, nor is any nucleus
	 * pixel. Nor is a pixel within reach + 1 of a nucleus (exact Euclidean,
	 * nearest): the join bridges a nucleus in its cell's bay across its dark
	 * rim, the bridge is dim and reaches the bay's mouth, and with it removed
	 * the nucleus was a piece of its own that the largest piece left out, and
	 * the cleanup then removed the cell (3 of 784
	 * nuclei on BBBC020 at 0.6). A NaN landscape pixel is never dim and is in
	 * no median.
	 */
	String dimtrim(int mid, int lid, int nucId, double share, double reachPx, int gapId) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		FloatBuffer V = floatsOf(img(lid, "landscape"), w, h, "the landscape")
		ShortBuffer NU = nucId != 0 ? shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels") : null
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(M, C, q, w, n)
		if (k == 0 || !(share > 0.0d)) return "OK|0|0|" + Double.toHexString(Double.NaN)
		// the nuclei and their rims within reach: never dim
		ByteBuffer KEEP = ByteBuffer.allocate(n)
		if (NU != null) {
			ByteBuffer NF = ByteBuffer.allocate(n)
			boolean any = false
			for (int i = 0; i < n; i++) {
				if (NU.get(i) != (short) 0) { NF.put(i, FG); KEEP.put(i, (byte) 1); any = true }
			}
			if (any && reachPx > 0.0d) {
				IntBuffer D2 = IntBuffer.allocate(n)
				IntBuffer NI = IntBuffer.allocate(n)
				nearest(NF, w, h, D2, NI)
				double r1 = (reachPx + 1.0d) * (reachPx + 1.0d)
				for (int i = 0; i < n; i++) {
					int d2 = D2.get(i)
					if (d2 >= 0 && (double) d2 <= r1) KEEP.put(i, (byte) 1)
				}
			}
		}
		// the gaps: DIMTRIM_GAP_PX 4-connected steps clear of every object, of the gap mask when given
		ByteBuffer GM = M
		if (gapId != 0) {
			ImagePlus gimp = img(gapId, "gap mask")
			if (gimp.getWidth() != w || gimp.getHeight() != h) throw new IllegalArgumentException("the gap mask is another size")
			GM = maskOf(gimp)
		}
		double gap = gapLevel(GM, V, w, h)
		FloatBuffer S = FloatBuffer.allocate(n)
		int m = 0
		if (Double.isNaN(gap)) {
			// no gap left in the frame: the landscape's 5th percentile
			for (int i = 0; i < n; i++) { float v = V.get(i); if (!Float.isNaN(v)) { S.put(m, v); m++ } }
			if (m == 0) return "OK|0|0|" + Double.toHexString(Double.NaN)
			java.util.Arrays.sort(S.array(), 0, m)
			gap = (double) S.get((int) Math.floor(0.05d * (m - 1)))
		}
		// each object's median: its finite values gathered by label, each run sorted
		IntBuffer start = IntBuffer.allocate(k + 2)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && !Float.isNaN(V.get(i))) start.put(c + 1, start.get(c + 1) + 1)
		}
		for (int c = 1; c <= k + 1; c++) start.put(c, start.get(c) + start.get(c - 1))
		IntBuffer fillAt = IntBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) fillAt.put(c, start.get(c))
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			float v = V.get(i)
			if (c > 0 && !Float.isNaN(v)) { S.put(fillAt.get(c), v); fillAt.put(c, fillAt.get(c) + 1) }
		}
		DoubleBuffer L = DoubleBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			int a0 = start.get(c), a1 = start.get(c + 1)
			L.put(c, a1 > a0 ? gap + share * (sortedMedian(S, a0, a1) - gap) : Double.NaN)
		}
		S = null
		ByteBuffer DM = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			if (KEEP.get(i) != (byte) 0) continue
			if ((double) V.get(i) < L.get(c)) DM.put(i, (byte) 1)
		}
		// the dim parts, each within its own object; those reaching its border go
		IntBuffer P = IntBuffer.allocate(n)
		ByteBuffer R = ByteBuffer.allocate(n)
		int part = 0
		for (int i = 0; i < n; i++) {
			if (DM.get(i) == (byte) 0 || P.get(i) != 0) continue
			part++
			int c = C.get(i)
			int head = 0, tail = 0
			boolean edge = false
			P.put(i, part)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int y = Math.floorDiv(j, w), x = j - y * w
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					for (int dx = -1; dx <= 1; dx++) {
						if (dx == 0 && dy == 0) continue
						int xx = x + dx
						if (yy < 0 || yy >= h || xx < 0 || xx >= w) { edge = true; continue }
						int u = yy * w + xx
						if (C.get(u) != c) { edge = true; continue }
						if (DM.get(u) != (byte) 0 && P.get(u) == 0) { P.put(u, part); q.put(tail++, u) }
					}
				}
			}
			if (edge) for (int r = 0; r < tail; r++) R.put(q.get(r), (byte) 1)
		}
		DM = null
		// of what is left of each object, its largest 8-connected piece, the first in raster order on a tie
		P = IntBuffer.allocate(n)
		IntBuffer bestK = IntBuffer.allocate(k + 1)
		IntBuffer bestN = IntBuffer.allocate(k + 1)
		int comp = 0
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0 || R.get(i) != (byte) 0 || P.get(i) != 0) continue
			comp++
			int head = 0, tail = 0
			P.put(i, comp)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int y = Math.floorDiv(j, w), x = j - y * w
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						int u = yy * w + xx
						if (C.get(u) == c && R.get(u) == (byte) 0 && P.get(u) == 0) { P.put(u, comp); q.put(tail++, u) }
					}
				}
			}
			if (tail > bestN.get(c)) { bestN.put(c, tail); bestK.put(c, comp) }
		}
		ByteBuffer changed = ByteBuffer.allocate(k + 1)
		int removed = 0, nChanged = 0
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			if (R.get(i) == (byte) 0 && P.get(i) == bestK.get(c)) continue
			M.put(i, (byte) 0)
			removed++
			if (changed.get(c) == (byte) 0) { changed.put(c, (byte) 1); nChanged++ }
		}
		if (removed > 0) mimp.updateAndDraw()
		return "OK|" + removed + "|" + nChanged + "|" + Double.toHexString(gap)
	}

	/* The median of S's values from a0 to a1 (exclusive), which it sorts in
	 * place: the middle one, or the two middle ones' mean in double for an even
	 * count, as numpy takes it.
	 */
	static double sortedMedian(FloatBuffer S, int a0, int a1) {
		java.util.Arrays.sort(S.array(), a0, a1)
		int cnt = a1 - a0
		int mid = a0 + Math.floorDiv(cnt, 2)
		if ((cnt & 1) == 1) return (double) S.get(mid)
		return 0.5d * ((double) S.get(mid - 1) + (double) S.get(mid))
	}

	// ---------------------------------------------------------------- dimedges

	/* Neighbors meet at dim edges (the head's dimedges command;
	 * an on/off button, off by default). By nuclei's cells are grown
	 * from their nuclei until they meet, which puts the border where the
	 * brightness changes most.
	 * On a stain that fades from the nucleus to the cell's edge that is too near
	 * the nucleus, so here each pair of neighbors floods the ground between them
	 * from bright to dim and they meet at the dimmest line. Galectin-3 U2OS, F1
	 * at IoU 0.5 with the image's edge dropped, 10 test fields: 0.699 to 0.830.
	 *
	 * The neighbors are the mask's 8-connected objects with a pixel of one within
	 * gap = max(round(1.5 / px), 3) of the other, listed once, from the labels as
	 * they start, in order of (lower label, higher label). In that order, each
	 * seeing what the pairs before it did:
	 *   - inside their bounding box padded by gap + 2, each object's band is its
	 *     pixels within its own equivalent radius, sqrt(area / pi), of the other,
	 *     never a nucleus pixel; the rest of it is its core. The ground is the
	 *     two objects and the background within gap of both. A pair further apart
	 *     than gap by now, with either core empty, or with centroids under 1 px
	 *     apart, is left;
	 *   - the two cores flood the ground (edgeFlood), on the landscape blurred
	 *     max(1 / px, 0.7) px (edgeBlur);
	 *   - of each result (first, then second), every 4-connected piece but the
	 *     largest, the first in raster order on a tie, goes to the other; when
	 *     a piece that would go holds a nucleus pixel, the pair is left as it
	 *     was (a nucleus's piece never goes into another's;
	 *     handed over, the neighbour owned two nuclei and the one-nucleus
	 *     cleanup removed both cells);
	 *   - the ground is cleared and the two results written back. A pixel the
	 *     flood did not reach stays background.
	 * Last, the pieces are put 8-apart as the split left them: where two labels
	 * touch in the 8-neighbourhood, the lower gives up its pixel.
	 *
	 * Written to give the Python rule it was tested as (scipy's gaussian_filter
	 * and label, skimage's watershed) to the pixel.
	 */
	String dimedges(int mid, int lid, int nucId, double pw) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		FloatBuffer V = floatsOf(img(lid, "landscape"), w, h, "the landscape")
		ShortBuffer NU = nucId != 0 ? shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels") : null
		if (!(pw > 0.0d)) throw new IllegalArgumentException("a pixel width of " + pw)
		// Math.rint is Python's round: halves to even
		int gap = Math.max((int) Math.rint(1.5d / pw), 3)
		IntBuffer LAB = IntBuffer.allocate(n)
		int k = labelComponents(M, LAB, IntBuffer.allocate(n), w, n)
		LongBuffer pairs = edgePairs(LAB, k, gap, w, h)
		int np = pairs.capacity()
		if (np == 0) return "OK|0|0"
		FloatBuffer G = edgeBlur(V, w, h, Math.max(1.0d / pw, 0.7d))
		IntBuffer box = edgeBoxes(LAB, k, w, h)
		long mul = (long) k + 1L
		for (int p = 0; p < np; p++) {
			long c = pairs.get(p)
			long a = Math.floorDiv(c, mul)
			edgePair(LAB, G, NU, (int) a, (int) (c - a * mul), gap, w, h, box)
		}
		int changed = edgeApart(LAB, M, w, h)
		if (changed > 0) mimp.updateAndDraw()
		return "OK|" + np + "|" + changed
	}

	/* The pairs (a, b), a < b, with a pixel of b within gap of a, sorted, each
	 * as a * (k + 1) + b. The nearest two pixels of a pair each have a 4-neighbour
	 * off their object, so only such pixels are looked from.
	 */
	static LongBuffer edgePairs(IntBuffer LAB, int k, int gap, int w, int h) {
		int side = 2 * gap + 1, no = 0
		IntBuffer ox = IntBuffer.allocate(side * side)
		IntBuffer oy = IntBuffer.allocate(side * side)
		for (int dy = -gap; dy <= gap; dy++) {
			for (int dx = -gap; dx <= gap; dx++) {
				if ((dx != 0 || dy != 0) && dx * dx + dy * dy <= gap * gap) {
					ox.put(no, dx)
					oy.put(no, dy)
					no++
				}
			}
		}
		HashSet<Long> found = new HashSet<Long>()
		long mul = (long) k + 1L
		int n = w * h
		for (int i = 0; i < n; i++) {
			int a = LAB.get(i)
			if (a == 0) continue
			int y = Math.floorDiv(i, w), x = i - y * w
			boolean rim = (x > 0 && LAB.get(i - 1) != a) || (x < w - 1 && LAB.get(i + 1) != a)
				|| (y > 0 && LAB.get(i - w) != a) || (y < h - 1 && LAB.get(i + w) != a)
			if (!rim) continue
			for (int o = 0; o < no; o++) {
				int xx = x + ox.get(o), yy = y + oy.get(o)
				if (xx < 0 || xx >= w || yy < 0 || yy >= h) continue
				int b = LAB.get(yy * w + xx)
				if (b > a) found.add(Long.valueOf((long) a * mul + (long) b))
			}
		}
		long[] arr = new long[found.size()]
		LongBuffer out = LongBuffer.wrap(arr)
		int at = 0
		for (Long v : found) { out.put(at, v.longValue()); at++ }
		Arrays.sort(arr)
		return out
	}

	/* V blurred as scipy.ndimage.gaussian_filter does at its defaults: a kernel
	 * to int(4 sigma + 0.5), its weights summing to 1, columns then rows, past
	 * the frame the line's own pixels in reverse (d c b a | a b c d | d c b a),
	 * in double, the sum outermost pair first, then kept as float.
	 */
	static FloatBuffer edgeBlur(FloatBuffer V, int w, int h, double sigma) {
		int r = (int) (4.0d * sigma + 0.5d)
		DoubleBuffer fw = DoubleBuffer.allocate(r + 1)
		double sum = 0.0d
		for (int d = 0; d <= r; d++) {
			double v = Math.exp(-0.5d / (sigma * sigma) * (double) d * (double) d)
			fw.put(d, v)
			sum += d == 0 ? v : 2.0d * v
		}
		for (int d = 0; d <= r; d++) fw.put(d, fw.get(d) / sum)
		int n = w * h
		DoubleBuffer A = DoubleBuffer.allocate(n)
		for (int i = 0; i < n; i++) A.put(i, (double) V.get(i))
		DoubleBuffer col = DoubleBuffer.allocate(h + 2 * r)
		for (int x = 0; x < w; x++) {
			for (int t = -r; t < h + r; t++) col.put(t + r, A.get(edgeMirror(t, h) * w + x))
			for (int y = 0; y < h; y++) A.put(y * w + x, edgeTaps(col, y + r, fw, r))
		}
		DoubleBuffer row = DoubleBuffer.allocate(w + 2 * r)
		for (int y = 0; y < h; y++) {
			for (int t = -r; t < w + r; t++) row.put(t + r, A.get(y * w + edgeMirror(t, w)))
			for (int x = 0; x < w; x++) A.put(y * w + x, edgeTaps(row, x + r, fw, r))
		}
		FloatBuffer G = FloatBuffer.allocate(n)
		for (int i = 0; i < n; i++) G.put(i, (float) A.get(i))
		return G
	}

	static int edgeMirror(int t, int len) {
		int i = t
		while (i < 0 || i >= len) {
			if (i < 0) i = -i - 1
			else i = 2 * len - 1 - i
		}
		return i
	}

	static double edgeTaps(DoubleBuffer L, int at, DoubleBuffer fw, int r) {
		double v = L.get(at) * fw.get(0)
		for (int d = r; d >= 1; d--) v += (L.get(at - d) + L.get(at + d)) * fw.get(d)
		return v
	}

	// Each label's box: left, top, right, bottom, at 4 x label
	static IntBuffer edgeBoxes(IntBuffer LAB, int k, int w, int h) {
		IntBuffer box = IntBuffer.allocate(4 * (k + 1))
		for (int c = 0; c <= k; c++) {
			box.put(4 * c, w)
			box.put(4 * c + 1, h)
			box.put(4 * c + 2, -1)
			box.put(4 * c + 3, -1)
		}
		for (int y = 0; y < h; y++) {
			for (int x = 0; x < w; x++) edgeBoxAdd(box, LAB.get(y * w + x), x, y)
		}
		return box
	}

	static void edgeBoxAdd(IntBuffer box, int c, int x, int y) {
		if (c == 0) return
		int q = 4 * c
		if (x < box.get(q)) box.put(q, x)
		if (y < box.get(q + 1)) box.put(q + 1, y)
		if (x > box.get(q + 2)) box.put(q + 2, x)
		if (y > box.get(q + 3)) box.put(q + 3, y)
	}

	// One pair in place on LAB, and the two labels' boxes after it
	static void edgePair(IntBuffer LAB, FloatBuffer G, ShortBuffer NU, int a, int b, int gap, int w, int h, IntBuffer box) {
		int qa = 4 * a, qb = 4 * b
		if (box.get(qa + 2) < 0 || box.get(qb + 2) < 0) return
		int pad = gap + 2
		int x0 = Math.max(Math.min(box.get(qa), box.get(qb)) - pad, 0)
		int y0 = Math.max(Math.min(box.get(qa + 1), box.get(qb + 1)) - pad, 0)
		int x1 = Math.min(Math.max(box.get(qa + 2), box.get(qb + 2)) + pad + 1, w)
		int y1 = Math.min(Math.max(box.get(qa + 3), box.get(qb + 3)) + pad + 1, h)
		int cw = x1 - x0, ch = y1 - y0, cn = cw * ch
		ByteBuffer FA = ByteBuffer.allocate(cn)
		ByteBuffer FB = ByteBuffer.allocate(cn)
		long nA = 0L, nB = 0L, ax = 0L, ay = 0L, bx = 0L, by = 0L
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int c = LAB.get((y + y0) * w + x + x0)
				if (c == a) { FA.put(y * cw + x, FG); nA++; ax += (long) x; ay += (long) y }
				if (c == b) { FB.put(y * cw + x, FG); nB++; bx += (long) x; by += (long) y }
			}
		}
		IntBuffer DA = IntBuffer.allocate(cn)
		IntBuffer DB = IntBuffer.allocate(cn)
		IntBuffer NI = IntBuffer.allocate(cn)
		ByteBuffer NC = ByteBuffer.allocate(cn)
		nearest(FA, cw, ch, DA, NI)
		nearest(FB, cw, ch, DB, NI)
		// the smallest separation: squared, an integer, so exact against gap's square
		int g2 = gap * gap
		int near = Integer.MAX_VALUE
		for (int i = 0; i < cn; i++) {
			if (FA.get(i) == FG && DB.get(i) < near) near = DB.get(i)
		}
		if (near > g2) return
		double rA = Math.sqrt((double) nA / Math.PI), rB = Math.sqrt((double) nB / Math.PI)
		ByteBuffer ground = ByteBuffer.allocate(cn)
		IntBuffer NEW = IntBuffer.allocate(cn)
		int coreA = 0, coreB = 0
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int i = y * cw + x
				int g = (y + y0) * w + x + x0
				boolean inNuc = NU != null && NU.get(g) != (short) 0
				if (inNuc) NC.put(i, (byte) 1)
				if (FA.get(i) == FG) {
					ground.put(i, (byte) 1)
					if (inNuc || Math.sqrt((double) DB.get(i)) > rA) { NEW.put(i, 1); coreA++ }
				} else if (FB.get(i) == FG) {
					ground.put(i, (byte) 1)
					if (inNuc || Math.sqrt((double) DA.get(i)) > rB) { NEW.put(i, 2); coreB++ }
				} else if (LAB.get(g) == 0 && DA.get(i) <= g2 && DB.get(i) <= g2) {
					ground.put(i, (byte) 1)
				}
			}
		}
		if (coreA == 0 || coreB == 0) return
		double dy = (double) by / (double) nB - (double) ay / (double) nA
		double dx = (double) bx / (double) nB - (double) ax / (double) nA
		if (Math.hypot(dy, dx) < 1.0d) return
		edgeFlood(G, w, x0, y0, cw, ch, ground, NEW)
		IntBuffer P = IntBuffer.allocate(cn)
		IntBuffer q = IntBuffer.allocate(cn)
		// a redraw that would hand a piece holding a nucleus to the other is not
		// made: the pair keeps the split's border (a nucleus's
		// piece never goes into another's)
		if (!edgeLargest(NEW, 1, cw, cn, P, q, NC)) return
		if (!edgeLargest(NEW, 2, cw, cn, P, q, NC)) return
		box.put(qa, w); box.put(qa + 1, h); box.put(qa + 2, -1); box.put(qa + 3, -1)
		box.put(qb, w); box.put(qb + 1, h); box.put(qb + 2, -1); box.put(qb + 3, -1)
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int i = y * cw + x
				if (ground.get(i) == (byte) 0) continue
				int nv = NEW.get(i)
				int c = nv == 1 ? a : (nv == 2 ? b : 0)
				LAB.put((y + y0) * w + x + x0, c)
				edgeBoxAdd(box, c, x + x0, y + y0)
			}
		}
	}

	/* The two cores (1 and 2 in NEW) flood the ground, brightest first, as
	 * skimage.segmentation.watershed(-G, markers, mask=ground) does at its
	 * defaults (skimage 0.26): a pixel takes its label when it is queued, at its
	 * own value or the value of the pixel it was reached from, whichever is
	 * higher; the queue is ordered by value, then by when it was queued; the
	 * markers go on in raster order at age 0, and the neighbours are taken up,
	 * left, right, down.
	 */
	static void edgeFlood(FloatBuffer G, int w, int x0, int y0, int cw, int ch, ByteBuffer ground, IntBuffer NEW) {
		int cn = cw * ch
		FloodQueue q = new FloodQueue(cn)
		for (int i = 0; i < cn; i++) {
			if (NEW.get(i) == 0) continue
			int y = Math.floorDiv(i, cw), x = i - y * cw
			q.push(-(double) G.get((y + y0) * w + x + x0), 0, i)
		}
		int age = 1
		while (q.items > 0) {
			double from = q.vals.get(0)
			int p = q.pop()
			int label = NEW.get(p)
			int y = Math.floorDiv(p, cw), x = p - y * cw
			for (int s = 0; s < 4; s++) {
				int u
				if (s == 0) { if (y == 0) continue; u = p - cw }
				else if (s == 1) { if (x == 0) continue; u = p - 1 }
				else if (s == 2) { if (x == cw - 1) continue; u = p + 1 }
				else { if (y == ch - 1) continue; u = p + cw }
				if (ground.get(u) == (byte) 0 || NEW.get(u) != 0) continue
				age++
				int uy = Math.floorDiv(u, cw)
				double v = -(double) G.get((uy + y0) * w + (u - uy * cw) + x0)
				q.push(v < from ? from : v, age, u)
				NEW.put(u, label)
			}
		}
	}

	/* skimage's heap (heap_general.pxi, its sifts kept so a tie among the age 0
	 * markers falls as there): smallest value, then lowest age, first. Each item
	 * is a value, an age and a pixel.
	 */
	static final class FloodQueue {
		DoubleBuffer vals
		IntBuffer ages
		IntBuffer pix
		int items = 0
		FloodQueue(int cap) {
			int c = Math.max(16, cap)
			vals = DoubleBuffer.allocate(c)
			ages = IntBuffer.allocate(c)
			pix = IntBuffer.allocate(c)
		}
		boolean smaller(int a, int b) {
			double va = vals.get(a), vb = vals.get(b)
			if (va != vb) return va < vb
			return ages.get(a) < ages.get(b)
		}
		void swap(int a, int b) {
			double v = vals.get(a)
			int g = ages.get(a), p = pix.get(a)
			vals.put(a, vals.get(b))
			ages.put(a, ages.get(b))
			pix.put(a, pix.get(b))
			vals.put(b, v)
			ages.put(b, g)
			pix.put(b, p)
		}
		void push(double v, int age, int p) {
			int child = items
			vals.put(child, v)
			ages.put(child, age)
			pix.put(child, p)
			items++
			while (child > 0) {
				int parent = ((child + 1) >> 1) - 1
				if (!smaller(child, parent)) break
				swap(child, parent)
				child = parent
			}
		}
		int pop() {
			int top = pix.get(0)
			items--
			if (items == 0) return top
			swap(0, items)
			int i = 0, smallest = 0
			while (true) {
				int l = i * 2 + 1, r = i * 2 + 2
				if (l >= items) break
				if (smaller(l, i)) smallest = l
				if (r < items && smaller(r, smallest)) smallest = r
				if (smallest == i) break
				swap(i, smallest)
				i = smallest
			}
			return top
		}
	}

	/* Of code's 4-connected pieces in NEW, all but the largest (the first in
	 * raster order on a tie) go to the other label. When one of those holds a
	 * nucleus pixel (NC), nothing goes and the answer is false: the pair is left.
	 */
	static boolean edgeLargest(IntBuffer NEW, int code, int cw, int cn, IntBuffer P, IntBuffer q, ByteBuffer NC) {
		for (int i = 0; i < cn; i++) P.put(i, 0)
		int pieces = 0, bestN = 0, best = 0
		for (int i = 0; i < cn; i++) {
			if (NEW.get(i) != code || P.get(i) != 0) continue
			pieces++
			int head = 0, tail = 0
			P.put(i, pieces)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int x = j - Math.floorDiv(j, cw) * cw
				if (j >= cw && NEW.get(j - cw) == code && P.get(j - cw) == 0) { P.put(j - cw, pieces); q.put(tail++, j - cw) }
				if (x > 0 && NEW.get(j - 1) == code && P.get(j - 1) == 0) { P.put(j - 1, pieces); q.put(tail++, j - 1) }
				if (x < cw - 1 && NEW.get(j + 1) == code && P.get(j + 1) == 0) { P.put(j + 1, pieces); q.put(tail++, j + 1) }
				if (j + cw < cn && NEW.get(j + cw) == code && P.get(j + cw) == 0) { P.put(j + cw, pieces); q.put(tail++, j + cw) }
			}
			if (tail > bestN) { bestN = tail; best = pieces }
		}
		if (pieces < 2) return true
		for (int i = 0; i < cn; i++) {
			int c = P.get(i)
			if (c > 0 && c != best && NC.get(i) != (byte) 0) return false
		}
		for (int i = 0; i < cn; i++) {
			int c = P.get(i)
			if (c > 0 && c != best) NEW.put(i, 3 - code)
		}
		return true
	}

	// LAB back to the 0/255 mask M, the lower of two labels touching in the 8-neighbourhood giving up its pixel. Returns the pixels that changed
	static int edgeApart(IntBuffer LAB, ByteBuffer M, int w, int h) {
		int changed = 0
		for (int y = 0; y < h; y++) {
			int ya = Math.max(y - 1, 0), yb = Math.min(y + 1, h - 1)
			for (int x = 0; x < w; x++) {
				int c = LAB.get(y * w + x)
				byte v = c > 0 ? FG : (byte) 0
				if (c > 0) {
					int xa = Math.max(x - 1, 0), xb = Math.min(x + 1, w - 1)
					for (int yy = ya; yy <= yb; yy++) {
						for (int xx = xa; xx <= xb; xx++) {
							if (LAB.get(yy * w + xx) > c) v = (byte) 0
						}
					}
				}
				if (M.get(y * w + x) != v) {
					M.put(y * w + x, v)
					changed++
				}
			}
		}
		return changed
	}

	// ---------------------------------------------------------------- dimnear

	/* Dim area removal stronger near neighbors (the head's dimnear command;
	 * always on),
	 * on the mask dimtrim left. Each 8-connected
	 * object, against those starting labels and in a box padded by int(range) + 2:
	 *   - wt, at each pixel, is 1 - its distance to another object / range, held
	 *     to 0..1; an object with no other in its box is left;
	 *   - with med its finite landscape's median, an object at or under the
	 *     gaps' level is left. The gaps' level is dimtrim's, or with no gap left
	 *     in the frame the landscape's 5th percentile, interpolated as numpy's;
	 *   - dim is its pixels with wt over 0 and under gap + (share + delta x wt) x
	 *     (med - gap), never one within reach + 1 of a nucleus. share + delta x wt
	 *     has no cap, so past 1 it is over the object's own median;
	 *   - only the 8-connected parts of dim with a pixel on its rim go (it has an
	 *     8-neighbour outside it, or lies on the frame);
	 *   - of what is left, its largest 8-connected piece stays, the first in
	 *     raster order on a tie; when nothing would be left the object is left
	 *     as it was.
	 * Written to give the Python rule it was tested as to the pixel.
	 */
	String dimnear(int mid, int lid, int nucId, double share, double delta, double range, double reachPx, int gapId) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		FloatBuffer V = floatsOf(img(lid, "landscape"), w, h, "the landscape")
		ShortBuffer NU = nucId != 0 ? shortsOf(img(nucId, "nucleus labels"), w, h, "the nucleus labels") : null
		IntBuffer LAB = IntBuffer.allocate(n)
		int k = labelComponents(M, LAB, IntBuffer.allocate(n), w, n)
		if (k < 2) return "OK|0|0|" + Double.toHexString(Double.NaN)
		ByteBuffer GM = M
		if (gapId != 0) {
			ImagePlus gimp = img(gapId, "gap mask")
			if (gimp.getWidth() != w || gimp.getHeight() != h) throw new IllegalArgumentException("the gap mask is another size")
			GM = maskOf(gimp)
		}
		double gap = gapLevel(GM, V, w, h)
		if (Double.isNaN(gap)) gap = nearFifth(V, n)
		if (Double.isNaN(gap)) return "OK|0|0|" + Double.toHexString(Double.NaN)
		ByteBuffer KEEP = nearKeep(NU, reachPx, w, h)
		IntBuffer box = edgeBoxes(LAB, k, w, h)
		int removed = 0, changed = 0
		for (int c = 1; c <= k; c++) {
			int r = nearObject(LAB, V, KEEP, M, c, gap, share, delta, range, w, h, box)
			if (r > 0) { removed += r; changed++ }
		}
		if (removed > 0) mimp.updateAndDraw()
		return "OK|" + removed + "|" + changed + "|" + Double.toHexString(gap)
	}

	// V's 5th percentile over its finite pixels, linear between the two nearest, as numpy.percentile; NaN with none
	static double nearFifth(FloatBuffer V, int n) {
		FloatBuffer S = FloatBuffer.allocate(n)
		int m = 0
		for (int i = 0; i < n; i++) {
			float v = V.get(i)
			if (!Float.isNaN(v) && !Float.isInfinite(v)) { S.put(m, v); m++ }
		}
		if (m == 0) return Double.NaN
		Arrays.sort(S.array(), 0, m)
		double at = 0.05d * (double) (m - 1)
		int lo = (int) Math.floor(at)
		double t = at - (double) lo
		double a = (double) S.get(lo)
		if (lo + 1 >= m) return a
		double b = (double) S.get(lo + 1)
		return a + (b - a) * t
	}

	// The pixels within reach + 1 of a nucleus, the nuclei included: never dim here
	static ByteBuffer nearKeep(ShortBuffer NU, double reachPx, int w, int h) {
		int n = w * h
		ByteBuffer KEEP = ByteBuffer.allocate(n)
		if (NU == null) return KEEP
		ByteBuffer NF = ByteBuffer.allocate(n)
		boolean any = false
		for (int i = 0; i < n; i++) {
			if (NU.get(i) != (short) 0) { NF.put(i, FG); any = true }
		}
		if (!any) return KEEP
		IntBuffer D2 = IntBuffer.allocate(n)
		IntBuffer NI = IntBuffer.allocate(n)
		nearest(NF, w, h, D2, NI)
		double r = reachPx + 1.0d
		for (int i = 0; i < n; i++) {
			if (Math.sqrt((double) D2.get(i)) <= r) KEEP.put(i, (byte) 1)
		}
		return KEEP
	}

	// One object, c, of the starting labels LAB: its removal written into M. Returns the pixels removed
	static int nearObject(IntBuffer LAB, FloatBuffer V, ByteBuffer KEEP, ByteBuffer M, int c, double gap, double share, double delta, double range, int w, int h, IntBuffer box) {
		int q = 4 * c
		int pad = (int) range + 2
		int x0 = Math.max(box.get(q) - pad, 0), y0 = Math.max(box.get(q + 1) - pad, 0)
		int x1 = Math.min(box.get(q + 2) + 1 + pad, w), y1 = Math.min(box.get(q + 3) + 1 + pad, h)
		int cw = x1 - x0, ch = y1 - y0, cn = cw * ch
		ByteBuffer OTHER = ByteBuffer.allocate(cn)
		ByteBuffer A = ByteBuffer.allocate(cn)
		boolean anyOther = false
		int area = 0
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int l = LAB.get((y + y0) * w + x + x0)
				if (l == c) { A.put(y * cw + x, (byte) 1); area++ }
				else if (l > 0) { OTHER.put(y * cw + x, FG); anyOther = true }
			}
		}
		if (!anyOther) return 0
		FloatBuffer S = FloatBuffer.allocate(area)
		int m = 0
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				if (A.get(y * cw + x) == (byte) 0) continue
				float v = V.get((y + y0) * w + x + x0)
				if (!Float.isNaN(v) && !Float.isInfinite(v)) { S.put(m, v); m++ }
			}
		}
		if (m == 0) return 0
		double med = sortedMedian(S, 0, m)
		if (med <= gap) return 0
		IntBuffer D2 = IntBuffer.allocate(cn)
		IntBuffer NI = IntBuffer.allocate(cn)
		nearest(OTHER, cw, ch, D2, NI)
		ByteBuffer DIM = ByteBuffer.allocate(cn)
		boolean anyDim = false
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int i = y * cw + x
				if (A.get(i) == (byte) 0) continue
				int g = (y + y0) * w + x + x0
				if (KEEP.get(g) != (byte) 0) continue
				double wt = 1.0d - Math.sqrt((double) D2.get(i)) / range
				if (wt > 1.0d) wt = 1.0d
				if (!(wt > 0.0d)) continue
				if ((double) V.get(g) < gap + (share + delta * wt) * (med - gap)) { DIM.put(i, (byte) 1); anyDim = true }
			}
		}
		if (!anyDim) return 0
		IntBuffer P = IntBuffer.allocate(cn)
		IntBuffer qu = IntBuffer.allocate(cn)
		if (!nearParts(A, DIM, cw, ch, P, qu)) return 0
		return nearLeft(A, DIM, M, x0, y0, w, cw, ch, P, qu)
	}

	/* The 8-connected parts of DIM: those with a pixel on A's rim stay marked in
	 * DIM, the rest are cleared. True when any stayed.
	 */
	static boolean nearParts(ByteBuffer A, ByteBuffer DIM, int cw, int ch, IntBuffer P, IntBuffer qu) {
		int cn = cw * ch
		int part = 0
		boolean any = false
		for (int i = 0; i < cn; i++) {
			if (DIM.get(i) == (byte) 0 || P.get(i) != 0) continue
			part++
			int head = 0, tail = 0
			boolean rim = false
			P.put(i, part)
			qu.put(tail++, i)
			while (head < tail) {
				int j = qu.get(head++)
				int y = Math.floorDiv(j, cw), x = j - y * cw
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					for (int dx = -1; dx <= 1; dx++) {
						if (dx == 0 && dy == 0) continue
						int xx = x + dx
						if (yy < 0 || yy >= ch || xx < 0 || xx >= cw) { rim = true; continue }
						int u = yy * cw + xx
						if (A.get(u) == (byte) 0) { rim = true; continue }
						if (DIM.get(u) != (byte) 0 && P.get(u) == 0) { P.put(u, part); qu.put(tail++, u) }
					}
				}
			}
			if (rim) any = true
			else for (int r = 0; r < tail; r++) DIM.put(qu.get(r), (byte) 0)
		}
		return any
	}

	/* A less DIM: its largest 8-connected piece stays, the first in raster order
	 * on a tie, and every other pixel of A goes from M. With nothing left, nothing
	 * goes. Returns the pixels that went.
	 */
	static int nearLeft(ByteBuffer A, ByteBuffer DIM, ByteBuffer M, int x0, int y0, int w, int cw, int ch, IntBuffer P, IntBuffer qu) {
		int cn = cw * ch
		for (int i = 0; i < cn; i++) P.put(i, 0)
		int piece = 0, bestN = 0, best = 0
		for (int i = 0; i < cn; i++) {
			if (A.get(i) == (byte) 0 || DIM.get(i) != (byte) 0 || P.get(i) != 0) continue
			piece++
			int head = 0, tail = 0
			P.put(i, piece)
			qu.put(tail++, i)
			while (head < tail) {
				int j = qu.get(head++)
				int y = Math.floorDiv(j, cw), x = j - y * cw
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= ch) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= cw) continue
						int u = yy * cw + xx
						if (A.get(u) != (byte) 0 && DIM.get(u) == (byte) 0 && P.get(u) == 0) { P.put(u, piece); qu.put(tail++, u) }
					}
				}
			}
			if (tail > bestN) { bestN = tail; best = piece }
		}
		if (piece == 0) return 0
		int removed = 0
		for (int y = 0; y < ch; y++) {
			for (int x = 0; x < cw; x++) {
				int i = y * cw + x
				if (A.get(i) == (byte) 0 || P.get(i) == best) continue
				M.put((y + y0) * w + x + x0, (byte) 0)
				removed++
			}
		}
		return removed
	}

	// ---------------------------------------------------------------- isolated

	/* Remove isolated nuclei (the head's isolated command: one
	 * button, set per image, nothing to tune). By nuclei makes a cell of every
	 * nucleus it finds, so with a marker in only some cells a nucleus with no
	 * stained cell becomes a nucleus-sized object on whatever speckle lies round
	 * it. A nucleus goes when all three hold:
	 *
	 *   1. THE MASK DOES NOT SURROUND IT: the solid mask covers under ISO_COVER of
	 *      its ring. The ring is its pixels within ISO_RING radii outside it,
	 *      nearer to it than to any other nucleus. The solid mask is the mask
	 *      opened over a disc of ISO_OPEN radii, so thin speckle goes, then its
	 *      holes filled, so a nucleus in a hole of a solid cell still counts.
	 *   2. THE STAIN DOES NOT SURROUND IT EITHER: the ring's median on the landscape
	 *      is no brighter than ISO_WIDTHS widths over the median of the same measure
	 *      at this image's own no-cell spots. A spot is an annulus from 1 to 1.5
	 *      radii, round a pixel outside the solid mask at least ISO_FAR radii from
	 *      every nucleus, so it lies off every nucleus, and under ISO_SPOT_SOLID in
	 *      the solid mask. Evenly through the allowed pixels in reading order, so
	 *      the same image gives the same answer. Median and spread, not a high
	 *      percentile, because with a mask short of the cells real dim cells land
	 *      among the spots, and a percentile would rise to them.
	 *   3. NOR DOES THE NUCLEUS HOLD IT: the median of the nucleus's own pixels on the
	 *      landscape is no brighter than the same cut. A marker that moves into the
	 *      nucleus leaves a dim ring round a stained cell (FKHR on BBBC013:
	 *      225 of the 308 objects the first rule took held it there).
	 *
	 * TOO LITTLE BACKGROUND TO JUDGE BY AND NOTHING GOES: under ISO_MIN_SPOTS spots,
	 * or less ground than a square a radius across. Removing a nucleus takes the
	 * image's word that its surroundings are background, and a dense field gives
	 * none: cells packed too close for a spot, with a rim too thin for the opening,
	 * would otherwise all go, the mask's hole round each nucleus the only evidence.
	 *
	 * What is set per image comes from the image: the radius, the mask and the
	 * yardstick. No brightness holds across stains. A nucleus with under
	 * ISO_MIN_RING ring pixels is not judged, and stays.
	 */
	String isolated(int mid, int lid, int nucId, double radius) {
		ImagePlus mimp = img(mid, "mask")
		ByteBuffer M = maskOf(mimp)
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		FloatBuffer V = floatsOf(img(lid, "landscape"), w, h, "the landscape")
		ImagePlus nimp = img(nucId, "nucleus labels")
		ShortBuffer NU = shortsOf(nimp, w, h, "the nucleus labels")
		String none = "OK|0|0|0|" + Double.toHexString(Double.NaN)
		if (!(radius > 0.0d)) return none
		ByteBuffer NF = ByteBuffer.allocate(n)
		int k = 0
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			if (v != 0) {
				NF.put(i, FG)
				if (v > k) k = v
			}
		}
		if (k == 0) return none
		IntBuffer D2 = IntBuffer.allocate(n)
		IntBuffer NI = IntBuffer.allocate(n)
		nearest(NF, w, h, D2, NI)
		ByteBuffer SOLID = filled(isoOpened(M, ISO_OPEN * radius, w, h), w, h)
		DoubleBuffer Y = DoubleBuffer.allocate(3)
		isoYardstick(SOLID, D2, V, radius, w, h, Y)
		int spots = (int) Y.get(0)
		double cut = Y.get(1)
		boolean enough = spots >= ISO_MIN_SPOTS && Y.get(2) >= radius * radius && !Double.isNaN(cut)
		ByteBuffer GO = ByteBuffer.allocate(k + 1)
		IntBuffer tally = IntBuffer.allocate(2)
		isoJudge(NU, D2, NI, SOLID, V, radius, k, enough, cut, n, GO, tally)
		if (tally.get(0) > 0) {
			for (int i = 0; i < n; i++) {
				if (GO.get(NU.get(i) & 0xffff) != (byte) 0) NU.put(i, (short) 0)
			}
			nimp.updateAndDraw()
		}
		return "OK|" + tally.get(0) + "|" + tally.get(1) + "|" + spots + "|" + Double.toHexString(cut)
	}

	/* The mask M opened over a disc of radius px, in a new buffer: what lies within
	 * radius of a pixel further than radius from the background. No background:
	 * the whole image is further than radius from it. No such pixel: nothing.
	 */
	static ByteBuffer isoOpened(ByteBuffer M, double radius, int w, int h) {
		int n = w * h
		ByteBuffer OUT = ByteBuffer.allocate(n)
		ByteBuffer BG = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG) BG.put(i, FG)
		}
		IntBuffer D2 = IntBuffer.allocate(n)
		IntBuffer NI = IntBuffer.allocate(n)
		nearest(BG, w, h, D2, NI)
		ByteBuffer CORE = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int d = D2.get(i)
			if (d < 0 || Math.sqrt((double) d) > radius) CORE.put(i, FG)
		}
		nearest(CORE, w, h, D2, NI)
		for (int i = 0; i < n; i++) {
			int d = D2.get(i)
			if (d >= 0 && Math.sqrt((double) d) <= radius) OUT.put(i, FG)
		}
		return OUT
	}

	/* The no-cell spots of the rule's second test: Y gets how many were read, the
	 * cut (NaN with none), and the ground they stand for in pixels. At most
	 * ISO_SPOTS spots of ISO_ANNULUS pixels each, the rest passed over evenly, so
	 * the cost does not grow with the image or the radius. A radius under 2 px reads
	 * as 2 for the annulus alone, so it holds pixels enough to take a median of.
	 */
	static void isoYardstick(ByteBuffer SOLID, IntBuffer D2, FloatBuffer V, double radius, int w, int h, DoubleBuffer Y) {
		Y.put(0, 0.0d)
		Y.put(1, Double.NaN)
		Y.put(2, 0.0d)
		double rr = Math.max(radius, 2.0d)
		int R = (int) Math.ceil(1.5d * rr)
		if (h <= 2 * R + 2 || w <= 2 * R + 2) return
		double far = ISO_FAR * radius
		int count = 0
		for (int y = R; y < h - R; y++) {
			for (int x = R; x < w - R; x++) {
				int i = y * w + x
				if (SOLID.get(i) != FG && Math.sqrt((double) D2.get(i)) >= far) count++
			}
		}
		if (count == 0) return
		int side = 2 * R + 1
		IntBuffer OFF = IntBuffer.allocate(side * side)
		int all = 0
		double lo = rr * rr, hi = (1.5d * rr) * (1.5d * rr)
		for (int dy = -R; dy <= R; dy++) {
			for (int dx = -R; dx <= R; dx++) {
				double d = (double) (dx * dx + dy * dy)
				if (d >= lo && d <= hi) {
					OFF.put(all, dy * w + dx)
					all++
				}
			}
		}
		int astep = Math.floorDiv(all + ISO_ANNULUS - 1, ISO_ANNULUS)
		int am = 0
		for (int a = 0; a < all; a += astep) {
			OFF.put(am, OFF.get(a))
			am++
		}
		int stride = Math.floorDiv(count + ISO_SPOTS - 1, ISO_SPOTS)
		DoubleBuffer MED = DoubleBuffer.allocate(Math.floorDiv(count, stride) + 1)
		FloatBuffer S = FloatBuffer.allocate(am)
		int seen = 0, m = 0
		for (int y = R; y < h - R; y++) {
			for (int x = R; x < w - R; x++) {
				int i = y * w + x
				if (SOLID.get(i) == FG || Math.sqrt((double) D2.get(i)) < far) continue
				boolean take = seen % stride == 0
				seen++
				if (!take) continue
				int inSolid = 0
				for (int a = 0; a < am; a++) {
					int j = i + OFF.get(a)
					if (SOLID.get(j) == FG) inSolid++
					S.put(a, V.get(j))
				}
				if ((double) inSolid >= ISO_SPOT_SOLID * (double) am) continue
				MED.put(m, sortedMedian(S, 0, am))
				m++
			}
		}
		Y.put(0, (double) m)
		Y.put(2, (double) m * (double) stride)
		if (m == 0) return
		double med = isoMiddle(MED, m)
		for (int a = 0; a < m; a++) MED.put(a, Math.abs(MED.get(a) - med))
		Y.put(1, med + ISO_WIDTHS * ISO_MAD * isoMiddle(MED, m))
	}

	// The median of B's first m values, which it sorts: the middle one, or the two middle ones' mean, as numpy takes it
	static double isoMiddle(DoubleBuffer B, int m) {
		Arrays.sort(B.array(), 0, m)
		int mid = Math.floorDiv(m, 2)
		if ((m & 1) == 1) return B.get(mid)
		return 0.5d * (B.get(mid - 1) + B.get(mid))
	}

	/* Each nucleus's ring read and judged: GO marks the labels that go, tally gets
	 * how many go and how many were judged. enough false: too little background to
	 * judge by, and every nucleus judged stays.
	 */
	static void isoJudge(ShortBuffer NU, IntBuffer D2, IntBuffer NI, ByteBuffer SOLID, FloatBuffer V, double radius, int k, boolean enough, double cut, int n, ByteBuffer GO, IntBuffer tally) {
		double reach = ISO_RING * radius
		IntBuffer CNT = IntBuffer.allocate(k + 2)
		IntBuffer COV = IntBuffer.allocate(k + 1)
		int total = 0
		for (int i = 0; i < n; i++) {
			if (NU.get(i) != (short) 0 || Math.sqrt((double) D2.get(i)) > reach) continue
			int v = NU.get(NI.get(i)) & 0xffff
			CNT.put(v, CNT.get(v) + 1)
			if (SOLID.get(i) == FG) COV.put(v, COV.get(v) + 1)
			total++
		}
		IntBuffer AT = IntBuffer.allocate(k + 2)
		for (int v = 1; v <= k; v++) AT.put(v + 1, AT.get(v) + CNT.get(v))
		IntBuffer FILL = IntBuffer.allocate(k + 2)
		FloatBuffer S = FloatBuffer.allocate(Math.max(total, 1))
		for (int i = 0; i < n; i++) {
			if (NU.get(i) != (short) 0 || Math.sqrt((double) D2.get(i)) > reach) continue
			int v = NU.get(NI.get(i)) & 0xffff
			S.put(AT.get(v) + FILL.get(v), V.get(i))
			FILL.put(v, FILL.get(v) + 1)
		}
		// Each nucleus's own pixels, for the last look
		IntBuffer NCNT = IntBuffer.allocate(k + 2)
		int inNuclei = 0
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			if (v != 0) {
				NCNT.put(v, NCNT.get(v) + 1)
				inNuclei++
			}
		}
		IntBuffer NAT = IntBuffer.allocate(k + 2)
		for (int v = 1; v <= k; v++) NAT.put(v + 1, NAT.get(v) + NCNT.get(v))
		IntBuffer NFILL = IntBuffer.allocate(k + 2)
		FloatBuffer NS = FloatBuffer.allocate(Math.max(inNuclei, 1))
		for (int i = 0; i < n; i++) {
			int v = NU.get(i) & 0xffff
			if (v != 0) {
				NS.put(NAT.get(v) + NFILL.get(v), V.get(i))
				NFILL.put(v, NFILL.get(v) + 1)
			}
		}
		int gone = 0, judged = 0
		for (int v = 1; v <= k; v++) {
			int c = CNT.get(v)
			if (c < ISO_MIN_RING) continue
			judged++
			if (!enough) continue
			if ((double) COV.get(v) >= ISO_COVER * (double) c) continue
			if (sortedMedian(S, AT.get(v), AT.get(v) + c) > cut) continue
			if (sortedMedian(NS, NAT.get(v), NAT.get(v) + NCNT.get(v)) > cut) continue
			GO.put(v, (byte) 1)
			gone++
		}
		tally.put(0, gone)
		tally.put(1, judged)
	}

	// The nuclei isolated removed as the overlay region the painted windows fill (the head's showiso)
	String showiso(int mid, int allId, int keptId) {
		ImagePlus mimp = img(mid, "mask")
		int w = mimp.getWidth(), h = mimp.getHeight(), n = w * h
		ShortBuffer A = shortsOf(img(allId, "nucleus labels"), w, h, "the nucleus labels")
		ShortBuffer K = shortsOf(img(keptId, "nuclei kept"), w, h, "the nuclei kept")
		ByteProcessor ex = new ByteProcessor(w, h)
		ByteBuffer X = ByteBuffer.wrap((byte[]) ex.getPixels())
		int px = 0
		for (int i = 0; i < n; i++) {
			if (A.get(i) != (short) 0 && K.get(i) == (short) 0) {
				X.put(i, FG)
				px++
			}
		}
		Overlay ov = mimp.getOverlay()
		if (ov != null) {
			int r = ov.getIndex(ISOLATED_ROI)
			while (r >= 0) {
				ov.remove(r)
				r = ov.getIndex(ISOLATED_ROI)
			}
		}
		if (px > 0) {
			ex.setThreshold(255.0d, 255.0d, ImageProcessor.NO_LUT_UPDATE)
			Roi roi = new ThresholdToSelection().convert(ex)
			if (roi != null) {
				roi.setName(ISOLATED_ROI)
				if (ov == null) ov = new Overlay()
				ov.add(roi)
			}
		}
		mimp.setOverlay(ov != null && ov.size() > 0 ? ov : null)
		return "OK|" + px
	}

	// ---------------------------------------------------------------- regions

	/* The nucleus finder: every nucleus of the landscape as
	 * a label. The candidates are the pixels at or above the threshold, holes
	 * filled; with extent > 0 each candidate is then grown and trimmed to its
	 * own extent, the connected pixels at or above background + extent x (its
	 * 95th percentile - background), so the threshold decides which nuclei are
	 * found and the extent where each one's outline lies, dim or bright; with
	 * extent < 0 the extent is the field's own (steepest, below); with
	 * splitPx > 0 touching nuclei are split where their outline narrows (the
	 * distance map's maxima at that prominence, shapeSplit); regions
	 * under minPx dropped.
	 *
	 * A pixel is a candidate when it stands level above its local mean, the
	 * landscape blurred at sigmaPx: the cell chain's local threshold,
	 * level in the landscape's own units. The caller sets the
	 * blur as wide as the image (SpNucleusRegions), so the local mean follows
	 * the field's own nuclei: among bright nuclei it rides well above the
	 * background, and the cytoplasm's dimmer DAPI and clusters of its specks
	 * stay under the cut, while a field whose nuclei are all dim keeps its cut
	 * near the background and finds them. One contrast over the median did
	 * neither on a confocal set: the contrast that found the dim
	 * fields' 21 nuclei took in 5 speck clusters on bright fields, the one that
	 * took in none found 10.
	 * Not Otsu: level x (Otsu - background)
	 * always parts a field in two, so on fields with no
	 * nuclear stain it outlined the vignetting and the cells' faint glow as
	 * nuclei. A field with nothing standing level above its local mean has
	 * none. The level a set wants differs (about 4 for one confocal set, 6 to 8
	 * for BBBC020, 24 to 32 for Galectin-3's Hoechst, which lights the
	 * cytoplasm), so it is searched rather than fixed.
	 *
	 * lowerBase is one cell's nucleus (Subcellular compartments), the landscape
	 * NaN outside its outline: the threshold stays level x (Otsu - background),
	 * the background the mean of Otsu's lower class (the finite pixels under
	 * Otsu's threshold) instead of the median. There the median is the
	 * cytoplasm only while the nucleus covers under about 40% of the outline;
	 * past that it lies inside the nucleus, the extent trims the nucleus to a
	 * core and a level under 1 raises the threshold. The lower class is the
	 * cytoplasm whatever the nucleus's share, and near the median while the
	 * nucleus is a minority (149 cells).
	 */
	String regions(int lid, int oid, int minPx, double level, double extent, double splitPx, boolean lowerBase, double trimPx, double sigmaPx, int sid) {
		if (!lowerBase && !(sigmaPx > 0.0d)) return "ERROR|the local mean's sigma must be above 0, not " + sigmaPx
		ImagePlus limp = img(lid, "nuclear landscape")
		ImageProcessor lp = limp.getProcessor()
		if (!(lp instanceof FloatProcessor)) return "ERROR|" + limp.getTitle() + " is not 32-bit"
		int w = limp.getWidth(), h = limp.getHeight(), n = w * h
		ImagePlus oimp = img(oid, "nucleus regions")
		if (oimp.getBitDepth() != 16 || oimp.getWidth() != w || oimp.getHeight() != h)
			return "ERROR|the nucleus region image must be 16-bit and the landscape's size"
		// the stages' stack, for the debug walk; null when none was asked for
		ImagePlus simp = null
		if (sid != 0) {
			simp = img(sid, "nucleus stages")
			if (simp.getBitDepth() != 8 || simp.getWidth() != w || simp.getHeight() != h || simp.getStackSize() != REGION_STAGES)
				return "ERROR|the nucleus stages must be 8-bit, the landscape's size, " + REGION_STAGES + " slices"
		}
		FloatBuffer V = FloatBuffer.wrap((float[]) lp.getPixels())
		ShortBuffer O = ShortBuffer.wrap((short[]) oimp.getProcessor().getPixels())
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		int m = 0
		for (int i = 0; i < n; i++) {
			float f = V.get(i)
			if (Float.isNaN(f) || Float.isInfinite(f)) continue
			if (f < lo) lo = f
			if (f > hi) hi = f
			m++
		}
		for (int i = 0; i < n; i++) O.put(i, (short) 0)
		if (!(hi > lo)) { oimp.updateAndDraw(); return "OK|0|0|0|0" }
		// Otsu's threshold only for one cell's nucleus, whose background it sets
		double thr = lowerBase ? otsu(V, n, lo, hi) : 0.0d
		// the background: the median of every finite value, as nuclei's, or
		// with lowerBase the mean of those under Otsu's threshold
		double bg = 0.0d
		if (!lowerBase || level != 1.0d || extent > 0.0d) {
			FloatBuffer S = FloatBuffer.allocate(m)
			int j = 0
			for (int i = 0; i < n; i++) {
				float f = V.get(i)
				if (!Float.isNaN(f) && !Float.isInfinite(f)) { S.put(j, f); j++ }
			}
			double sumLo = 0.0d
			int nLo = 0
			if (lowerBase) {
				for (int i = 0; i < j; i++) { double v = (double) S.get(i); if (v < thr) { sumLo += v; nLo++ } }
			}
			if (nLo > 0) bg = sumLo / (double) nLo
			else bg = (double) median(S, m)
		}
		ByteBuffer M = ByteBuffer.allocate(n)
		if (!lowerBase) {
			// the local threshold: level over the landscape's Gaussian local mean
			FloatProcessor lm = (FloatProcessor) lp.duplicate()
			new GaussianBlur().blurGaussian(lm, sigmaPx, sigmaPx, 0.0002d)
			float[] L = (float[]) lm.getPixels()
			double lsum = 0.0d
			int ln = 0
			for (int i = 0; i < n; i++) {
				float f = V.get(i)
				// the difference as a float, as ImageJ's Subtract leaves it
				float d = (float) ((double) f - (double) L[i])
				M.put(i, (!Float.isNaN(f) && (double) d >= level) ? FG : (byte) 0)
				if (!Float.isNaN(L[i])) { lsum += (double) L[i]; ln++ }
			}
			// answered as the cut at the local mean's average over the field
			thr = (ln > 0 ? lsum / (double) ln : bg) + level
		} else {
			if (level != 1.0d) thr = bg + level * (thr - bg)
			for (int i = 0; i < n; i++) {
				float f = V.get(i)
				M.put(i, (!Float.isNaN(f) && (double) f >= thr) ? FG : (byte) 0)
			}
		}
		M = filled(M, w, h)
		if (simp != null) stageOut(simp, 1, M, n)
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(M, C, q, w, n)
		if (extent < 0.0d) extent = (k > 0 && !lowerBase) ? steepest(V, C, k, w, h, bg, minPx) : 0.0d
		double used = k > 0 ? extent : 0.0d
		if (extent > 0.0d && k > 0) {
			if (lowerBase) M = extend(V, C, k, w, h, bg, extent)
			else {
				/* EACH NUCLEUS OUTLINED AT ITS OWN HEIGHT: a
				 * dim nucleus touching a bright one shares its candidate, and cut
				 * at the bright one's height it came out half size or not at all
				 * (12 of BBBC020's outlined nuclei at the measured share). The
				 * candidates are parted at their peaks, each part outlined at its
				 * own height; then what is left of a candidate where a typical
				 * nucleus fits, a dim one with no peak of its own on a bright
				 * one's flank.
				 */
				ByteBuffer T = M
				IntBuffer P = IntBuffer.allocate(n)
				int np = parted(V, T, w, h, PEAK_SHARE * level, P)
				M = extend(V, P, np, w, h, bg, extent, true)
				M = leftover(V, T, M, w, h, bg, extent, minPx, trimPx)
			}
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, w, n)
		}
		if (simp != null) stageOut(simp, 2, M, n)
		if (trimPx >= 0.5d && k > 0) {
			M = trimmed(M, C, k, V, w, h, bg, trimPx)
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, w, n)
		}
		if (simp != null) stageOut(simp, 3, M, n)
		// the regions before the split, to count those it parted
		IntBuffer pre = null
		int kPre = 0
		if (splitPx > 0.0d && k > 0) {
			pre = C
			kPre = k
			M = shapeSplit(M, C, k, V, w, h, bg, splitPx, minPx)
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, w, n)
		}
		if (simp != null) stageOut(simp, 4, M, n)
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer relab = IntBuffer.allocate(k + 1)
		int kept = 0
		for (int c = 1; c <= k; c++) {
			if (area.get(c) >= minPx) { kept++; relab.put(c, kept) }
		}
		if (kept > 65535) return "ERROR|more than 65535 nucleus regions"
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0) O.put(i, (short) relab.get(c))
		}
		oimp.updateAndDraw()
		if (simp != null) {
			ByteBuffer S5 = ByteBuffer.wrap((byte[]) simp.getStack().getPixels(REGION_STAGES))
			for (int i = 0; i < n; i++) S5.put(i, (O.get(i) & 0xffff) > 0 ? FG : (byte) 0)
			simp.updateAndDraw()
		}
		// the typical radius: the median over the regions of each one's largest
		// distance-map value
		double rad = 0.0d
		if (kept > 0) {
			ByteProcessor bp = new ByteProcessor(w, h)
			ByteBuffer K = ByteBuffer.wrap((byte[]) bp.getPixels())
			for (int i = 0; i < n; i++) if ((O.get(i) & 0xffff) > 0) K.put(i, FG)
			FloatBuffer E = FloatBuffer.wrap((float[]) new EDM().makeFloatEDM(bp, 0, false).getPixels())
			FloatBuffer mx = FloatBuffer.allocate(kept + 1)
			for (int i = 0; i < n; i++) {
				int v = O.get(i) & 0xffff
				if (v > 0 && E.get(i) > mx.get(v)) mx.put(v, E.get(i))
			}
			FloatBuffer R = FloatBuffer.allocate(kept)
			for (int v = 1; v <= kept; v++) R.put(v - 1, mx.get(v))
			rad = (double) median(R, kept)
		}
		// the regions the split parted: those holding two or more of the kept
		int parted = 0
		if (pre != null && kept > 0) {
			IntBuffer from = IntBuffer.allocate(kept + 1)
			IntBuffer pieces = IntBuffer.allocate(kPre + 1)
			for (int i = 0; i < n; i++) {
				int v = O.get(i) & 0xffff
				if (v == 0 || from.get(v) != 0) continue
				int p = pre.get(i)
				from.put(v, p)
				if (p > 0) pieces.put(p, pieces.get(p) + 1)
			}
			for (int p = 1; p <= kPre; p++) if (pieces.get(p) > 1) parted++
		}
		return "OK|" + kept + "|" + String.format("%a", thr) + "|" + String.format("%a", rad) + "|" + parted +
			"|" + String.format("%a", used)
	}

	// One stage of regions' mask M into slice s of the stages' stack, as it stands
	static void stageOut(ImagePlus simp, int s, ByteBuffer M, int n) {
		ByteBuffer S = ByteBuffer.wrap((byte[]) simp.getStack().getPixels(s))
		for (int i = 0; i < n; i++) S.put(i, M.get(i))
	}

	// Otsu's threshold over 256 bins of the finite range lo..hi, as regions has always taken it
	static double otsu(FloatBuffer V, int n, double lo, double hi) {
		IntBuffer hist = IntBuffer.allocate(256)
		double span = hi - lo
		for (int i = 0; i < n; i++) {
			float f = V.get(i)
			if (Float.isNaN(f) || Float.isInfinite(f)) continue
			int b = (int) (((double) f - lo) / span * 255.0d)
			if (b < 0) b = 0
			if (b > 255) b = 255
			hist.put(b, hist.get(b) + 1)
		}
		double total = 0, sumAll = 0
		for (int b = 0; b < 256; b++) { total += hist.get(b); sumAll += (double) b * hist.get(b) }
		double wB = 0, sumB = 0, best = -1
		int cut = 0
		for (int b = 0; b < 256; b++) {
			wB += hist.get(b)
			if (wB == 0) continue
			double wF = total - wB
			if (wF == 0) break
			sumB += (double) b * hist.get(b)
			double mB = sumB / wB, mF = (sumAll - sumB) / wF
			double between = wB * wF * (mB - mF) * (mB - mF)
			if (between > best) { best = between; cut = b }
		}
		return lo + (cut + 1) * span / 255.0d
	}

	/* Each of the k candidates of C grown and trimmed to its own extent: its
	 * floor is bg + extent x (its 95th percentile - bg); its pixels at or above
	 * the floor seed a flood, bright first, over every pixel at or above the
	 * floor of the label reaching it. Returns the nuclei as a 0/255 mask, holes
	 * filled. Two that grow into each other become one object, and the split
	 * after decides whether they are two: a dim nucleus the threshold found as
	 * several bright patches grew back into one.
	 */
	static ByteBuffer extend(FloatBuffer V, IntBuffer C, int k, int w, int h, double bg, double extent) {
		return extend(V, C, k, w, h, bg, extent, false)
	}

	// The same; with own, each label grows only in its own zone: its region of
	// C, and outside every region the pixels nearest to it (regions' parts: a
	// dim part's outline never climbs a bright one's flank, nor runs round it
	// below the threshold for the hole fill to close)
	static ByteBuffer extend(FloatBuffer V, IntBuffer C, int k, int w, int h, double bg, double extent, boolean own) {
		int n = w * h
		IntBuffer L = grown(V, C, k, w, h, bg, extent, own)
		ByteBuffer out = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) out.put(i, L.get(i) > 0 ? FG : (byte) 0)
		return filled(out, w, h)
	}

	// extend's flood: each pixel the candidates grow to, labelled with its candidate (1..k)
	static IntBuffer grown(FloatBuffer V, IntBuffer C, int k, int w, int h, double bg, double extent) {
		return grown(V, C, k, w, h, bg, extent, false)
	}

	static IntBuffer grown(FloatBuffer V, IntBuffer C, int k, int w, int h, double bg, double extent, boolean own) {
		int n = w * h
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer at = IntBuffer.allocate(k + 2)
		for (int c = 1; c <= k; c++) at.put(c + 1, at.get(c) + area.get(c))
		int tot = at.get(k + 1)
		FloatBuffer vals = FloatBuffer.allocate(Math.max(tot, 1))
		IntBuffer fillAt = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			vals.put(at.get(c) + fillAt.get(c), V.get(i))
			fillAt.put(c, fillAt.get(c) + 1)
		}
		float[] arr = vals.array()
		FloatBuffer floors = FloatBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			int a = at.get(c), b = at.get(c + 1)
			Arrays.sort(arr, a, b)
			int p = a + (int) Math.floor(0.95d * (double) (b - a - 1))
			double top = (double) vals.get(p)
			floors.put(c, (float) (bg + extent * (top - bg)))
		}
		IntBuffer L = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && V.get(i) >= floors.get(c)) L.put(i, c)
		}
		/* A NaN pixel is left out of the flood's mask, by Float.isNaN. Under
		 * @CompileStatic every float comparison compiles to DCMPG, which puts NaN
		 * above everything ("NaN >= x" is true, unlike Java), so a nucleus grown
		 * beside NaN flooded every NaN pixel connected to it; negating the test
		 * floods the same way. A caller blanks what lies outside a
		 * cell to NaN; levels() gives a pixel outside the mask the top level, and
		 * the hole fill sees it as background.
		 */
		ByteBuffer all = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) all.put(i, Float.isNaN(V.get(i)) ? (byte) 0 : FG)
		IntBuffer alt = levels(V, all, n, true)
		IntBuffer zone = null
		if (own) {
			zone = IntBuffer.allocate(n)
			ByteBuffer F0 = ByteBuffer.allocate(n)
			for (int i = 0; i < n; i++) if (C.get(i) > 0) F0.put(i, FG)
			IntBuffer D2 = IntBuffer.allocate(n)
			IntBuffer NI = IntBuffer.allocate(n)
			nearest(F0, w, h, D2, NI)
			for (int i = 0; i < n; i++) {
				int c = C.get(i)
				if (c == 0 && NI.get(i) >= 0) c = C.get(NI.get(i))
				zone.put(i, c)
			}
		}
		flood(all, alt, L, w, h, V, floors, zone)
		return L
	}

	/* The candidates of the 0/255 mask T parted at their peaks:
	 * every pixel taken brightest first (then by index), a pixel
	 * with no part beside it starts one, its peak. Where two parts meet, the
	 * one whose peak stands under hd over the meeting pixel joins the one with
	 * the brighter peak; one standing at least hd stays a part of its own
	 * (its dynamic, as h-maxima take it). Each pixel joins the part of its
	 * brightest neighbour taken before it, so a border between two parts runs
	 * down their valley. A NaN pixel is in no part. Writes the parts into P,
	 * 1..np in the raster order of their first pixel; returns np.
	 */
	static int parted(FloatBuffer V, ByteBuffer T, int w, int h, double hd, IntBuffer P) {
		int n = w * h
		int m = 0
		for (int i = 0; i < n; i++) if (T.get(i) == FG && !Float.isNaN(V.get(i))) m++
		// sort keys: the value's bits made to order as floats do, brightest first
		// (32 bits from bit 31), then the index (bits 0 to 30)
		LongBuffer K = LongBuffer.allocate(m)
		int j = 0
		for (int i = 0; i < n; i++) {
			if (T.get(i) != FG || Float.isNaN(V.get(i))) continue
			int s = Float.floatToIntBits(V.get(i))
			if (s < 0) s = s ^ 0x7fffffff
			K.put(j, ((((long) Integer.MAX_VALUE) - (long) s) << 31) | (long) i)
			j++
		}
		Arrays.sort(K.array())
		// parent: -1 not yet taken; a part's root is its peak. rank: each taken pixel's place in the order
		IntBuffer parent = IntBuffer.allocate(n)
		IntBuffer rank = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) parent.put(i, -1)
		IntBuffer roots = IntBuffer.allocate(8)
		for (int t = 0; t < m; t++) {
			int i = (int) (K.get(t) & 0x7fffffffL)
			double v = (double) V.get(i)
			int y = Math.floorDiv(i, w), x = i - y * w
			int c = 0
			int up = -1
			for (int dy = -1; dy <= 1; dy++) {
				int yy = y + dy
				if (yy < 0 || yy >= h) continue
				for (int dx = -1; dx <= 1; dx++) {
					int xx = x + dx
					if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue
					int jj = yy * w + xx
					if (parent.get(jj) < 0) continue
					if (up < 0 || rank.get(jj) < rank.get(up)) up = jj
					int r = root(parent, jj)
					boolean dup = false
					for (int a = 0; a < c; a++) if (roots.get(a) == r) dup = true
					if (!dup) { roots.put(c, r); c++ }
				}
			}
			rank.put(i, t)
			if (c == 0) { parent.put(i, i); continue }
			int r0 = roots.get(0)
			for (int a = 1; a < c; a++) if (rank.get(roots.get(a)) < rank.get(r0)) r0 = roots.get(a)
			for (int a = 0; a < c; a++) {
				int r = roots.get(a)
				if (r == r0) continue
				int pk = (int) (K.get(rank.get(r)) & 0x7fffffffL)
				if ((double) V.get(pk) - v < hd) parent.put(r, r0)
			}
			parent.put(i, root(parent, up))
		}
		IntBuffer lab = IntBuffer.allocate(n)
		int np = 0
		for (int i = 0; i < n; i++) {
			P.put(i, 0)
			if (parent.get(i) < 0) continue
			int r = root(parent, i)
			int l = lab.get(r)
			if (l == 0) { np++; l = np; lab.put(r, l) }
			P.put(i, l)
		}
		return np
	}

	/* What regions' outlines E left of its candidates T:
	 * a dim nucleus on a bright one's flank has no peak of its own and stays
	 * inside its part's skirt. T less E, opened by the trim's disc of radius r
	 * (none under 0.5), in 8-connected pieces; each piece of at least minPx
	 * outlined at the extent of its own height (95th percentile - bg), less
	 * every pixel touching E, is a nucleus when it keeps minPx pixels and a
	 * disc of LEFTOVER_FIT x the typical radius fits in it: the median over
	 * E's objects of at least minPx of each one's largest distance-map value.
	 * Without the disc, the glow between bright nuclei came in as nuclei (55
	 * on BBBC020). A field with no object of minPx in E adds none. Returns E
	 * with the nuclei added, each with its holes filled.
	 */
	static ByteBuffer leftover(FloatBuffer V, ByteBuffer T, ByteBuffer E, int w, int h, double bg, double extent, int minPx, double r) {
		int n = w * h
		ByteProcessor bp = new ByteProcessor(w, h)
		ByteBuffer B = ByteBuffer.wrap((byte[]) bp.getPixels())
		boolean any = false
		for (int i = 0; i < n; i++) {
			boolean on = T.get(i) == FG && E.get(i) != FG
			B.put(i, on ? FG : (byte) 0)
			if (on) any = true
		}
		if (!any) return E
		if (r >= 0.5d) {
			RankFilters rf = new RankFilters()
			rf.rank(bp, r, RankFilters.MIN)
			rf.rank(bp, r, RankFilters.MAX)
		}
		ByteBuffer O = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) O.put(i, (B.get(i) == FG && T.get(i) == FG && E.get(i) != FG) ? FG : (byte) 0)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(O, P, q, w, n)
		if (np == 0) return E
		// the typical radius of the nuclei drawn
		IntBuffer C = IntBuffer.allocate(n)
		int k = labelComponents(E, C, q, w, n)
		IntBuffer cArea = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) cArea.put(c, cArea.get(c) + 1) }
		FloatBuffer ED = edmOf(E, w, h)
		FloatBuffer cMax = FloatBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0 && ED.get(i) > cMax.get(c)) cMax.put(c, ED.get(i)) }
		int nBig = 0
		for (int c = 1; c <= k; c++) if (cArea.get(c) >= minPx) nBig++
		if (nBig == 0) return E
		FloatBuffer R = FloatBuffer.allocate(nBig)
		int j = 0
		for (int c = 1; c <= k; c++) if (cArea.get(c) >= minPx) { R.put(j, cMax.get(c)); j++ }
		double need = LEFTOVER_FIT * (double) median(R, nBig)
		// each piece at its own height, a pixel off the nuclei drawn
		FloatBuffer top = p95Of(V, P, np, n)
		IntBuffer area = IntBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0) area.put(p, area.get(p) + 1) }
		FloatBuffer floors = FloatBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) floors.put(p, (float) (bg + extent * ((double) top.get(p) - bg)))
		ByteBuffer NB = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int p = P.get(i)
			if (p == 0 || area.get(p) < minPx) continue
			float f = V.get(i)
			if (Float.isNaN(f) || f < floors.get(p)) continue
			if (touches(E, i, w, h)) continue
			NB.put(i, FG)
		}
		FloatBuffer ND = edmOf(NB, w, h)
		IntBuffer cnt = IntBuffer.allocate(np + 1)
		FloatBuffer pMax = FloatBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) {
			if (NB.get(i) != FG) continue
			int p = P.get(i)
			cnt.put(p, cnt.get(p) + 1)
			if (ND.get(i) > pMax.get(p)) pMax.put(p, ND.get(i))
		}
		ByteBuffer A = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			if (NB.get(i) != FG) continue
			int p = P.get(i)
			if (cnt.get(p) >= minPx && (double) pMax.get(p) >= need) A.put(i, FG)
		}
		A = filled(A, w, h)
		ByteBuffer out = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) out.put(i, (E.get(i) == FG || A.get(i) == FG) ? FG : (byte) 0)
		return out
	}

	// Whether pixel i of M or one of its 8-neighbours is 255
	static boolean touches(ByteBuffer M, int i, int w, int h) {
		int y = Math.floorDiv(i, w), x = i - y * w
		for (int dy = -1; dy <= 1; dy++) {
			int yy = y + dy
			if (yy < 0 || yy >= h) continue
			for (int dx = -1; dx <= 1; dx++) {
				int xx = x + dx
				if (xx < 0 || xx >= w) continue
				if (M.get(yy * w + xx) == FG) return true
			}
		}
		return false
	}

	// ImageJ's float distance map of a 0/255 mask (EDM.makeFloatEDM, the image's edge not background)
	static FloatBuffer edmOf(ByteBuffer M, int w, int h) {
		int n = w * h
		ByteProcessor bp = new ByteProcessor(w, h)
		ByteBuffer B = ByteBuffer.wrap((byte[]) bp.getPixels())
		for (int i = 0; i < n; i++) B.put(i, M.get(i))
		return FloatBuffer.wrap((float[]) new EDM().makeFloatEDM(bp, 0, false).getPixels())
	}

	/* The outline height measured from the field: the share of each nucleus's own
	 * height at which the field's nucleus edges are steepest. The candidates of
	 * C (1..k) of at least minPx, each grown at OUTLINE_LOW of its height
	 * (grown), so its skirt is in; at each grown pixel off the image's border
	 * the gradient magnitude of V (central differences) over its candidate's
	 * height (its 95th percentile - bg, as extend takes it), so a dim nucleus's
	 * edge counts as a bright one's, binned by the pixel's level as a share of
	 * that height; the share is the bin whose mean is largest, refined by a
	 * parabola through it and its neighbours, clamped, and pulled toward
	 * OUTLINE_FALLBACK by n / (n + OUTLINE_PRIOR): one nucleus's own edge is a
	 * noisy measure of a field's (on BBBC039 a single nucleus missed the
	 * field's share by 0.09 at the median and 0.26 at the 90th percentile,
	 * three by 0.03 and 0.08).
	 * A blurred step is steepest at half its height, where the outline sat
	 * (extent 0.5); where nuclei carry a haze they are steepest higher, and 0.5
	 * drew them wide and joined neighbours through the haze (BBBC020: 0.63
	 * measured, F1 0.871 at 0.5 against 0.939; BBBC039 0.39, 0.966 against
	 * 0.970).
	 */
	static double steepest(FloatBuffer V, IntBuffer C, int k, int w, int h, double bg, int minPx) {
		int n = w * h
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer keep = IntBuffer.allocate(k + 1)
		int m = 0
		for (int c = 1; c <= k; c++) if (area.get(c) >= minPx) { m++; keep.put(c, m) }
		if (m == 0) return OUTLINE_FALLBACK
		IntBuffer K = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) K.put(i, keep.get(c)) }
		FloatBuffer top = p95Of(V, K, m, n)
		IntBuffer L = grown(V, K, m, w, h, bg, OUTLINE_LOW)
		int nb = (int) Math.round(1.0d / OUTLINE_BIN)
		int b0 = (int) Math.round(OUTLINE_LOW / OUTLINE_BIN)
		DoubleBuffer sums = DoubleBuffer.allocate(nb)
		IntBuffer cnts = IntBuffer.allocate(nb)
		for (int y = 1; y < h - 1; y++) {
			for (int x = 1; x < w - 1; x++) {
				int i = y * w + x
				int c = L.get(i)
				if (c == 0) continue
				double hgt = (double) top.get(c) - bg
				if (!(hgt > 1e-6d)) hgt = 1e-6d
				double gx = 0.5d * ((double) V.get(i + 1) - (double) V.get(i - 1))
				double gy = 0.5d * ((double) V.get(i + w) - (double) V.get(i - w))
				double s = ((double) V.get(i) - bg) / hgt
				int b = (int) Math.floor(s / OUTLINE_BIN)
				if (b < b0 || b >= nb) continue
				sums.put(b, sums.get(b) + Math.sqrt(gx * gx + gy * gy) / hgt)
				cnts.put(b, cnts.get(b) + 1)
			}
		}
		DoubleBuffer mean = DoubleBuffer.allocate(nb)
		int best = 0
		for (int b = 0; b < nb; b++) {
			mean.put(b, cnts.get(b) >= OUTLINE_MIN_PX ? sums.get(b) / (double) cnts.get(b) : -1.0d)
			if (mean.get(b) > mean.get(best)) best = b
		}
		if (!(mean.get(best) > 0.0d)) return OUTLINE_FALLBACK
		double share = ((double) best + 0.5d) * OUTLINE_BIN
		if (best > 0 && best < nb - 1 && mean.get(best - 1) > 0.0d && mean.get(best + 1) > 0.0d) {
			double a = mean.get(best - 1), bm = mean.get(best), cm = mean.get(best + 1)
			double den = a - 2.0d * bm + cm
			if (den < 0.0d) share += OUTLINE_BIN * 0.5d * (a - cm) / den
		}
		share = Math.min(Math.max(share, OUTLINE_CLAMP_LO), OUTLINE_CLAMP_HI)
		return OUTLINE_FALLBACK + (share - OUTLINE_FALLBACK) * (double) m / ((double) m + OUTLINE_PRIOR)
	}

	/* The trim: the regions of M (labelled 1..k in C) opened, a
	 * minimum then a maximum of radius r (ImageJ's RankFilters, which reads past
	 * the image's edge as its edge pixels, so a nucleus the edge cuts keeps its
	 * sliver), kept inside M; of the pieces the opening leaves, those under
	 * TRIM_DIM of their region's brightest piece's height (95th percentile -
	 * bg) dropped. What hangs off a nucleus by a neck narrower than the disc
	 * and is dimmer goes - the cytoplasm's DAPI the extent grew onto a nucleus
	 * or a knot of process - and two touching nuclei of
	 * like brightness both stay, for the split. A greyscale opening of the
	 * landscape that wide was no substitute: it lowers a blurred nucleus's
	 * dome, and lost dim nuclei whole (165 at contrast 33 fell to 49).
	 * Returns a 0/255 mask.
	 */
	static ByteBuffer trimmed(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, int w, int h, double bg, double r) {
		int n = w * h
		ByteProcessor bp = new ByteProcessor(w, h)
		ByteBuffer B = ByteBuffer.wrap((byte[]) bp.getPixels())
		for (int i = 0; i < n; i++) B.put(i, M.get(i))
		RankFilters rf = new RankFilters()
		rf.rank(bp, r, RankFilters.MIN)
		rf.rank(bp, r, RankFilters.MAX)
		ByteBuffer O = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) O.put(i, (B.get(i) == FG && M.get(i) == FG) ? FG : (byte) 0)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(O, P, q, w, n)
		ByteBuffer out = ByteBuffer.allocate(n)
		if (np == 0) return out
		FloatBuffer top = p95Of(V, P, np, n)
		// each piece's region, and each region's brightest piece
		IntBuffer owner = IntBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0) owner.put(p, C.get(i)) }
		DoubleBuffer best = DoubleBuffer.allocate(k + 1)
		for (int p = 1; p <= np; p++) {
			int c = owner.get(p)
			double v = (double) top.get(p) - bg
			if (v > best.get(c)) best.put(c, v)
		}
		ByteBuffer keep = ByteBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) {
			double v = (double) top.get(p) - bg
			if (v >= TRIM_DIM * best.get(owner.get(p))) keep.put(p, (byte) 1)
		}
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0 && keep.get(p) == (byte) 1) out.put(i, FG) }
		return out
	}

	// Each of labels 1..k of L: its 95th percentile of V, as extend takes it
	static FloatBuffer p95Of(FloatBuffer V, IntBuffer L, int k, int n) {
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = L.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer at = IntBuffer.allocate(k + 2)
		for (int c = 1; c <= k; c++) at.put(c + 1, at.get(c) + area.get(c))
		FloatBuffer vals = FloatBuffer.allocate(Math.max(at.get(k + 1), 1))
		IntBuffer fillAt = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = L.get(i)
			if (c == 0) continue
			vals.put(at.get(c) + fillAt.get(c), V.get(i))
			fillAt.put(c, fillAt.get(c) + 1)
		}
		float[] arr = vals.array()
		FloatBuffer out = FloatBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			int a = at.get(c), b = at.get(c + 1)
			Arrays.sort(arr, a, b)
			out.put(c, vals.get(a + (int) Math.floor(0.95d * (double) (b - a - 1))))
		}
		return out
	}

	/* The objects of the 0/255 mask M (labelled 1..k in C) split where an
	 * outline narrows, as Process > Binary > Watershed does, after the dark lines across
	 * them are cut (darkLines): the distance map of the cut mask, whose maxima
	 * at the prominence seed a flood from the peaks down over M, the cut lines
	 * last; pieces under minPx merge into the neighbour they share the longest
	 * border with. Returns the pieces as a 0/255 mask with a line between
	 * neighbours.
	 */
	static ByteBuffer shapeSplit(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, int w, int h, double bg, double prom, int minPx) {
		int n = w * h
		ByteBuffer S = darkLines(M, C, k, V, w, h, bg, CUT_SHARE * Math.sqrt((double) minPx / Math.PI))
		ByteProcessor bp = new ByteProcessor(w, h, S.array())
		FloatProcessor edm = new EDM().makeFloatEDM(bp, 0, false)
		ByteProcessor pts = new MaximumFinder().findMaxima(edm, prom, ImageProcessor.NO_THRESHOLD, MaximumFinder.SINGLE_POINTS, false, true)
		IntBuffer L = IntBuffer.allocate(n)
		int seeds = pointSeeds(ByteBuffer.wrap((byte[]) pts.getPixels()), M, L, n)
		IntBuffer alt = levels(FloatBuffer.wrap((float[]) edm.getPixels()), M, n, true)
		flood(M, alt, L, w, h, null, null)
		// an object no maximum reached keeps a label of its own
		int nextLab = seeds
		IntBuffer own = IntBuffer.allocate(n + 1)
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || L.get(i) != 0) continue
			int c = C.get(i)
			if (own.get(c) == 0) { nextLab++; own.put(c, nextLab) }
			L.put(i, own.get(c))
		}
		IntBuffer parent = IntBuffer.allocate(nextLab + 1)
		for (int a = 0; a <= nextLab; a++) parent.put(a, a)
		if (minPx > 0) mergeSmall(L, parent, w, h, nextLab, minPx, null)
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > 0) L.put(i, root(parent, a)) }
		ByteBuffer out = ByteBuffer.allocate(n)
		drawPieces(L, out, w, h)
		return out
	}

	/* The dark lines across the regions of M (labelled 1..k in C), cut out: the
	 * landscape closed (ImageJ's maximum then minimum, radius r, half the
	 * smallest nucleus's radius), less the landscape, is how far each pixel
	 * lies under the bright on either side of it within the disc; a pixel of a
	 * region lying more than CUT_DEPTH of that region's height (its 95th
	 * percentile over bg, as the extent takes it) under it is on a dark line.
	 * Those pixels leave the mask, and the holes that leaves are filled again:
	 * a dark spot inside a nucleus (a nucleolus, the chromatin's texture) is
	 * enclosed and comes back, and only a line that reaches the outline cuts;
	 * a cut piece shorter than the disc is wide comes back too (a notch).
	 * Two touching nuclei often meet with no narrowing of their outline at all,
	 * only the dim line between them (BBBC039: 118 of 147 merged pairs had no
	 * neck on the distance map), which the cut turns into one. Returns the cut
	 * mask, 0/255, inside M.
	 */
	static ByteBuffer darkLines(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, int w, int h, double bg, double r) {
		int n = w * h
		ByteBuffer S = ByteBuffer.allocate(n)
		if (r < 0.5d || k == 0) {
			for (int i = 0; i < n; i++) S.put(i, M.get(i))
			return S
		}
		FloatProcessor fp = new FloatProcessor(w, h)
		FloatBuffer Z = FloatBuffer.wrap((float[]) fp.getPixels())
		for (int i = 0; i < n; i++) Z.put(i, V.get(i))
		RankFilters rf = new RankFilters()
		rf.rank(fp, r, RankFilters.MAX)
		rf.rank(fp, r, RankFilters.MIN)
		FloatBuffer top = p95Of(V, C, k, n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0 || M.get(i) != FG) continue
			double hgt = (double) top.get(c) - bg
			if (!(hgt > 0.0d)) hgt = 1e-6d
			double under = (double) Z.get(i) - (double) V.get(i)
			if (!(under > CUT_DEPTH * hgt)) S.put(i, FG)
		}
		S = filled(S, w, h)
		for (int i = 0; i < n; i++) if (M.get(i) != FG) S.put(i, (byte) 0)
		// a cut piece shorter than the disc is wide (its bounding box's diagonal)
		// is a notch, not a line, and goes back: a few dark pixels at an outline
		// moved a nucleus's distance-map peak and lost a split (BBBC020 jw-1h 5)
		ByteBuffer R = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) if (M.get(i) == FG && S.get(i) != FG) R.put(i, FG)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(R, P, q, w, n)
		if (np == 0) return S
		IntBuffer x0 = IntBuffer.allocate(np + 1), x1 = IntBuffer.allocate(np + 1)
		IntBuffer y0 = IntBuffer.allocate(np + 1), y1 = IntBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) { x0.put(p, w); y0.put(p, h); x1.put(p, -1); y1.put(p, -1) }
		for (int i = 0; i < n; i++) {
			int p = P.get(i)
			if (p == 0) continue
			int y = Math.floorDiv(i, w), x = i - y * w
			if (x < x0.get(p)) x0.put(p, x)
			if (x > x1.get(p)) x1.put(p, x)
			if (y < y0.get(p)) y0.put(p, y)
			if (y > y1.get(p)) y1.put(p, y)
		}
		ByteBuffer back = ByteBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) {
			double dx = (double) (x1.get(p) - x0.get(p) + 1), dy = (double) (y1.get(p) - y0.get(p) + 1)
			if (Math.sqrt(dx * dx + dy * dy) < 2.0d * r) back.put(p, (byte) 1)
		}
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0 && back.get(p) == (byte) 1) S.put(i, FG) }
		return S
	}

	// The labelled pieces of L into out as 0/255, less a line on the lower label's
	// side wherever two pieces meet, so no two are 8-connected (as split draws them)
	static void drawPieces(IntBuffer L, ByteBuffer out, int w, int h) {
		int n = w * h
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			boolean on = a > 0
			if (on) {
				int y = Math.floorDiv(i, w), x = i - y * w
				for (int dy = -1; dy <= 1 && on; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						if (L.get(yy * w + xx) > a) { on = false; break }
					}
				}
			}
			out.put(i, on ? FG : (byte) 0)
		}
	}

	// A binary min-heap of (key, pixel), grown as needed; stale entries are left
	// for the caller to skip (lazy deletion).
	static final class MinHeap {
		DoubleBuffer keys
		IntBuffer vals
		int size = 0
		MinHeap(int cap) {
			keys = DoubleBuffer.allocate(Math.max(16, cap))
			vals = IntBuffer.allocate(Math.max(16, cap))
		}
		void push(double k, int v) {
			if (size == keys.capacity()) {
				DoubleBuffer nk = DoubleBuffer.allocate(size * 2)
				IntBuffer nv = IntBuffer.allocate(size * 2)
				for (int i = 0; i < size; i++) { nk.put(i, keys.get(i)); nv.put(i, vals.get(i)) }
				keys = nk
				vals = nv
			}
			int i = size
			size++
			while (i > 0) {
				int up = (i - 1) >> 1
				if (keys.get(up) <= k) break
				keys.put(i, keys.get(up))
				vals.put(i, vals.get(up))
				i = up
			}
			keys.put(i, k)
			vals.put(i, v)
		}
		double topKey() { return keys.get(0) }
		int pop() {
			int top = vals.get(0)
			size--
			if (size == 0) return top
			double k = keys.get(size)
			int v = vals.get(size)
			int i = 0
			while (true) {
				int c = 2 * i + 1
				if (c >= size) break
				if (c + 1 < size && keys.get(c + 1) < keys.get(c)) c++
				if (keys.get(c) >= k) break
				keys.put(i, keys.get(c))
				vals.put(i, vals.get(c))
				i = c
			}
			keys.put(i, k)
			vals.put(i, v)
			return top
		}
	}

	// Each 255 point inside the mask becomes a seed of its own label. Returns the count.
	static int pointSeeds(ByteBuffer P, ByteBuffer M, IntBuffer L, int n) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (P.get(i) == FG && M.get(i) == FG) { k++; L.put(i, k) }
		}
		return k
	}

	// The landscape as levels 0..NLEV-1 over its range inside the mask; negate
	// floods the bright end first. Outside the mask, and NaN, the top level.
	static IntBuffer levels(FloatBuffer V, ByteBuffer M, int n, boolean negate) {
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG) continue
			float f = V.get(i)
			if (Float.isNaN(f)) continue
			double v = negate ? -(double) f : (double) f
			if (v < lo) lo = v
			if (v > hi) hi = v
		}
		IntBuffer A = IntBuffer.allocate(n)
		double span = hi - lo
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG) { A.put(i, NLEV - 1); continue }
			float f = V.get(i)
			if (Float.isNaN(f) || !(span > 0.0d)) { A.put(i, Float.isNaN(f) ? NLEV - 1 : 0); continue }
			double v = negate ? -(double) f : (double) f
			int lev = (int) ((v - lo) / span * (double) (NLEV - 1))
			if (lev < 0) lev = 0
			if (lev > NLEV - 1) lev = NLEV - 1
			A.put(i, lev)
		}
		return A
	}

	// Meyer's flood from the labelled pixels of L, inside the mask, 8-connected.
	// With floors, a pixel joins label k only at vals >= floors[k]. Every seed
	// pixel is queued at level 0, the seeds made the landscape's minima: queued
	// at its own level, a seed on a dim nucleus would wait while a neighbour
	// seeded lower flooded across the gap into its cytoplasm.
	static void flood(ByteBuffer M, IntBuffer alt, IntBuffer L, int w, int h, FloatBuffer vals, FloatBuffer floors) {
		flood(M, alt, L, w, h, vals, floors, null)
	}

	// The same; with own, a pixel own labels (over 0) is entered only by that label
	static void flood(ByteBuffer M, IntBuffer alt, IntBuffer L, int w, int h, FloatBuffer vals, FloatBuffer floors, IntBuffer own) {
		int n = w * h
		HQueue Q = new HQueue(n)
		for (int i = 0; i < n; i++) if (L.get(i) > 0) Q.push(i, 0)
		while (true) {
			int p = Q.pop()
			if (p < 0) break
			int k = L.get(p)
			int y = Math.floorDiv(p, w), x = p - y * w
			for (int dy = -1; dy <= 1; dy++) {
				int yy = y + dy
				if (yy < 0 || yy >= h) continue
				for (int dx = -1; dx <= 1; dx++) {
					int xx = x + dx
					if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue
					int j = yy * w + xx
					if (M.get(j) != FG || L.get(j) != 0) continue
					if (own != null) { int b = own.get(j); if (b != 0 && b != k) continue }
					if (floors != null && vals.get(j) < floors.get(k)) continue
					L.put(j, k)
					Q.push(j, alt.get(j))
				}
			}
		}
	}

	/* nuclei-change's flood (propagate): from every labelled
	 * pixel of L at cost 0, Dijkstra's over the 8-connected pixels of the mask, a
	 * step p to q costing sqrt(((V(q) - V(p)) / nw)^2 + lam x |p - q|^2); each
	 * pixel takes the label of its cheapest path, written into L. A pixel no seed
	 * reaches keeps 0.
	 */
	static void propagate(ByteBuffer M, IntBuffer L, FloatBuffer V, double nw, double lam, int w, int h) {
		int n = w * h
		DoubleBuffer dist = DoubleBuffer.allocate(n)
		// Small at first, as widest's: it doubles as it fills, and the order it
		// pops in does not depend on its capacity
		MinHeap heap = new MinHeap(4096)
		for (int i = 0; i < n; i++) {
			dist.put(i, Double.POSITIVE_INFINITY)
			if (L.get(i) > 0) {
				dist.put(i, 0.0d)
				heap.push(0.0d, i)
			}
		}
		while (heap.size > 0) {
			double d = heap.topKey()
			int p = heap.pop()
			if (d > dist.get(p)) continue
			int y = Math.floorDiv(p, w), x = p - y * w
			double vp = (double) V.get(p) / nw
			for (int dy = -1; dy <= 1; dy++) {
				int yy = y + dy
				if (yy < 0 || yy >= h) continue
				for (int dx = -1; dx <= 1; dx++) {
					int xx = x + dx
					if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue
					int j = yy * w + xx
					if (M.get(j) != FG) continue
					double di = (double) V.get(j) / nw - vp
					double s2 = (dx == 0 || dy == 0) ? 1.0d : 2.0d
					double nd = d + Math.sqrt(di * di + lam * s2)
					if (nd < dist.get(j)) {
						dist.put(j, nd)
						L.put(j, L.get(p))
						heap.push(nd, j)
					}
				}
			}
		}
	}

	/* DIM OR BRIGHT BORDERS' REACH:
	 * the nuclei's flood (propagate) at lam, and again at lamReach, where a long
	 * walk costs less. A region the two floods label differently (8-connected,
	 * in the flood's domain) takes the reach flood's labels only when it is a
	 * lobe: its distance map, to the nearest pixel the floods agree on or the
	 * frame's outside, reaches lobePx somewhere. A cell's whole tail that a
	 * neighbour with a nearer nucleus took at lam goes back to it; the slivers
	 * and tongues the cheaper walk draws along other borders stay as lam left
	 * them. On blind verdicts (BBBC020), where the reach flood alone
	 * moved a region narrower than a nucleus 2 better, 9 worse; the one
	 * lobe seen, jw-30min 4's tail, better. With lamReach 0, lam alone. The
	 * edge cells' second flood takes lamReach whole (split).
	 */
	static void changeFlood(ByteBuffer D, IntBuffer L, FloatBuffer V, double nw, double lam, double lamReach, double lobePx, int w, int h) {
		if (!(lamReach > 0.0d)) {
			propagate(D, L, V, nw, lam, w, h)
			return
		}
		int n = w * h
		IntBuffer R = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) R.put(i, L.get(i))
		propagate(D, L, V, nw, lam, w, h)
		propagate(D, R, V, nw, lamReach, w, h)
		lobes(D, L, R, lobePx, w, h)
	}

	/* L takes R's label on each 8-connected region of D where they differ whose
	 * largest distance-map value (ImageJ's EDM, the image's edge background) is
	 * at least lobePx. Returns the pixels taken.
	 */
	static int lobes(ByteBuffer D, IntBuffer L, IntBuffer R, double lobePx, int w, int h) {
		int n = w * h
		ByteProcessor xp = new ByteProcessor(w, h)
		ByteBuffer X = ByteBuffer.wrap((byte[]) xp.getPixels())
		int nx = 0
		for (int i = 0; i < n; i++) {
			if (D.get(i) == FG && L.get(i) != R.get(i)) { X.put(i, FG); nx++ }
		}
		if (nx == 0) return 0
		IntBuffer C = IntBuffer.allocate(n)
		int k = labelComponents(X, C, IntBuffer.allocate(n), w, n)
		FloatBuffer E = FloatBuffer.wrap((float[]) new EDM().makeFloatEDM(xp, 0, true).getPixels())
		FloatBuffer mx = FloatBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && E.get(i) > mx.get(c)) mx.put(c, E.get(i))
		}
		int taken = 0
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && (double) mx.get(c) >= lobePx) { L.put(i, R.get(i)); taken++ }
		}
		return taken
	}

	// A hierarchical queue: one first-in-first-out list per level; a push below
	// the level being drained goes in at that level.
	static final class HQueue {
		IntBuffer head, tail, next
		int cur = 0, size = 0
		HQueue(int n) {
			head = IntBuffer.allocate(NLEV)
			tail = IntBuffer.allocate(NLEV)
			next = IntBuffer.allocate(n)
			for (int i = 0; i < NLEV; i++) { head.put(i, -1); tail.put(i, -1) }
		}
		void push(int p, int level) {
			int lev = level < cur ? cur : level
			next.put(p, -1)
			int t = tail.get(lev)
			if (t < 0) head.put(lev, p)
			else next.put(t, p)
			tail.put(lev, p)
			size++
		}
		int pop() {
			if (size == 0) return -1
			while (head.get(cur) < 0) cur++
			int p = head.get(cur)
			int nx = next.get(p)
			head.put(cur, nx)
			if (nx < 0) tail.put(cur, -1)
			size--
			return p
		}
	}

	// The mask with every hole filled: background not 4-connected to the
	// image's edge (the dual of 8-connected objects) set to 255, in a new buffer.
	static ByteBuffer filled(ByteBuffer M, int w, int h) {
		int n = w * h
		ByteBuffer out = ByteBuffer.allocate(n)
		ByteBuffer reach = ByteBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int tail = 0
		for (int x = 0; x < w; x++) {
			int a = x, b = (h - 1) * w + x
			if (M.get(a) != FG && reach.get(a) == (byte) 0) { reach.put(a, (byte) 1); q.put(tail++, a) }
			if (M.get(b) != FG && reach.get(b) == (byte) 0) { reach.put(b, (byte) 1); q.put(tail++, b) }
		}
		for (int y = 0; y < h; y++) {
			int a = y * w, b = y * w + w - 1
			if (M.get(a) != FG && reach.get(a) == (byte) 0) { reach.put(a, (byte) 1); q.put(tail++, a) }
			if (M.get(b) != FG && reach.get(b) == (byte) 0) { reach.put(b, (byte) 1); q.put(tail++, b) }
		}
		int head = 0
		while (head < tail) {
			int j = q.get(head++)
			int x = j - Math.floorDiv(j, w) * w
			if (x > 0) { int u = j - 1; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (x < w - 1) { int u = j + 1; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (j >= w) { int u = j - w; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (j + w < n) { int u = j + w; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
		}
		for (int i = 0; i < n; i++) out.put(i, (M.get(i) == FG || reach.get(i) == (byte) 0) ? FG : (byte) 0)
		return out
	}

	// 8-connected components of the mask's 255 into C (1..k). Returns k.
	static int labelComponents(ByteBuffer M, IntBuffer C, IntBuffer q, int w, int n) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || C.get(i) != 0) continue
			k++
			int head = 0, tail = 0
			C.put(i, k)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int x = j - Math.floorDiv(j, w) * w
				int xa = x > 0 ? j - 1 : j, xb = x < w - 1 ? j + 1 : j
				for (int m = xa; m <= xb; m++) {
					if (m >= w) { int u = m - w; if (M.get(u) == FG && C.get(u) == 0) { C.put(u, k); q.put(tail++, u) } }
					if (M.get(m) == FG && C.get(m) == 0) { C.put(m, k); q.put(tail++, m) }
					int d = m + w
					if (d < n && M.get(d) == FG && C.get(d) == 0) { C.put(d, k); q.put(tail++, d) }
				}
			}
		}
		return k
	}

	static int root(IntBuffer parent, int a) {
		int r = a
		while (parent.get(r) != r) r = parent.get(r)
		while (parent.get(a) != r) { int nx = parent.get(a); parent.put(a, r); a = nx }
		return r
	}

	// Merges every piece under minPx into the neighbour it shares the longest
	// border with, smallest first. With nucOf (1 for each label whose piece
	// holds a nucleus), a piece holding a nucleus never goes into a neighbour
	// holding one (the two would leave as one object owning
	// two nuclei, and the one-nucleus cleanup would remove both cells): it goes
	// into the longest-bordered neighbour holding none, or stays for the size
	// gate; a merged piece holds a nucleus when either did. nucOf null merges
	// whatever the nuclei (the nucleus finder's own pieces are nuclei). Returns
	// the number of merges.
	static int mergeSmall(IntBuffer L, IntBuffer parent, int w, int h, int nLab, int minPx, ByteBuffer nucOf) {
		int n = w * h
		IntBuffer area = IntBuffer.allocate(nLab + 1)
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > 0) area.put(a, area.get(a) + 1) }
		// borders: each 8-adjacent pair of pixels counted once (right, and the three below)
		HashMap<Integer, HashMap<Integer, Integer>> nb = new HashMap<Integer, HashMap<Integer, Integer>>()
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			if (a <= 0) continue
			int y = Math.floorDiv(i, w), x = i - y * w
			if (x < w - 1) addBorder(nb, a, L.get(i + 1))
			if (y < h - 1) {
				int d = i + w
				if (x > 0) addBorder(nb, a, L.get(d - 1))
				addBorder(nb, a, L.get(d))
				if (x < w - 1) addBorder(nb, a, L.get(d + 1))
			}
		}
		PriorityQueue<Long> pq = new PriorityQueue<Long>()
		for (int a = 1; a <= nLab; a++) {
			int ar = area.get(a)
			if (ar > 0 && ar < minPx) pq.add(Long.valueOf(((long) ar << 32) | (long) a))
		}
		int merges = 0
		while (!pq.isEmpty()) {
			long e = pq.poll().longValue()
			int a = (int) (e & 0xffffffffL), ar = (int) (e >>> 32)
			if (parent.get(a) != a || area.get(a) != ar) continue
			if (ar >= minPx) break
			HashMap<Integer, Integer> na = nb.get(Integer.valueOf(a))
			if (na == null || na.isEmpty()) continue
			// a piece holding a nucleus passes over every neighbour holding one.
			// Left with none, it stays: its neighbours all hold a nucleus, and a
			// merge only ever adds one, so no later merge gives it a way out
			boolean aNuc = nucOf != null && nucOf.get(a) != (byte) 0
			int best = -1, bestB = -1, bestA = -1
			for (Map.Entry<Integer, Integer> en : na.entrySet()) {
				int b = en.getKey().intValue(), bl = en.getValue().intValue(), ba = area.get(b)
				if (aNuc && nucOf.get(b) != (byte) 0) continue
				if (bl > bestB || (bl == bestB && (ba > bestA || (ba == bestA && b < best)))) { best = b; bestB = bl; bestA = ba }
			}
			if (best < 0) continue
			// a into best
			parent.put(a, best)
			area.put(best, area.get(best) + ar)
			area.put(a, 0)
			if (aNuc) nucOf.put(best, (byte) 1)
			HashMap<Integer, Integer> nbest = nb.get(Integer.valueOf(best))
			nbest.remove(Integer.valueOf(a))
			for (Map.Entry<Integer, Integer> en : na.entrySet()) {
				int c = en.getKey().intValue()
				if (c == best) continue
				int cl = en.getValue().intValue()
				HashMap<Integer, Integer> nc = nb.get(Integer.valueOf(c))
				nc.remove(Integer.valueOf(a))
				Integer old = nc.get(Integer.valueOf(best))
				nc.put(Integer.valueOf(best), Integer.valueOf(cl + (old == null ? 0 : old.intValue())))
				Integer ob = nbest.get(Integer.valueOf(c))
				nbest.put(Integer.valueOf(c), Integer.valueOf(cl + (ob == null ? 0 : ob.intValue())))
			}
			nb.remove(Integer.valueOf(a))
			merges++
			int nar = area.get(best)
			if (nar < minPx) pq.add(Long.valueOf(((long) nar << 32) | (long) best))
		}
		return merges
	}

	static void addBorder(HashMap<Integer, HashMap<Integer, Integer>> nb, int a, int b) {
		if (b <= 0 || b == a) return
		bump(nb, a, b)
		bump(nb, b, a)
	}

	static void bump(HashMap<Integer, HashMap<Integer, Integer>> nb, int a, int b) {
		HashMap<Integer, Integer> m = nb.get(Integer.valueOf(a))
		if (m == null) { m = new HashMap<Integer, Integer>(); nb.put(Integer.valueOf(a), m) }
		Integer old = m.get(Integer.valueOf(b))
		m.put(Integer.valueOf(b), Integer.valueOf(old == null ? 1 : old.intValue() + 1))
	}
}
