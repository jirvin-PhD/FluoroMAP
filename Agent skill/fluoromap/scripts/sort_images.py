# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Check whether a folder of images is laid out the way FluoroMAP needs it, and lay the images out anew when it isn't.

FluoroMAP takes this and nothing else:

  My experiment/          the experiment: the folder you give to FluoroMAP
    Control/              a folder for each condition, even when there is only one. Its name is the condition's name in every table
      image 1.czi         the images, directly inside: one file for each image, all of one file type
      image 2.czi
    Drug 10 uM/
      image 1.czi

  python sort_images.py --images <folder>
        Says whether the folder fits, what is wrong with it, and how the files are named. Needs no Fiji and changes nothing.
        Ends with exit code 0 only when it fits
  python sort_images.py --images <folder> --plan <plan.csv> --condition "<pattern>" [--map <table.csv>] [--leave-out "<pattern>"]
        Writes a plan, a table that says which image goes into which condition. Nothing is copied yet
  python sort_images.py --images <folder> --plan <plan.csv> --to <new folder> [--link]
        Copies the images as the plan says. The person's own files stay as they are

--condition   a regular expression for the part of a file's path that names its condition, such as the path Day 1/WT_DMSO_03.tif.
              What stands in round brackets counts, and several brackets are joined by a space: "(WT|KO)_(DMSO|Drug)" gives
              WT DMSO, WT Drug, KO DMSO and KO Drug
--one         in place of --condition: all images belong to one condition, with this name
--map         a table of two columns, found and condition: what --condition finds, and the name it gets. For a plate's wells, or
              for better names. Several may get one name, and a blank name leaves them out
--leave-out   a regular expression for files that stay out, such as overviews
--link        gives each file a second name in place of a copy. It takes no room, and works on the same disk only. An edit to one
              is then an edit to both, so it is for files that nobody edits
