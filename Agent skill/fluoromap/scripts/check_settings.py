# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Check settings files before a run:  python check_settings.py <settings folder> [Fiji folder]

FluoroMAP itself does not report a misspelled segmentation setting. It uses its default and carries on, so the
numbers are wrong and nothing says so. This names every line it does not know and every value it cannot use.
What each measurement accepts is read from its page in references/."""
import difflib, glob, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__)); REF = os.path.join(HERE, "..", "references")
NUM = {  # segmentation: label in the window, default when absent, lowest, highest
 "CellBlockUm": ("Detail size, um", 6, 0, None), "CellOffset": ("Local intensity", 0.04, -1000, None), "CellGlobalPct": ("100 minus Global intensity", 95, 0, 100),
 "CellCloseUm": ("Pixel bridging, um", 1, 0, None), "CellHazeFrac": ("Min bridging brightness", 0.1, 0, 1), "CellSizeUm2": ("Size cutoff, um2", 300, 0, None),
 "CellSeedLevel": ("Seed strength", 0.75, 0, None), "CellMedianPx": ("Smoothing, px", 4, 0, None), "CellFillLevel": ("Hole fill brightness", 0.12, 0, 1),
 "SplitNucContrast": ("Nucleus threshold", None, 0, None), "SplitNucSplitUm": ("Nucleus split, um", None, 0, None), "SplitNucMinUm2": ("Smallest nucleus area, um2", None, 0, None),
 "SplitNucBlurUm": ("Blur, um", 0.5, 0, None), "SplitNucOpen": ("Opening, x radius", 0.5, 0, None), "SplitNucTrim": ("Trim, x radius", 0.7, 0, None),
 "SplitDimRemoval": ("Dim area removal", 0.3, 0, 0.9), "SplitNucChannel": ("Nuclei channel", None, 0, None), "CellMaskChannel": ("Thresholding channel", None, 1, None),
 "ChannelsDetected": ("channels in each file", None, 1, None), "PixelSizeOverrideXUm": ("pixel size, um", None, 0, None),
 "ZStepOverrideUm": ("z step, um", None, 0, None), "FrameIntervalOverride": ("time between frames", None, 0, None), "BleachRadiusUm": ("radius, um", None, 0, None), "BleachWidthUm": ("width, um", None, 0, None), "BleachHeightUm": ("height, um", None, 0, None), "BleachChannel": ("excited channel", None, 0, None)}
WORD = {"SplitMethod": ["Hand", "Nuclei", "NucleusSplit", "Cellpose", "CellposeBorders"], "SplitEdge": ["Keep", "Remove", "Whole"], "ThresholdPath": ["cytoplasmic", "nucleus"],
 "SegmentedBy": ["Segmentation", "Draw ROIs"], "SplitKeepNoNucleus": ["0", "1"], "CellposeModel": ["sam", "cyto3"], "Separation.Mode": ["auto", "hand"], "SplitRemoveIsolated": ["0", "1"], "SplitDimEdges": ["0", "1"]}
ONE, EACH = "One mask for the whole series (projection)", "A mask per frame (tracks objects that move or change shape)"
WORD.update({k: ["On", "Off"] for k in ("SaveZStacks", "SetupDrift", "SetupSeries", "SetupAlignment")})
WORD.update({"IP.MaskMode": [ONE, EACH], "Z.ZMethod": ["Max projection (all slices)", "Mean projection", "Max projection (set slice number)", "Single slice", "Multiple slices"], "Z.Microscope": ["Confocal", "Widefield", "NA"],
 "Z.FocusMode": ["Automatically detect most in-focus slice", "Manually select most in-focus slice"], "FrameIntervalUnit": ["ms", "s", "min", "h"], "Series.SeriesOrder": ["Number at the end of the filename", "Acquisition time from the raw file", "File modification date"],
 "BleachShape": ["Circle", "Rectangle", "Variable", "Disabled"], "FrapBackgroundRegion": ["0", "1"]})
WORD.update({k: ["Otsu", "Yen", "Triangle", "Default", "Huang", "Li", "MaxEntropy", "Moments"] for k in ("FrapSpotThreshold", "FrapUnexcitedThreshold")})
WORD.update({"SetupAlignOffsets": ["Per-image", "Global"], "SetupAlignPrecision": ["Whole-pixel", "Sub-pixel"]})
CONTENT = ["Cell", "Nucleus", "Other", "Brightfield", "LifetimeMap"]
# lines no example here has: an analysis with clipped images, aligned channels, drift, a time series, dark images or a kept z stack stores them
ALSO = re.compile(r"Exclusion\.(sat|zero)\d+|Align\.(Match\d+|GlobalFrom|GlobalOffsets|Removed)|AlignmentOutlierDistance|BackgroundFlattening|Dark\..+|Drift\.(Channel|ChannelFrom|Removed)|Flat\.Channels|IP\.MaskMode|OffsetSearchRange|"
                  r"CorrectedChannel\d+|LifetimeMapPartner\d+|StructureScoreCutoff|QC\.Order|Reference\.MetadataError|ReferenceBrightness\d+|ReferenceChannel|SaveZStacks|Series\..+|SeriesGrouping|SeriesOrder|SetupAlign(ment|Offsets|Precision)|SetupDrift|SetupSeries(Order)?|ShiftCandidateMargin")
def pairs(p): return [l.split("=", 1) for l in open(p, encoding="utf-8-sig").read().splitlines() if "=" in l]
def number(v):
    try: return float(v)
    except ValueError: return None
def near(k, among):
    m = difflib.get_close_matches(k, sorted(among), 1, 0.7); return ", did you mean %s?" % m[0] if m else ""

# ---- the segmentation settings
def known():
    """every line the example settings use, with the channel numbers taken out"""
    out = set(NUM) | set(WORD)
    for d, _, fs in os.walk(os.path.join(HERE, "..", "assets")):
        for f in fs:
            if f == "Segmentation settings.txt": out |= {re.sub(r"\d+$", "#", k) if re.match(r"(Channel|Checked)", k) else k for k, _ in pairs(os.path.join(d, f))}
    return out
def segmentation(P):
    bad, note, K, D = [], [], known(), dict(P)
    for k, v in P:
        g = re.sub(r"\d+$", "#", k) if re.match(r"(Channel|Checked)", k) else k
        if g not in K and not ALSO.fullmatch(k): bad.append("%s is not a setting FluoroMAP reads%s" % (k, near(k, [x for x in K if "#" not in x])))
        if g == "ChannelContent#" and v not in CONTENT: bad.append("%s=%s is not one of %s" % (k, v, ", ".join(CONTENT)))
        if k.startswith("Exclusion.") and v not in ("keep", "exclude"): bad.append("%s=%s is not keep or exclude" % (k, v))
        if k in WORD and v not in WORD[k]: bad.append("%s=%s is not one of %s" % (k, v, ", ".join(WORD[k])))
        if k in NUM:
            x, (lo, hi) = number(v), NUM[k][2:]
            if x is None: bad.append("%s=%s is not a number" % (k, v))
            elif x < lo or (hi is not None and x > hi): bad.append("%s=%s is outside %s to %s" % (k, v, lo, hi if hi is not None else "any"))
        if re.fullmatch(r"Align\.Match\d+", k) and v not in ("bright", "gaps", "none", ""): bad.append("%s=%s is not one of bright, gaps, none" % (k, v))
        if re.fullmatch(r"CorrectedChannel\d+", k) and v not in ("0", "1"): bad.append("%s=%s is not one of 0, 1" % (k, v))
    if -1000 < (number(D.get("CellOffset", "0")) or 0) < 0: bad.append("CellOffset=%s is below 0. Only -1000 makes sense there, which outlines the whole field" % D["CellOffset"])
    what = D.get("ChannelContent" + D.get("CellMaskChannel", ""), "")
    if D.get("SegmentedBy") == "Segmentation" and what and D.get("ThresholdPath") in WORD["ThresholdPath"] and (what == "Nucleus") != (D["ThresholdPath"] == "nucleus"):
        bad.append("ThresholdPath=%s stops FluoroMAP here, because channel %s is outlined and its ChannelContent is %s. It is nucleus for a channel called Nucleus, and cytoplasmic for every other" % (D["ThresholdPath"], D["CellMaskChannel"], what))
    auto = D.get("SegmentedBy") == "Segmentation"; n = int(number(D.get("ChannelsDetected", "")) or 0); cell = D.get("SplitMethod") == "Cellpose"
    use = {str(i) for i in range(1, n + 1) if D.get("ChannelUsed%d" % i, "1") == "1"}
    bad += ["%s%d is missing. Every channel needs its line" % (k, i) for i in range(1, n + 1) for k in ("ChannelUsed", "ChannelContent") if k + str(i) not in D]
    for k in ["CellMaskChannel", "SplitNucChannel", "CellposeNucleusChannel", "CellposeNucleiChannel", "CellposeMoreChannels"] if auto and n else []:
        lack = [c for c in D.get(k, "").replace(" ", "").split(",") if c not in ("", "0") and c not in use]
        if lack: bad.append("%s names channel %s, and the images have %s in use" % (k, ", ".join(lack), ", ".join(sorted(use)) or "none"))
    for k in ["Format", "ChannelsDetected", "FileType", "SegmentedBy", "SegmentationCompleted"] + (["CellMaskChannel", "SplitMethod"] if auto else []):
        if D.get(k, "") == "": bad.append("%s is missing" % k)
    if D.get("SetupAlignment") == "On" and D.get("SetupAlignOffsets") == "Global":
        q = D.get("Align.GlobalOffsets", "").replace(" ", "").split("|"); of = [[number(v) for v in p.split(",")] for p in q[1:3]]
        if len(q) != 5 or len(of) != 2 or any(len(v) != n or None in v for v in of): bad.append("SetupAlignOffsets=Global needs Align.GlobalOffsets with five parts and %d numbers in each but the first, such as 1|%s|%s|%s|%s: the reference channel, how far each channel moves to the right, how far down, and both again" % (n, *[",".join(["0", v] + ["0"] * (n - 2)) for v in ("-7", "4", "-7", "4")]))
        elif q[0] not in use or of[0][int(q[0]) - 1] or of[1][int(q[0]) - 1]: bad.append("Align.GlobalOffsets starts with the reference channel, one in use, which itself has to stay at 0 and 0")
        elif D.get("SetupAlignPrecision") != "Sub-pixel" and any(v != int(v) for p in of for v in p): bad.append("Align.GlobalOffsets moves by parts of a pixel, which needs SetupAlignPrecision=Sub-pixel")
    if D.get("SetupAlignment") == "On" and D.get("SetupAlignOffsets") != "Global":
        ref = D.get("ReferenceChannel", ""); move = [k[16:] for k, v in P if re.fullmatch(r"CorrectedChannel\d+", k) and v == "1" and k[16:] != ref]
        if ref not in use: bad.append("SetupAlignment=On needs ReferenceChannel, a channel in use that the others are moved onto")
        if not move: bad.append("SetupAlignment=On moves nothing without a line such as CorrectedChannel%s=1 for each channel to move" % ("1" if ref == "2" else "2"))
        bad += ["CorrectedChannel%s names a channel the images do not have in use" % c for c in move if c not in use]
        note += ["Align.Match%s is not set, so FluoroMAP uses its own recommendation, which can be to move nothing. Give it bright or gaps" % c for c in move if D.get("Align.Match" + c, "") == ""]
    if D.get("Z.ZMethod") in ("Mean projection", "Max projection (set slice number)") and D.get("Z.Microscope") not in ("Confocal", "Widefield"): bad.append("Z.Microscope is Confocal or Widefield with Z.ZMethod=%s, which goes by it" % D["Z.ZMethod"])
    if D.get("Z.ZMethod") == "Multiple slices" or D.get("Z.FocusMode", "").startswith("Manually"): note.append("a person has to pick the slices of every z stack, as these settings have it")
    cols, was = D.get("Reference.MetadataColumns", "").split(","), D.get("Reference.Metadata", "").split(",")
    if len(cols) == len(was):  # a typed size reaches only images that record what the reference image recorded
        for k, c, what in (("PixelSizeOverrideXUm", "PixelX", "pixel size"), ("ZStepOverrideUm", "ZStep", "z step"), ("FrameIntervalOverride", "FrameInterval", "time between frames")):
            if (number(D.get(k, "0")) or 0) > 0 and c in cols: note.append("%s is given only to images that record %s, as the Reference. lines do. Delete every line that starts with Reference. if these are other images" % (k, "a %s of %s" % (what, was[cols.index(c)]) if was[cols.index(c)] else "no " + what))
    if number(D.get("FrameIntervalOverride", "0")) and "FrameIntervalUnit" not in D: bad.append("FrameIntervalUnit is missing. It says what FrameIntervalOverride is counted in: ms, s, min or h")
    if auto and D.get("IP.MaskMode") == EACH and D.get("SplitMethod") != "Hand": bad.append("an outline for every frame (IP.MaskMode) needs SplitMethod=Hand with Separation.Mode=auto. " + ("FluoroMAP makes one outline for the whole series with Cellpose and says nothing" if cell else "FluoroMAP refuses the other ways to separate cells"))
    if auto and D.get("SplitMethod") == "Hand" and D.get("Separation.Mode") != "auto": note.append("a person has to cut touching cells apart by hand. Separation.Mode=auto saves every outlined object whole instead")
    if D.get("SegmentedBy") == "Draw ROIs":
        look = [c for c in sorted(use) if D.get("ReferenceBrightness" + c, "") == ""]
        if look: note.append("ReferenceBrightness%s is missing, so FluoroMAP first asks how bright to show each channel. 0 for every channel shows them as they are" % look[0])
        frap = D.get("BleachShape", "Disabled") != "Disabled"; note.append("a person has to %s" % ("confirm the regions on every series" if frap else "draw the outlines on every image"))
        if frap: bad += ["%s is missing, and FRAP needs it" % k for k in ("BleachChannel", "FrapSpotThreshold", "FrapUnexcitedThreshold") if D.get(k, "0") == "0"] + ["%s=%s and %s=%s must be the same number" % (k, D[k], k.replace("Um", "SetUm"), D.get(k.replace("Um", "SetUm"), "")) for k in ("BleachRadiusUm", "BleachWidthUm", "BleachHeightUm") if k in D and number(D[k]) != number(D.get(k.replace("Um", "SetUm"), "0"))]
    if auto:
        note += ["%s (%s) is not set, so FluoroMAP uses %s" % (k, lab, d) for k, (lab, d, _, _) in NUM.items() if k not in D and d is not None and k.startswith("Cell") and (k == "CellSizeUm2" or not cell)]
        if D.get("SplitMethod") == "Nuclei":
            bad += ["%s is missing, and splitting by nuclei needs it" % k for k in ("SplitNucChannel", "SplitNucContrast", "SplitNucSplitUm", "SplitNucMinUm2") if k not in D]
            if D.get("SplitNucChannel") == "0": bad.append("SplitNucChannel=0 names no channel, and splitting by nuclei needs one")
        if D.get("SplitMethod", "").startswith("Cellpose"):  # a repeat never measures the cells again for Cellpose-SAM
            m, d = number(D.get("CellposeMeasured", "0")) or 0, number(D.get("CellposeDiameter", "0")) or 0
            if D.get("CellposeModel", "") not in WORD["CellposeModel"]: bad.append("CellposeModel is missing. It is sam or cyto3")
            elif D["CellposeModel"] == "sam" and m <= 0: bad.append("CellposeMeasured is missing. Cellpose-SAM needs the width of a typical cell in pixels, and misses large cells without it")
            elif D["CellposeModel"] == "sam" and abs(d - m / 2) > 0.02 * m and not (d == 0 and m <= 90): bad.append("CellposeDiameter=%g does not fit CellposeMeasured=%g. For sam it is half of it when the cells are over 90 pixels across, and otherwise 0" % (d, m))
            elif D["CellposeModel"] == "sam" and d > 0 and m <= 90: note.append("CellposeDiameter=%g shows Cellpose cells of %g pixels enlarged. Use 0 for cells up to 90 pixels wide, which found more of them on the images tested" % (d, m))
            elif D["CellposeModel"] == "cyto3" and m > 0 and d > 0 and abs(d - m) > 0.02 * m: bad.append("CellposeDiameter=%g does not fit CellposeMeasured=%g. For cyto3 the two are the same number" % (d, m))
            elif D["CellposeModel"] == "cyto3" and d <= 0: note.append("CellposeDiameter is 0, so cyto3 measures the cells itself. Compare the size it reports with the cells you see")
            if m > 0 and not number(D.get("CellposeMeasuredImages", "0")): bad.append("CellposeMeasuredImages is missing. Give it any number above 0, or the segmentation record says that no size was used")
            nu, sp = D.get("CellposeNucleiChannel", "0") or "0", D.get("SplitNucChannel", "0") or "0"
            if cell and nu != sp: bad.append("CellposeNucleiChannel=%s and SplitNucChannel=%s must be the same channel. FluoroMAP stops with an error otherwise" % (nu, sp))
            elif cell and nu == "0" and D.get("SplitKeepNoNucleus") == "0": note.append("SplitKeepNoNucleus=0 leaves nothing out here. It needs the nuclear channel in CellposeNucleiChannel and SplitNucChannel")
            m2, d2 = number(D.get("CellposeNucleiMeasured", "0")) or 0, number(D.get("CellposeNucleiDiameter", "0")) or 0
            if cell and nu != "0" and m2 > 0 and not number(D.get("CellposeNucleiMeasuredImages", "0")): bad.append("CellposeNucleiMeasuredImages is missing. Give it any number above 0, or the segmentation record says that no nucleus size was used")
            if cell and nu != "0" and D.get("CellposeModel") == "sam" and abs(d2 - m2 / 2) > 0.02 * m2 and not (d2 == 0 and m2 <= 90): bad.append("CellposeNucleiDiameter=%g does not fit CellposeNucleiMeasured=%g. For sam it is half of it when the nuclei are over 90 pixels across, and otherwise 0" % (d2, m2))
            shows = "CellposeNucleusChannel" if cell else "SplitNucChannel"  # CellposeBorders shows Cellpose the splitting's nuclear channel
            seen = [c for k in (shows, "CellposeMoreChannels") for c in D.get(k, "").replace(" ", "").split(",")]; nuc = [c for c in sorted(use) if D.get("ChannelContent" + c) == "Nucleus"]
            if nuc and D.get("CellMaskChannel") not in nuc and not set(nuc) & set(seen): note.append("Cellpose is not shown the nuclear channel. Cells that touch come out better with %s=%s" % (shows, nuc[0]))
            if len({c for c in seen + [D.get("CellMaskChannel", "")] if c not in ("", "0")}) > 3: bad.append("Cellpose-SAM takes three channels in all, and these settings give it more")
    return bad, note

# ---- the measurements, from their pages
def ticks(s): return re.findall(r"`([^`]+)`", s)
def page(path):
    """a page as data: its record, its lines' prefix, its settings (first group always needed, the others one of), its readouts"""
    t = open(path, encoding="utf-8").read(); block = re.search(r"```\n(Routine\.1=.*?)```", t, re.S).group(1).splitlines(); rec = block[0].split("=", 1)[1]; first = block[2].split("=", 1)[0]
    pre = re.match(r"(PunctaCount\w*\.C\d+\.|OtherStructure\w*\.\w+\.|\w+\.)", first).group(1); groups, reads, bright, part, where = [["", {}]], [], set(), "", ""
    for l in t.splitlines():
        if l.startswith("## "): part = where = l[3:].strip()
        elif l.startswith("### "): where = l[4:].strip(); groups += [[where, {}]] if part == "Settings" else []
        c = [x.strip() for x in l.strip().strip("|").split("|")]
        if not l.startswith("| `"): continue
        if part == "Readouts": reads += ticks(c[0]); bright |= set(ticks(c[0])) if c[-1].startswith("brightness") else set()
        elif part == "Settings": groups[-1][1][ticks(c[0])[0]] = c[1]
    name = os.path.basename(path); return {"file": name, "kind": {"2d": "", "3d": " 3D", "t": " T", "3dt": " 3D T"}[name.split("-")[0]], "record": rec, "prefix": pre, "groups": [g for g in groups if g[1]], "readouts": reads, "bright": bright, "block": block}