"""
import argparse, csv, hashlib, os, re, shutil, sys, time
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")
IMAGE = set("tif tiff btf tf2 tf8 czi nd2 lif lof xlef lsm zvi oib oif oir vsi ims ics ids dv r3d stk flex mrc sld sldy spe svs scn ndpi qptiff bif obf msr sdt cxd ipw mvd2 acff liff c01 dib png jpg jpeg jp2 bmp gif".split())
MANY = {"lif", "lof", "xlef", "czi", "nd2", "vsi", "ims", "sld", "sldy", "mvd2", "flex", "oib", "oif", "scn", "ndpi", "svs"}  # can hold several images in one file
PICTURE = {"png", "jpg", "jpeg", "jp2", "bmp", "gif"}  # made for looking at, not for measuring
OURS = re.compile(r"_FluoroMAP Documentation$|_?FluoroMAP Results|_Measurement - ", re.I)
WORKING = {"temp", "individual selections", "3d selections", "timecourse selections", "cellprofiler images", "3d colocalization images", "timecourse colocalization images", "timecourse 3d colocalization images", "merged", "frap series"}  # FluoroMAP keeps its own files in folders of these names, and leaves them out
CUT = re.compile(r".*\s(Cell|Selection)\s+[0-9]+(\s.*)?$")  # its tables would cut such a condition's name off
OTHER = re.compile(r"\b(dark ?(field|frame|current)s?|flat ?(field|frame)s?|shading|blanks?|background|beads?|calibration|overviews?|thumb(nail)?s?|previews?|export(s|ed)?|old|backup|junk|trash|analy[sz]\w*|results?|figures?|montages?|projections?|mips?|snapshots?|raw|processed|unused|exclude[ds]?|misc|temp|tmp)\b", re.I)
DYES = "DAPI|Hoechst|BFP|CFP|GFP|EGFP|YFP|RFP|FITC|TRITC|PE|TxRed|TexasRed|Texas Red|mCherry|tdTomato|Cy2|Cy3|Cy5|Cy7|AF\\d{3}|A\\d{3}|Alexa ?\\d{3}|BF|DIC|Phase|TL|Brightfield"
NOTE = "Where each image came from.csv"
def natural(s): return [(0, int(t), "") if t.isdigit() else (1, 0, t.lower()) for t in re.findall(r"\d+|\D+", s)]
def ending(f): return os.path.splitext(f)[1][1:].lower()
def stem(f): return re.sub(r"(\.ome)?\.[^.]*$", "", f, flags=re.I)
def listed(names, most=6): names = list(names); return ", ".join(names[:most]) + (", ... (%d in all)" % len(names) if len(names) > most else "")
def count(n, word): return "%d %s%s" % (n, word, "" if n == 1 else "s")
def scan(top):
    """Every image below a folder, by its path from there, the folders, and what FluoroMAP made there"""
    images, folders, made, rest = [], [], [], {}
    for d, sub, names in os.walk(top):
        rel = os.path.relpath(d, top).replace("\\", "/"); rel = "" if rel == "." else rel + "/"; keep = []
        for s in sorted(sub, key=natural):
            if rel == "" and OURS.match(s): made.append(s)
            elif s[0] == "." or s.lower().endswith(".oif.files") or (s[0] == s[-1] == "_" and s[1:-1] + ".vsi" in names): pass  # the second half of an Olympus file
            elif rel.count("/") == 1 and s.lower() in WORKING or os.path.isfile(os.path.join(d, s, "FluoroMAP darkfield images.txt")): pass
            else: keep.append(s)
        sub[:] = keep; folders += [rel + s for s in keep]; images += [rel + f for f in sorted(names, key=natural) if f[0] != "." and ending(f) in IMAGE]
        for f in names: rest[ending(f)] = rest.get(ending(f), 0) + (ending(f) not in IMAGE)
    return images, folders, made, rest
def measured(images):
    """The images to analyze: pictures made for looking at stand aside when there are others"""
    return [p for p in images if ending(p) not in PICTURE] or images
def set_aside(pictures):
    by = {}; [by.setdefault(p.rpartition("/")[0], []).append(p) for p in pictures]
    return "NOTE     %s set aside, because %s files are made for looking at, and FluoroMAP takes one file type in a run: %s" % (count(len(pictures), "picture"), ", ".join("." + k for k in sorted({ending(p) for p in pictures})), listed([p.rpartition("/")[2] for p in by.get("", [])] + ["%s/ (%d)" % (d, len(v)) for d, v in by.items() if d]))
def cut(q): return [("9" if t.isdigit() else "a" if t.isalpha() else "", t) for t in re.findall(r"\d+|[^\W\d_]+|[\W_]", re.sub(r"[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}", "<code>", q))]
def patterns(images, most=8):
    """How the files are named, shortened to what varies: {WT, KO}_{DMSO, Drug}_{1 to 12}.tif"""
    deep = {}; [deep.setdefault(i, set()).add(q) for p in images for i, q in enumerate(p.split("/")[:-1])]; groups = {}
    for p in images:
        *dirs, name = p.split("/"); base, end = os.path.splitext(name); parts = []
        for i, q in enumerate(dirs): parts += ([("a", q)] if len(deep[i]) <= 12 else cut(q)) + [("", "/")]
        parts += cut(base) + [("", end)]; groups.setdefault(tuple(k or v for k, v in parts), []).append([v for k, v in parts])
    def show(kind, col):
        seen = sorted(set(col), key=natural)
        if len(seen) == 1: return seen[0]
        if kind == "9" and len(seen) > 4: return "{%s to %s}" % (seen[0], seen[-1])
        return "{" + ", ".join(seen[:12]) + (", ... %d in all" % len(seen) if len(seen) > 12 else "") + "}"
    by = sorted(groups.items(), key=lambda g: -len(g[1])); out = ["%s called  %s" % (count(len(r), "image"), "".join(show(k, c) for k, c in zip(sig, zip(*r)))) for sig, r in by[:most]]
    return out + (["%s named in %d other ways, such as %s" % (count(sum(len(r) for s, r in by[most:]), "image"), len(by) - most, ", ".join("".join(r[0]) for s, r in by[most:most + 3]))] if len(by) > most else [])
def parts(images):
    """Channels, planes or frames that seem to be files of their own: (what, a pattern for --do prepare, its values, files for each image)"""
    tries = [("channel", q) for q in (r"[_\- ]w(\d)", r"[_\- ][Cc][Hh]?(\d{1,2})(?!\d)", r"[_\- ]C=(\d+)", r"(?<=\d)[Cc][Hh]?(\d{1,2})(?!\d)", r"[_\- ]d(\d)$", r"[_\- ](%s)(?![A-Za-z0-9])" % DYES, r"(?:^|(?<=/))(%s|[Cc][Hh]?\d)/" % DYES)] + [("plane", q) for q in (r"[_\- ][Zz](\d+)", r"(?<=\d)[Zz](\d+)")] + [("frame", q) for q in (r"[_\- ][Tt](\d+)", r"(?<=\d)[Tt](\d+)")]
    def find(q, p): d, _, f = stem(p).rpartition("/"); m = re.search(q, f); return (m, d + "/" + f[:m.start()] + f[m.end():]) if m else (re.search(q, stem(p)), re.sub(q, "", stem(p), count=1))
    out = []
    for what, q in tries:
        if any(w == what for w, *_ in out): continue
        got = [(p,) + find(q, p) for p in images]; sets = {}; [sets.setdefault(rest, set()).add(m.group(1)) for p, m, rest in got if m]; sizes = sorted(len(v) for v in sets.values()); values = sorted({v for w in sets.values() for v in w}, key=natural)
        if sum(1 for p, m, rest in got if m) < 0.7 * len(images) or not sizes or sizes[len(sizes) // 2] < 2: continue
        front = {m.group(0)[:m.start(1) - m.start()] for p, m, rest in got if m}; plain = re.sub(r"([.+()\[\]])", r"\\\1", front.copy().pop()) + "(" + (r"\d" if all(v.isdigit() and len(v) == 1 for v in values) else r"\d+" if all(v.isdigit() for v in values) else "|".join(values)) + ")" + ("/" if q.endswith("/") else "")
        out.append((what, plain if len(front) == 1 and all((find(plain, p)[0] or [0])[0] == (m[0] if m else 0) for p, m, rest in got) else q, values, sizes[len(sizes) // 2]))
    return out
def joined(p, split):
    """A file's name without what counts its channel, plane or frame: the same for all files of one image"""
    p = stem(p)
    for what, q, *_ in split: d, _, f = p.rpartition("/"); p = d + "/" + re.sub(q, "", f, count=1) if re.search(q, f) else re.sub(q, "", p, count=1)
    return p
def beside_it(up, name):
    """The other folders in the folder above that hold images, in themselves or one folder further down"""
    def holds(d, more):
        try: inside = sorted(os.scandir(d), key=lambda q: q.is_dir())[:300]
        except OSError: return False
        return any(ending(q.name) in IMAGE - PICTURE for q in inside if q.is_file()) or more and any(holds(q.path, False) for q in inside if q.is_dir() and q.name[0] not in "._")
    return [s for s in sorted(os.listdir(up), key=natural)[:300] if s != name and s[0] not in "._" and os.path.isdir(os.path.join(up, s)) and holds(os.path.join(up, s), True)]
def alike(top, images, seconds=8):
    """Images that seem to be the same one under two names: the same size, and the same bytes in three places"""
    sizes, seen, t0 = {}, {}, time.time(); [sizes.setdefault(os.path.getsize(os.path.join(top, p)), []).append(p) for p in images]
    for n, ps in sizes.items():
        for p in ps if len(ps) > 1 and n > 0 else []:
            if time.time() - t0 > seconds: return [v for v in seen.values() if len(v) > 1]
            h = hashlib.md5()
            with open(os.path.join(top, p), "rb") as f:
                for at in (0.2, 0.5, 0.8): f.seek(int(at * n)); h.update(f.read(65536))
            seen.setdefault((n, h.digest()), []).append(p)
    return [v for v in seen.values() if len(v) > 1]
REPEAT = re.compile(r"(n|r|no|nr|rep(licate|eat)?|exp(t|eriment)?|day|d|mouse|animal|rat|fish|worm|embryo|donor|patient|plate|batch|well|field|fov|set|run|trial)?[ ._#-]*\d{1,4}", re.I)  # counts something, and doesn't say what was done
def factors(names):
    """Two things that the conditions' names cross, such as a cell line and a treatment: {name: (one, the other)}, or None"""
    names = list(dict.fromkeys(names))
    for word in (r"[^\s_,+]+", r"[^\s_,+\-]+"):
        for k in (1, -1, 2, -2, 3, -3):
            cut = {}
            for n in names:
                w = [m.span() for m in re.finditer(word, n)]; i = k if k > 0 else len(w) + k
                if 0 < i < len(w): cut[n] = (n[:w[i - 1][1]], n[w[i][0]:])
            if len(cut) < max(4, len(names)): continue
            one, two = ([q[i] for q in cut.values()] for i in (0, 1))
            if len(set(one)) > 1 and all(one.count(v) > 1 for v in one) and sum(two.count(v) > 1 for v in set(two)) > 1 and len(names) >= 0.6 * len(set(one)) * len(set(two)): return cut
    return None
def crossed(names):
    """What to ask about conditions whose names cross two things"""
    two = factors(names)
    if not two: return []
    one, other = (list(dict.fromkeys(q[i] for q in two.values())) for i in (0, 1)); again = next((v for v in (one, other) if all(REPEAT.fullmatch(x) for x in v)), None)
    if again: return ["ASK      what %s stand for, as %s come with each. Days, animals or donors are repeats of the experiment, and each is measured against its own control. Wells or fields of one experiment belong together in one folder" % (listed(again), listed(other if again is one else one))]
    return ["ASK      whether the conditions fall into groups for the figure: %s, each with %s" % (listed(one), listed(other))]