def pages(): return [page(p) for k in ("2d", "3d", "t", "3dt") for p in sorted(glob.glob(os.path.join(REF, k + "-*.md")))]
def fits(pg, record):
    """the prefix a record's lines carry when the record is this page's, None when it is another's"""
    for kind, word in (("Puncta count", r"Channel(\d+)"), ("Other structure", r"(\w{1,30})")):  # the channel or the structure is part of the name
        if pg["record"].startswith(kind + pg["kind"] + " - "): m = re.fullmatch(re.escape(kind + pg["kind"] + " - ") + word, record); return pg["prefix"].split(".")[0] + (".C%s." if kind[0] == "P" else ".%s.") % m.group(1) if m else None
    return pg["prefix"] if record == pg["record"] else None
def boxed(v, reads, need, form=r"[01],[01],[01]", like="1,0,0"):
    """what is wrong with a list of readouts, name:boxes joined by ;"""
    for r in v.split(";"):
        n, _, b = r.partition(":")
        if n not in reads: return "lists %s, which this measurement does not have%s" % (n or "nothing", near(n, reads))
        if (need or b) and not re.fullmatch(form, b): return "needs %s after %s, as in %s:%s" % ("three 0 or 1 boxes" if "," in like else "one 0 or 1", n, n, like)
    return "" if any(re.search(r":.*1", r) or ":" not in r for r in v.split(";")) else "has no box turned on"