def taken(top, series=False):
    """The images FluoroMAP would look at: those directly inside a condition's folder, or in the folders of its series"""
    return [p for p in scan(os.path.abspath(top))[0] if 0 < p.count("/") <= (2 if series else 1)]
def sharing(direct):
    """The words in the files' names that tell the images of each folder apart, the same ones in every folder. Conditions may lie together there"""
    each = {}; v0 = lambda v: [p for p in v if not OTHER.search(re.sub(r"[_\-]+", " ", stem(p.rpartition("/")[2])))] or v  # overviews and the like have a question of their own
    for c, v in direct.items(): each[c] = [{q for q in re.split(r"[\s_\-.,()+]+", stem(p.rpartition("/")[2]).lower()) if re.search(r"[^\W\d_]{2,}", q) and not re.fullmatch(r"[^\W\d_]{1,5}\d+", q)} for p in v0(v)]
    differ = [set.union(*v) - set.intersection(*v) for v in each.values()]; same = set.intersection(*differ) if differ else set(); files = [q for v in each.values() for q in v]
    if not 2 <= len(same) <= 12 or len({len(q & same) for q in files}) != 1 or not files[0] & same or any(sum(w in q for q in files) < 2 for w in same): return []
    return ["ASK      whether several conditions share each folder: the files in %s are told apart by %s" % ("each of them" if len(direct) > 1 else "it", listed(sorted(same, key=natural), 12))]
def check(top, series=False, quick=False):
    """What stands between this folder and a run: the lines to print, and whether it fits. series: each subfolder of a condition is a time series"""
    top = os.path.abspath(top); found, folders, made, rest = scan(top); images = measured(found); aside = [p for p in found if ending(p) in PICTURE] if len(images) < len(found) else []; out, bad = [], []; problem = bad.append; name = os.path.basename(top); up = os.path.dirname(top)
    direct = {}; loose = [p for p in images if "/" not in p]; deep = [p for p in images if p.count("/") > (2 if series else 1)]; [direct.setdefault(p.split("/")[0], []).append(p) for p in images if 0 < p.count("/") <= (2 if series else 1)]
    if not images: return ["PROBLEM  no image was found in %s%s" % (top.replace("\\", "/"), ", only " + listed("%d .%s" % (n, e) for e, n in sorted(rest.items()) if n) if any(rest.values()) else "")], False
    use = [p for v in direct.values() for p in v] or images; split = parts(use)
    if not name or not up or up == top: problem("this is a whole disk. Put the experiment into a folder of its own")
    if "'" in name: problem("the runner can't take a folder called " + name + ", because of the '")
    # where the images lie
    below = {}; [below.setdefault(p.rpartition("/")[0], []).append(p) for p in deep]; where = lambda q: listed(["%s/ (%d)" % (d, len(v)) for d, v in q.items()], 8)
    ones = [c for c, v in direct.items() if len({joined(p, split) for p in v}) == 1]; single = bool(direct) and len(ones) == len(direct) and (len(direct) > 4 or bool(split))  # every folder holds one image
    near = beside_it(up, name) if (loose and not direct and not deep or single) and up != top and os.access(up, os.R_OK) else []
    if single: out.append("ASK      whether each of these %d folders is a condition or just the folder of one image: every one holds a single image%s" % (len(ones), ". If this folder is one condition itself, the experiment is the folder above it, %s, which holds images in these too: %s" % (up.replace("\\", "/"), listed(near)) if near and not deep else ""))
    if loose and not direct and not deep:
        problem("%s in this folder itself, where FluoroMAP doesn't look. FluoroMAP needs a folder for each condition, even when there is only one" % ("all %d images lie" % len(loose) if len(loose) > 1 else "the only image lies"))
        if near: out.append("ASK      whether this folder is one condition of an experiment. The folder above it, %s, holds images in these too: %s. If they are the conditions, the experiment is %s" % (os.path.basename(up), listed(near), up.replace("\\", "/")))
    elif loose: problem("%s in the experiment folder itself, where FluoroMAP doesn't look: %s" % (count(len(loose), "image") + (" lies" if len(loose) == 1 else " lie"), listed(loose)))
    if deep:
        problem("%s too deep for FluoroMAP, which looks one folder down and no further: %s" % (count(len(deep), "image") + (" lies" if len(deep) == 1 else " lie"), where(below)))
        tops = {}; [tops.setdefault(p.split("/")[0], {}).setdefault(p.split("/")[1], []).append(p) for p in deep]; sub = [set(v) for v in tops.values()]
        if not direct and not loose:
            if len(tops) == 1: out.append("ASK      whether the experiment is one folder further down: everything lies in %s/%s" % (top.replace("\\", "/"), next(iter(tops))))
            elif all(s == sub[0] for s in sub) and len(sub[0]) > 1 and not any(q.endswith("/") for _, q, *_ in split): out.append("ASK      what %s are: each holds the same folders, %s. Days or animals are repeats of the experiment, and stay apart. Groups, such as genotypes, become part of the condition's name" % (listed(tops), listed(sorted(sub[0], key=natural))))
            one = [{re.sub(r"\d+", "#", stem(p.rpartition("/")[2])) for p in v} for v in below.values()]
            if len(below) > 1 and not split and min(len(v) for v in below.values()) > 4 and all(len(v) == 1 for v in one) and all(d.count("/") == 1 for d in below): out.append("ASK      whether each lowest folder is one time series and its files the frames. Then see *Frames in separate files* in references/time-series.md")
            if max(len({joined(p, split) for p in v}) for v in below.values()) == 1 and len(below) > 2: out.append("ASK      whether every image has a folder of its own here: each of the %d lowest folders holds one" % len(below))
    # what the folders are called
    for c in direct:
        if CUT.match(c): problem('FluoroMAP stops at the folder name "%s", because its tables would cut it off before "Cell" or "Selection" and the number. "%s" would do' % (c, re.sub(r"\b(Cell|Selection)\s+(?=\d)", r"\1-", c)))
    spelled = {}; [spelled.setdefault(re.sub(r"[\W_]+", "", c.lower()), []).append(c) for c in direct]
    for v in spelled.values():
        if len(v) > 1: out.append("ASK      whether these are one condition written in different ways: " + ", ".join(v))
    odd = [c for c in direct if OTHER.search(re.sub(r"[_\-]+", " ", c)) or c[0] == "_"]
    if odd: out.append("ASK      whether these belong in the analysis. FluoroMAP takes every folder that holds images for a condition: " + listed(odd))
    other = [p for p in use if OTHER.search(re.sub(r"[_\-]+", " ", stem(p.rpartition("/")[2])))]
    if 0 < len(other) < len(use) / 2: out.append("ASK      whether these images belong in the analysis: " + listed(other))
    empty = [f for f in folders if "/" not in f and f not in direct and not any(p.startswith(f + "/") for p in deep + aside)]
    if empty: out.append("NOTE     folders without images. FluoroMAP warns about them and goes on: " + listed(empty))
    if aside:
        kind = ", ".join("." + k for k in sorted({ending(p) for p in aside})); out.append(set_aside(aside)); alone = [c for c in dict.fromkeys(p.split("/")[0] for p in aside if "/" in p) if not any(p.startswith(c + "/") for p in images) and not OTHER.search(re.sub(r"[_\-]+", " ", c))]
        if alone: out.append("ASK      whether these are conditions as well: %s. They hold nothing but %s files. If they are, their images are needed as the microscope wrote them" % (listed(alone), kind))
    # what kind of files they are
    kinds = {}; [kinds.setdefault(ending(p), []).append(p) for p in use]; each = [{ending(p) for p in v} for v in direct.values()]; say = ", ".join("%d .%s" % (len(v), k) for k, v in sorted(kinds.items(), key=lambda q: -len(q[1])))
    if len(kinds) > 1 and each and all(q == each[0] for q in each): out.append("ASK      which files to analyze: every condition holds %s, and a run takes one type, the one that FileType in the settings names. The microscope's own files are the ones to take, when the others were exported from them" % say)
    elif len(kinds) > 1: problem("the images are of %d file types, and a run takes one and leaves the others out without a word: %s" % (len(kinds), say))
    if set(kinds) <= PICTURE: out.append("ASK      whether the microscope's own files still exist: .%s files are made for looking at, and most have lost gray levels and the pixel size" % ", .".join(sorted(set(kinds) & PICTURE)))
    if split:
        words = "%s: " % " and ".join("each %s seems to be a file of its own, %d for each image (%s)" % (what, n, listed(values, 5)) for what, q, values, n in split) + "FluoroMAP needs all of an image in one file. --do prepare puts them together: " + " ".join('--%ss "%s"' % (what, q) for what, q, *_ in split)
        if all(what == "frame" for what, *_ in split): out.append("ASK      whether these are frames of time series: " + words)
        else: problem(words)
    if set(kinds) & MANY and not split: out.append("NOTE     a .%s file can hold several images, and FluoroMAP takes files of one image only. %s" % (", .".join(sorted(set(kinds) & MANY)), "--do look says so if it does" if direct else "If these do, cut them up first with --do prepare, which names the images, and sort what it makes"))
    for c, v in direct.items():
        seen = {}; [seen.setdefault(stem(p).lower(), []).append(p) for p in v]; two = [w for w in seen.values() if len(w) > 1 and len({ending(p) for p in w}) == 1]
        if two: problem("FluoroMAP stops when two images of a condition have one name: " + listed([" and ".join(w) for w in two], 3))
    if not quick:
        same = alike(top, images)
        if same: out.append("ASK      whether these are copies of one image, which would count its cells twice: " + listed([" = ".join(v[:4]) for v in same], 5))
    if made: out.append("NOTE     FluoroMAP has been run here: %s. A run without --copy replaces what it holds" % listed(made))
    far = max(len(top) * 1 + len(name) + len(p) + 60 for p in images)
    if far > 250 and os.name == "nt": out.append("NOTE     the names are long: some of FluoroMAP's files would have paths of about %d letters, and Windows' own programs can fail on more than 260. A shorter folder name helps" % far)
    show = ["FOLDER   " + top.replace("\\", "/")]
    if direct: show += ["  %-28s %s   %s" % (c + "/", count(len(v), "image"), listed([p[len(c) + 1:] for p in v], 3)) for c, v in list(direct.items())[:40]] + (["  ... and %d more folders" % (len(direct) - 40)] if len(direct) > 40 else [])
    show += ["NAMES    " + q for q in patterns(images)] + ["PROBLEM  " + q for q in bad] + out
    if direct and not bad: show.append("ASK      whether these are the conditions%s: %s" % (", and which one is the control" if len(direct) > 1 else "", listed(direct, 20)))
    if direct and not bad: show += sharing(direct) + crossed(direct)
    return show, not bad