def value(v, accepts, has, reads):
    """what is wrong with a value, "" when nothing is"""
    a = accepts.replace("optional", "").strip(); x = number(v)
    if a.startswith("`"): return "" if v in ticks(a) else "is not one of " + ", ".join(ticks(a))
    if a.endswith("or empty"):
        if v == "": return ""
        a = a[:-9]
    if a == "channel or 0":
        if v == "0": return ""
        a = "channel"
    if a.startswith(("channel", "two channels")):
        w = v.split(";"); lack = [c for c in w if c not in has]
        if lack: return "names channel %s, which the segmentation settings do not have in use" % ", ".join(c or "(none)" for c in lack)
        if a.startswith("two") and len(set(w)) < 2: return "needs two different channels"
        return "takes one channel" if re.match(r"channel(?!s)", a) and len(w) > 1 else ""
    if a in ("readouts", "columns"): return boxed(v, reads, a == "readouts")
    if a == "track readouts": return boxed(v, reads, True, "[01]", "1")
    if a == "merged": return boxed(v, ["Mean_Intensity", "Delta_F_over_F0"], True)
    if a == "kinetics": return boxed(v, page(os.path.join(REF, "t-intensity.md"))["readouts"], True)
    if a == "eight boxes": return "" if re.fullmatch(r"([01],){7}[01]", v) and "1" in v else "needs eight 0 or 1 with at least one 1, as in 1,0,0,0,0,0,0,1"
    if a == "whole 0 or more": return "" if re.fullmatch(r"\d+", v) else "must be a whole number, 0 or more"
    if a == "mask to follow":
        if v.endswith(("|Nuclear_Mask", "_Fixed")): return "holds no objects to follow. " + ("Follow nuclei on Many_Nuclei_Mask" if v.endswith("|Nuclear_Mask") else "Save it with Masks=frame")
        return "" if re.fullmatch(r"_Measurement - [^|]+\|[^|]+", v) else "is not <folder>|<mask>, as in _Measurement - Puncta_Channel1 T|Puncta_Mask_Channel1"
    if a == "mask": return "" if v == "" or re.fullmatch(r"_Measurement - [^|]+\|[^|]+", v) else "is not <folder>|<mask>, as in _Measurement - Nuclei|Nuclear_Mask"
    if a == "ratios":
        for r in v.split(";"):
            m = re.fullmatch(r"(\d+)/(\d+):[01],[01],[01]", r)
            if not m or m.group(1) == m.group(2) or not {m.group(1), m.group(2)} <= has: return "is not a list like 1/2:1,0,0 of channels in use"
        return ""
    if a == "two numbers above 0": w = [number(n) for n in v.split(";")]; return "" if len(w) == 2 and None not in w and min(w) > 0 and w[0] != w[1] else "needs two different numbers above 0, as in 0.6;3.2"
    if x is None: return "is not a number"
    if a == "above 0": return "" if x > 0 else "must be above 0"
    if a == "0 or more": return "" if x >= 0 else "must be 0 or more"
    m = re.fullmatch(r"([\d.]+) to ([\d.]+)", a); return "is outside " + a if m and not float(m.group(1)) <= x <= float(m.group(2)) else ""