def plan(top, a):
    """Which image goes into which condition, by the patterns given: writes the table and says what is in it"""
    images = scan(top)[0]; real = set(measured(images)); names, rows, why, written = {}, [], {}, {}
    if a.map:
        for r in csv.reader(open(a.map, encoding="utf-8-sig", newline="")):
            if len(r) > 1 and [q.strip().lower() for q in r[:2]] != ["found", "condition"]: names[r[0].strip().lower()] = r[1].strip(); written[r[0].strip().lower()] = r[0].strip()
    for p in images:
        m = re.search(a.condition, p) if a.condition else None; found = " ".join(q.strip() for q in m.groups() if q) if m else ""; to = a.one or names.get(found.lower(), "") if a.map or a.one else found
        no = "made for looking at, and a run takes one file type" if p not in real else "matches --leave-out" if a.leave_out and re.search(a.leave_out, p) else "" if a.one else "--condition finds nothing in the name" if not found else "not in the map: " + found if a.map and found.lower() not in names else "left out by the map" if not to else ""
        rows.append([p, "" if no else re.sub(r"\s+", " ", to).strip(" ."), p.rpartition("/")[2], [q for q in m.groups() if q] if m else []]); why.setdefault(no, []).append(p)
    used = {}; [used.setdefault((r[1].lower(), stem(r[2]).lower()), []).append(r) for r in rows if r[1]]
    if any(len(v) > 1 for v in used.values()):  # the same name twice in one condition: put the folders in front that the condition doesn't name
        for r in rows: r[2] = " - ".join([q for q in r[0].split("/")[:-1] if q not in r[3] and q != r[1]] + [r[2]]) if ending(r[2]) not in ("oif", "vsi") else r[2]
    with open(a.plan, "w", encoding="utf-8-sig", newline="") as f: w = csv.writer(f); w.writerow(["file", "condition", "new name"]); w.writerows(r[:3] for r in rows)
    print("PLAN     %d of %s in %s, written to %s. A blank condition leaves an image out" % (sum(1 for r in rows if r[1]), count(len(images), "image"), count(len({r[1] for r in rows if r[1]}), "condition"), a.plan)); tell(rows); [print(q) for q in crossed(sorted({r[1] for r in rows if r[1]}, key=natural))]
    for q, v in why.items():
        if q: print("LEFT OUT %s, %s: %s" % (count(len(v), "image"), q, listed(v)))
    missing = [written[q] for q in names if names[q] and q not in {" ".join(g.strip() for g in r[3]).lower() for r in rows}]
    if missing: print("PROBLEM  the map names what no image has: " + listed(missing, 12))
    wrong = faults(rows); [print("PROBLEM  " + q) for q in wrong]
    print("Settle these first, in the choices or in the table itself" if wrong else "Show the person which images go where%s. With their yes, copy them: --images and --plan as before, with --to <new folder> in place of the rest" % (" and which are left out" if len(why) > 1 else ""))
    return not wrong