def savers(runs):
    """the masks the runs of this file save, as Mask= names them. A run with Masks=fixed saves one for every frame, <mask>_Fixed"""
    out = {"Nuclear morphology": ("Nuclei", "Nuclear_Mask"), "Nuclei": ("Nuclei", "Nuclear_Mask"), "Many nuclei": ("Many nuclei", "Many_Nuclei_Mask"), "Mitochondrial morphology": ("Mitochondria", "Mitochondrial_Mask"), "Nellie": ("Nellie", "Nellie_Mitochondrial_Mask")}; got = set()
    for r in runs:
        m = re.fullmatch(r"(.+?)( 3D T| 3D| T|)( \(Nellie\)| - \w+|)", r["record"]); base, kind, tail = m.groups(); what = tail[3:]
        if tail == " (Nellie)": base = "Nellie"
        name = ("Puncta_" + what, "Puncta_Mask_" + what) if base == "Puncta count" else (what, what + "_Mask") if base == "Other structure" else out.get(base)
        if name: got.add("_Measurement - %s%s|%s%s" % (name[0], kind, name[1], "_Fixed" if any(k.endswith(".Masks") and v == "fixed" for k, v in r["lines"]) else ""))
    return got
def measurement(P, seg, menu):
    bad, note, runs = [], [], []; S = dict(seg); has = {k[11:] for k, v in seg if re.fullmatch(r"ChannelUsed\d+", k) and v == "1"} or {str(i + 1) for i in range(int(number(S.get("ChannelsDetected", "1")) or 1))}
    for k, v in P:
        if re.fullmatch(r"Routine\.\d+", k): runs.append({"n": k[8:], "record": v, "run": "", "lines": []})
        elif re.fullmatch(r"Run\.\d+", k) and runs:
            runs[-1]["run"] = v
            if k[4:] != runs[-1]["n"]: bad.append("%s stands under Routine.%s. The two numbers must match" % (k, runs[-1]["n"]))
        elif runs: runs[-1]["lines"].append((k, v))
        elif k not in ("Format", "Source", "MeasuredAgainst"): bad.append("%s stands before the first Routine line" % k)
    if dict(P).get("Format") != "1": bad.append("Measurement settings.txt needs the line Format=1")
    ALL, saved = pages(), savers(runs)
    for r in runs:
        w = "Run.%s (%s): " % (r["n"], r["run"] or r["record"]); hit = [(g, fits(g, r["record"])) for g in ALL if fits(g, r["record"])]
        if r["run"] == "": bad.append(w + "the Run.%s line is missing" % r["n"])
        elif [x["run"] for x in runs].count(r["run"]) > 1 and r is not next(x for x in runs if x["run"] == r["run"]): bad.append(w + "another run has the same Run name")
        if not hit:
            if any(r["record"] == m or (m.endswith(" - ") and r["record"].startswith(m) and len(r["record"]) > len(m)) for m in menu): note.append(w + "has no page here, so only FluoroMAP checks it"); continue
            bad.append(w + "FluoroMAP has no measurement with this record name%s" % (", did you mean %s?" % next(k for k in menu if menu[k] == r["record"]) if r["record"] in menu.values() else near(r["record"], {g["record"] for g in ALL}) or near(r["record"], menu)))
            continue
        pg, pre = hit[0]; stem, kind = pre.split(".")[0], pg["kind"]; have = {}; always, others = pg["groups"][0][1], pg["groups"][1:]; every = dict(always)
        for _, g in others: every.update(g)
        for k, v in r["lines"]:
            s = k[len(pre):] if k.startswith(pre) else None; rule = re.sub(r"(?<=Mask\.Channel)\d+", "1", s or "")
            if s is None or rule not in every: bad.append(w + "%s is not a line this measurement reads%s" % (k, near(k, [pre + x for x in every]))); continue
            if s in have: bad.append(w + "%s is there twice" % k)
            have[s] = v; e = value(v, every[rule], has, pg["readouts"])
            if e: bad.append(w + "%s=%s %s" % (k, v[:60], e))
        need = [k for k, a in always.items() if not a.startswith("optional") and k != "Mask.Channel1"]
        if others:  # the group whose lines are here, else the first
            best = max(others, key=lambda g: sum(k in have for k in g[1])); need += [k for k, a in best[1].items() if not a.startswith("optional")]
            bad += [w + "%s%s belongs to %s, and the other lines to %s" % (pre, k, g[0], best[0]) for g in others if g is not best for k in g[1] if k in have]
        masks_only = have.get("MasksOnly") == "1"
        bad += [w + "%s%s is missing" % (pre, k) for k in need if k not in have and not (masks_only and k in ("Measures", "Readouts"))]
        reads = have.get("Readouts", have.get("Measures", have.get("Columns", ""))); on = {x.split(":")[0] for x in reads.split(";") if ":" not in x or "1" in x.split(":")[1]}; mask = have.get("Mask", "") if re.fullmatch(r"[^|]+\|[^|]+", have.get("Mask", "")) else ""
        if on & pg["bright"] and "Channels" in every and have.get("Channels", "") == "" and not masks_only: bad.append(w + "%s needs a channel in %sChannels" % (sorted(on & pg["bright"])[0], pre))
        for k, v in have.items():
            if re.fullmatch(r"Mask(\.Channel\d+)?", k) and "|" in v and v not in saved: note.append(w + "nothing in this file saves %s, so it must be saved for these outlines already" % v)
        boxes = any(re.search(r":[01],(1|0,1)", x) for x in reads.split(";"))
        if boxes and not mask: note.append(w + "boxes for inside or outside a mask are on, but no mask is named, so they are ignored")
        if mask and not boxes and not stem.startswith("ObjectTracking"): note.append(w + "a mask is named, but no box for inside or outside it is on")
        if mask and "-" + mask.split("|")[1] not in r["run"]: note.append(w + "name it Run.%s=%s-%s, as FluoroMAP does" % (r["n"], r["record"], mask.split("|")[1]))
        if mask and stem != "FRAP" and kind != re.search(r"( 3D T| 3D| T|)\|", mask).group(1): bad.append(w + "it measures %s and takes only their masks, whose folder names end in%s" % ({"": "single images", " 3D": "z stacks", " T": "time series", " 3D T": "time series with z planes"}[kind], kind or " no 3D or T"))
        if kind.startswith(" 3D") and (S.get("SaveZStacks") != "On" or not S.get("Z.ZMethod")): bad.append(w + "it needs SaveZStacks=On and Z.ZMethod in the segmentation settings, or no z stack is saved for it")
        if stem == "CellMorphologyT" and S.get("IP.MaskMode") != EACH: bad.append(w + "it needs an outline for every frame, IP.MaskMode=%s in the segmentation settings, and skips every series without it" % EACH)
        if have.get("Masks") == "fixed" and any("|" in v and v.endswith("_Fixed") for k, v in have.items()): bad.append(w + "it saves one mask for every frame, so it can't measure in one")
        if have.get("Output") == "objects" and stem.startswith(("Intensity", "Timecourse", "CpMeasure", "Lifetime")) and (not mask or mask.split("|")[1].startswith("Nuclear_Mask")): bad.append(w + "Output=objects needs a mask that can hold several objects")
        if stem.startswith("Colocalization"):
            ch = have.get("Channels", "").split(";"); th = [v for k, v in have.items() if k.startswith("Mask.") and v]
            bad += [w + "%sMask.Channel%s is missing" % (pre, c) for c in ch if c and "Mask.Channel" + c not in have]
            if len(set(th)) < len(th) or (mask and mask in th): bad.append(w + "a mask can be used once: as one channel's threshold, or as the region")
        if stem.startswith(("NuclearMorphology", "ManyNuclei")) and (S.get("ThresholdPath") == "nucleus" or S.get("SplitMethod") == "NucleusSplit"): bad.append(w + "it stops when the outlines are nuclei, as these segmentation settings make them")
    if not runs: note.append("Measurement settings.txt holds no measurement")
    return bad, note