def tell(rows):
    by = {}; [by.setdefault(r[1], []).append(r[2]) for r in rows if r[1]]
    for c in sorted(by, key=natural): print("  %-28s %s   %s" % (c + "/", count(len(by[c]), "image"), listed(by[c], 3)))
def faults(rows):
    """What FluoroMAP or the disk would not take"""
    out, used, kinds = [], {}, {}
    for p, c, n in (r[:3] for r in rows):
        if not c: continue
        used.setdefault((c.lower(), stem(n).lower()), []).append(p); kinds.setdefault(ending(n), []).append(p)
        if ending(p) != ending(n): out.append("%s would lose its ending as %s" % (p, n))
    for c in sorted({r[1] for r in rows if r[1]}):
        if re.search(r'[\\/:*?"<>|]', c): out.append('a folder can\'t be called "%s", because of \\ / : * ? " < > or |' % c)
        if re.fullmatch(r"(con|prn|aux|nul|com\d|lpt\d)(\..*)?", c, re.I): out.append('Windows can\'t make a folder called "%s". Write the name out' % c)
        if CUT.match(c): out.append('FluoroMAP stops at the condition name "%s". "%s" would do' % (c, re.sub(r"\b(Cell|Selection)\s+(?=\d)", r"\1-", c)))
        if OURS.match(c) or c[0] in "._": out.append('"%s" is a name that FluoroMAP keeps for itself or leaves out' % c)
    for v in used.values():
        if len(v) > 1: out.append("two images would get one name: " + " and ".join(v[:3]))
    if len(kinds) > 1: out.append("the plan holds %d file types, and a run takes one: %s" % (len(kinds), ", ".join("%d .%s" % (len(v), k) for k, v in kinds.items())))
    if not used: out.append("no image is given a condition")
    return out[:20]
def beside(top, p):
    """The folder that belongs to an Olympus file, which can't be opened without it"""
    d, f = os.path.split(p); s = os.path.join(d, "_" + f[:-4] + "_") if ending(f) == "vsi" else p + ".files" if ending(f) == "oif" else ""; return s if s and os.path.isdir(os.path.join(top, s)) else ""
def note(top, made):
    """The table that says where each image came from. made: (path of the image below top, the files it was made from)"""
    with open(os.path.join(top, NOTE), "w", encoding="utf-8-sig", newline="") as f: w = csv.writer(f); w.writerow(["condition", "image", "came from"]); w.writerows([q.rpartition("/")[0], q.rpartition("/")[2], "; ".join(files)] for q, files in made)
def lay_out(top, a):
    """Copies the images as the plan says, checks each copy, and writes down where it came from"""
    rows = [[q.strip() for q in (r + ["", ""])[:3]] for r in csv.reader(open(a.plan, encoding="utf-8-sig", newline="")) if r and r[0].strip()]; rows = rows[1:] if rows and rows[0][0].lower() == "file" else rows; to = os.path.abspath(a.to)
    for r in rows: r[0] = r[0].replace("\\", "/"); r[2] = r[2] or r[0].rpartition("/")[2]
    wrong = faults(rows) + ["the plan names a file that isn't there: " + r[0] for r in rows if r[1] and not os.path.isfile(os.path.join(top, r[0]))][:10]; full = os.path.normcase(to) + os.sep; src = os.path.normcase(os.path.abspath(top)) + os.sep
    if full.startswith(src) or src.startswith(full): wrong.append("the new folder can't lie inside the old one, or the old one inside the new")
    if "'" in to: wrong.append("the new folder's path can't hold a '")
    jobs = [(os.path.join(top, p), os.path.join(to, c, n)) for p, c, n in rows if c]
    for p, c, n in rows:
        s = beside(top, p) if c else ""
        if s and n != p.rpartition("/")[2]: wrong.append(p + " can't get another name, because its folder goes by it")
        for d, _, fs in os.walk(os.path.join(top, s)) if s else []: jobs += [(os.path.join(d, f), os.path.join(to, c, os.path.basename(s), os.path.relpath(os.path.join(d, f), os.path.join(top, s)))) for f in fs]
    goal = {os.path.normcase(q) for _, q in jobs} | {os.path.normcase(os.path.join(to, NOTE))}; there = [os.path.join(d, f) for d, _, fs in os.walk(to) for f in fs]; strange = [q for q in there if os.path.normcase(q) not in goal] or (there if there and not os.path.isfile(os.path.join(to, NOTE)) else [])
    if strange: wrong.append("the new folder holds other files already, such as %s. Give --to a new folder" % strange[0].replace("\\", "/"))
    if wrong: print("\n".join("PROBLEM  " + q for q in wrong)); return False
    size = sum(os.path.getsize(s) for s, q in jobs if not os.path.exists(q)); os.makedirs(to, exist_ok=True); free = shutil.disk_usage(to).free
    if not a.link and size * 1.05 > free: print("PROBLEM  the copy takes %.1f GB, and that disk has %.1f GB free. Choose another disk, or --link if the new folder is on the same disk as the images" % (size / 1e9, free / 1e9)); return False
    def looks(q): n = os.path.getsize(q); f = open(q, "rb"); out = [n] + [(f.seek(int(at * n)), f.read(65536))[1] for at in (0, 0.5, 0.9)]; f.close(); return out
    old = os.path.join(top, NOTE); first = {(r[0] + "/" if r[0] else "") + r[1]: r[2] for r in csv.reader(open(old, encoding="utf-8-sig", newline="")) if len(r) > 2} if os.path.isfile(old) else {}  # images that --do prepare made: name the files behind them
    note(to, [(c + "/" + n, [first.get(p, os.path.join(os.path.abspath(top), p).replace("\\", "/"))]) for p, c, n in rows if c])
    t0 = time.time(); said = t0; kept = 0
    for i, (s, q) in enumerate(jobs):
        os.makedirs(os.path.dirname(q), exist_ok=True)
        if os.path.exists(q) and looks(s) == looks(q): kept += 1; continue  # made by a run that was cut short
        try: os.path.exists(q) and os.remove(q); os.link(s, q) if a.link else shutil.copy2(s, q)
        except OSError as e: print("PROBLEM  stopped at %s: %s%s. Run the same command again to go on" % (s, e, ". A second name works only on the same disk, and not on every kind of disk" if a.link else "")); return False
        if looks(s) != looks(q): print("PROBLEM  the copy of %s differs from the file. Run the same command again" % s); return False
        if time.time() - said > 20: said = time.time(); print("  %d of %d files" % (i + 1, len(jobs)), flush=True)
    print("%s %s in %.0f s%s. %s says where each came from" % ("LINKED  " if a.link else "COPIED  ", count(sum(1 for r in rows if r[1]), "image"), time.time() - t0, ", %d of them there already" % kept if kept else "", NOTE)); return True
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); p.add_argument("--images", required=True)
    for q in ("--plan", "--condition", "--one", "--map", "--leave-out", "--to"): p.add_argument(q, default="")
    p.add_argument("--link", action="store_true"); a = p.parse_args(); top = os.path.abspath(a.images)
    if not os.path.isdir(top): sys.exit("There is no folder " + top)
    if a.to:
        if not a.plan or not os.path.isfile(a.plan): p.error("--to needs --plan, a table made with --condition or by hand")
        if a.condition or a.one or a.map or a.leave_out: p.error("--condition, --one, --map and --leave-out make a plan, and --to carries it out. Run them one after the other, so the person can see the plan in between")
        if not lay_out(top, a): sys.exit(1)
        top = os.path.abspath(a.to)
    elif a.condition or a.one:
        if not a.plan: p.error("--condition and --one need --plan, the table to write")
        if a.condition and (a.one or re.compile(a.condition).groups < 1): p.error("--condition needs at least one pair of round brackets, around what names the condition, and goes without --one")
        sys.exit(0 if plan(top, a) else 1)
    elif a.plan or a.map or a.leave_out or a.link: p.error("say what names the condition with --condition or --one, or where the images go with --to")
    lines, fits = check(top); print("\n".join(lines)); apart = any("--do prepare puts them together" in l for l in lines)
    if fits: print("FITS     FluoroMAP can take this folder as --experiment: %s\nnext     %sscripts/run_fluoromap.py with --do look, then ask the person every ASK line and the questions of step 3 in SKILL.md, all at once" % (top.replace("\\", "/"), "if the ASK line above is right that several files are one image, put them together first, with the --do prepare it names, and go on with the folder that makes. Then " if apart else ""))
    else: print("DOES NOT FIT as it is. Ask the person what the PROBLEM and ASK lines leave open, then %slay the images out anew (references/folder-structure.md), or give another folder" % ("put the files of each image together with the --do prepare that is named above (references/preparing-files.md) and check the folder that makes. For all else " if apart else ""))
    sys.exit(0 if fits else 1)
if __name__ == "__main__": main()