def records(fiji):
    """every measurement on the menu of this Fiji's FluoroMAP: its record name and its name on the menu. None when no Fiji is given"""
    f = os.path.join(fiji or "", "plugins", "FluoroMAP", "0 Main menu", "FluoroMAP menu manifest.js")
    if not fiji or not os.path.isfile(f): return {}
    t = open(f, encoding="utf-8").read(); return {m.group(1): re.findall(r'\blabel:\s*"([^"]+)"', t[:m.start()])[-1] for m in re.finditer(r'\brecord:\s*"([^"]+)"', t)}
def check(folder, fiji=None, measuring=True):
    s, m = (os.path.join(folder, "Repeat analysis settings", x) for x in ("Segmentation settings.txt", "Measurement settings.txt"))
    if not os.path.isfile(s): return ["there is no " + s], []
    P = pairs(s); bad, note = segmentation(P)
    if os.path.isfile(m): b, n = measurement(pairs(m), P, records(fiji)); bad += b if measuring else []; note += n if measuring else ["%d problems in Measurement settings.txt, to correct before you measure" % len(b)] if b else []
    elif measuring: note.append("there is no Measurement settings.txt, so nothing will be measured")
    return bad, note
if __name__ == "__main__":
    for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")
    if len(sys.argv) not in (2, 3): sys.exit(__doc__)
    bad, note = check(*sys.argv[1:])
    for b in bad: print("PROBLEM  " + b)
    for n in note: print("note     " + n)
    print("%d problems" % len(bad) if bad else "No problems found."); sys.exit(1 if bad else 0)
