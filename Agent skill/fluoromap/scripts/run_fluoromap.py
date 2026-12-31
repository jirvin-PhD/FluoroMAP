# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Run FluoroMAP on one experiment from settings files, with nobody at the screen.

  python run_fluoromap.py --fiji <Fiji folder> --experiment <folder> --settings <folder> --work <folder>
                          [--do look|prepare|all|segment|measure|pictures] [--copy] [--cells "Drug/image 1/3"] [--outline-channel N] [--minutes 30] [--install] [--visible]

--experiment  one folder with a subfolder of images for each condition
--settings    a folder holding "Repeat analysis settings/" (see references/settings-files.md)
--work        a new folder for this run's log.txt and its pictures of the outlines
--do          look: pictures of the images as they are, and what the files say. Needs no settings.
              prepare: a copy of the experiment in the work folder with one file for each image and all its channels in it.
              A file that holds several images is cut up. Files that hold one channel, plane or frame each are put
              together when you say which part of their names counts them: --channels "_w(\\d)" --planes "_z(\\d+)"
              --frames "_t(\\d+)", or by words, --channels "_(DAPI|GFP)". With --each-frame every frame of a series becomes
              an image of its own instead. --pages says what the pages of each file are when the file doesn't, or says it
              wrong: --pages channels, or with the one that changes fastest first, --pages "2 channels, slices". Needs no settings.
              all: images to measurements. segment: stop after the outlines. measure: measure the saved outlines
              pictures: only draw the outlines and masks of a finished run again
--cells       with --do pictures: draw only these cells, enlarged. Each is named by the first three columns of a results
              table, "condition/image/number", and several are joined by ;
--copy        work on a copy of the experiment, made in the work folder, so its results and earlier tries stay as they are
--install     let FluoroMAP download Cellpose, Nellie or cp_measure when a run needs one that is not installed.
              Ask the person first. Without it such a run stops and says how much it would download
--visible     a person is at the screen. FluoroMAP opens there, and what only a person can do waits for them, up to 4 hours
Prints what happened and ends with exit code 0 only when every step finished.
"""
import argparse, csv, ctypes, glob, os, re, shutil, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True; import check_settings, sort_images
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")  # a folder may be called α-tubulin, and Windows prints only its own letters
WAYS = {"look": "look", "prepare": "prepare", "all": "Run start to finish", "segment": "Run segmentation only", "measure": "Run measurements only", "pictures": "pictures"}
# Fiji's launcher on Windows loses every letter outside plain English on its command line, and an environment variable keeps
# them. So the command line starts only this, and what the driver needs goes in a variable
START = """eval("script", "var FM = String(Packages.java.lang.System.getenv('FLUOROMAP_RUN')).split('|'); try { eval(String(new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(new Packages.java.io.File(FM[0]).toPath()), 'UTF-8'))); } catch (e) { var w = new Packages.java.io.FileWriter(FM[1] + 'log.txt', true); w.write('END failed: ' + e + String.fromCharCode(10)); w.close(); }");
"""
def plain(q):
    """A folder's path in letters the launcher keeps: on Windows its short name, when it needs one and has one"""
    if os.name != "nt" or q.isascii(): return q
    b = ctypes.create_unicode_buffer(1000); ctypes.WinDLL("kernel32").GetShortPathNameW(ctypes.c_wchar_p(q), b, 1000)
    if not b.value or not b.value.isascii(): sys.exit("Fiji can't be started with these letters in the work folder's path: " + q + "\nGive --work a folder with only plain English letters in its whole path, such as C:/FluoroMAP runs/1. The images and the settings may stay where they are")
    return b.value
def start_hidden(cmd, cwd):
    """Windows: a normal Fiji on a desktop of its own, so nothing appears on the screen"""
    from ctypes import wintypes as W
    class SI(ctypes.Structure): _fields_ = [("cb", W.DWORD), ("r", W.LPWSTR), ("desk", W.LPWSTR), ("title", W.LPWSTR)] + [("n%d" % i, W.DWORD) for i in range(8)] + [("show", W.WORD), ("cb2", W.WORD), ("p2", ctypes.c_void_p), ("i", W.HANDLE), ("o", W.HANDLE), ("e", W.HANDLE)]
    class PI(ctypes.Structure): _fields_ = [("p", W.HANDLE), ("t", W.HANDLE), ("pid", W.DWORD), ("tid", W.DWORD)]
    u, k = ctypes.WinDLL("user32", use_last_error=True), ctypes.WinDLL("kernel32", use_last_error=True)
    u.CreateDesktopW.restype = W.HANDLE; u.CreateDesktopW.argtypes = [W.LPCWSTR, ctypes.c_void_p, ctypes.c_void_p, W.DWORD, W.DWORD, ctypes.c_void_p]
    name = "FluoroMAP%d" % os.getpid(); desk = u.CreateDesktopW(name, None, None, 0, 0x10000000, None); si = SI(); si.cb = ctypes.sizeof(SI); si.desk = name; pi = PI()
    if not desk or not k.CreateProcessW(None, ctypes.create_unicode_buffer(subprocess.list2cmdline(cmd)), None, None, False, 0x4000, None, cwd, ctypes.byref(si), ctypes.byref(pi)): sys.exit("Fiji did not start (Windows error %d)" % ctypes.get_last_error())
    def alive(): c = W.DWORD(); k.GetExitCodeProcess(pi.p, ctypes.byref(c)); return c.value == 259
    return pi.pid, alive, lambda: u.CloseDesktop(W.HANDLE(desk))
def weigh(top, leave, work):
    """How large a copy will be, in words. Ends the run when the disk has no room for it"""
    size = 0
    for d, sub, names in os.walk(top):
        out = set(leave(d, sub + names)); sub[:] = [s for s in sub if s not in out]; size += sum(os.path.getsize(os.path.join(d, f)) for f in names if f not in out)
    free, gb = shutil.disk_usage(work).free, lambda n: "%.1f GB" % (n / 1e9)
    if size * 1.1 > free: sys.exit("The copy would take " + gb(size) + ", and the work folder's disk has " + gb(free) + " free. Delete the work folders of tries that are no longer needed, or put --work on another disk")
    return gb(size)
def joins(exp, parts, aside):
    """For --do prepare: which files belong to one image, by the parts of their names that count channels, planes and frames"""
    sets, plan, bad = {}, [], []
    for d, sub, names in os.walk(exp):
        sub[:] = sorted(s for s in sub if s[0] not in "_."); rel = os.path.relpath(d, exp).replace("\\", "/"); rel = "" if rel == "." else rel + "/"
        for f in sorted(q for q in names if rel + q not in aside):
            to, stem, at = rel, os.path.splitext(f)[0], []
            for q in parts:
                m = re.search(q, stem) if q else None; n = re.search(q, to + stem) if q and not m else None  # each channel may have a folder of its own
                if q and not m and not n: break
                if n: to, _, stem = ((to + stem)[:n.start()] + (to + stem)[n.end():]).rpartition("/"); to += "/" if to else ""
                at.append((m or n).group(1) if q else ""); stem = stem[:m.start()] + stem[m.end():] if m else stem
            else: sets.setdefault((to + stem.strip(" _-.")).rstrip("/"), {})[tuple(at)] = rel + f  # a folder that holds nothing else lends its name
    homes = [n.rpartition("/")[0] for n in sets if n.count("/") > 1]
    if homes and len(set(homes)) == len(homes):  # a folder for the files of each image: the image goes into the folder above, named after both
        def lifted(n, both): up, own, name = n.rsplit("/", 2); return "%s/%s" % (up, name if not both and own.lower() in name.lower() else own + " " + name)
        for both in (False, True):
            new = {n: lifted(n, both) if n.count("/") > 1 else n for n in sets}
            if len(set(new.values())) == len(sets): sets = {new[n]: s for n, s in sets.items()}; break
    order = lambda q, v: [int(v)] if v.isdigit() else [q.find(v), v]
    got = [sorted({k[i] for s in sets.values() for k in s}, key=lambda v: order(parts[i], v)) for i in range(3)]
    for name, s in sorted(sets.items()):
        have = [[v for v in got[i] if any(k[i] == v for k in s)] for i in range(3)]; want = [(c, z, t) for t in have[2] for z in have[1] for c in got[0]]
        miss = [k for k in want if k not in s]
        if miss: bad.append("%s was left out: it lacks %s" % (name, ", ".join(" ".join(w + " " + v for w, v in zip(("channel", "plane", "frame"), k) if v) for k in miss[:4]))); plan.append("\t".join([name, "0", "0", "0"] + list(s.values())))  # its files are no images of their own either
        else: plan.append("\t".join([name + ".tif", str(len(got[0])), str(len(have[1])), str(len(have[2]))] + [s[k] for k in want]))
    return plan, bad, got
NEXT = "next     this is not the end. The person has to have said yes to the outlines and to what was found (step 9). Then read the numbers (step 11), make the figures and let the person pick (step 12), and hand over a brief (step 13)"
COPIED = "The experiment in it is a copy of: "
def home(exp):
    """Where a run's own copy of an experiment came from, through as many copies as there are. Blank when it is no copy"""
    at = exp.replace("\\", "/").rstrip("/"); first = at
    for _ in range(20):
        f = os.path.dirname(at) + "/Made by run_fluoromap.txt"; got = [l[len(COPIED):].strip().rstrip("/") for l in (open(f, encoding="utf-8").read().splitlines() if os.path.isfile(f) else []) if l.startswith(COPIED)]
        if not got: break
        at = got[-1]
    return at if at != first else ""
def measuring(frm):
    """The lines of Measurement settings.txt, which need not be there while cells are only outlined"""
    f = frm + "Repeat analysis settings/Measurement settings.txt"; return check_settings.pairs(f) if os.path.isfile(f) else []
def masks_only(frm):
    """Do the settings only draw what a measurement finds, and write no tables?"""
    said = [v for k, v in measuring(frm) if k.endswith(".MasksOnly")]; return bool(said) and all(v == "1" for v in said)
def bars(results, frm):
    """What BrightnessCutoff asks for in each image, in gray levels. It goes by the width of the field's background, which a crowded field reads off dim cells"""
    f = os.path.join(results, "_FluoroMAP Documentation", "Diagnostics", "Field background.csv"); asked = {}
    for k, v in measuring(frm):
        m = re.fullmatch(r"PunctaCountT?\.C(\d+)\.BrightnessCutoff", k); x = check_settings.number(v) if m else None
        if x: asked[m.group(1)] = x
    if not asked or not os.path.isfile(f): return
    by = {}
    for q in csv.DictReader(open(f, encoding="utf-8-sig", errors="replace")):
        w = check_settings.number(q.get("BackgroundWidth") or "")
        if q.get("Channel") in asked and w and (check_settings.number(q.get("Background") or "") or 0) > 3: by.setdefault(q["Channel"], {}).setdefault(q["Condition"] + "/" + q["Image"], []).append(w)
    for ch, each in by.items():
        level = sorted((sorted(v)[len(v) // 2] * asked[ch], n) for n, v in each.items()); lo, hi = level[0], level[-1]
        print("CUTOFF   channel %s: BrightnessCutoff=%g asks for spots that reach %.0f gray levels above the background%s" % (ch, asked[ch], lo[0], " in every image" if lo[0] == hi[0] else " in %s, and %.0f in %s" % (lo[1], hi[0], hi[1])) + (". That is no longer one rule for all images. Where little empty ground is left, this is read off dim cells. Use BrightnessCutoff=0 for every image and look again: A crowded field, in references/2d-puncta.md" if hi[0] >= 3 * lo[0] else ""))
def unlike(exp, theirs, line, seg):
    """Why a typed pixel size, z step or time between frames did not reach every image, and what to do: FluoroMAP gives it only to images that state what the reference image states, or nothing when there is no reference"""
    if any(k.startswith("Reference.") for k in seg): return "It goes only to images that record what the reference image in the settings records. Delete the lines that start with Reference. and run again"
    if "um per pixel" not in line: return "The others state their own, and FluoroMAP keeps it"
    try: rows = [r for r in csv.DictReader(open(glob.glob(glob.escape(exp) + "_FluoroMAP Results*/_FluoroMAP Documentation/Manifests/Source metadata manifest.csv")[0], encoding="utf-8-sig")) if (check_settings.number(r.get("PixelSizeX", "")) or 0) > 0 and check_settings.number(r["PixelSizeX"]) != check_settings.number(seg.get("PixelSizeOverrideXUm", "0"))]
    except (OSError, IndexError): rows = []
    by = {}; [by.setdefault(r["PixelSizeX"], []).append(r["Condition"] + "/" + r["File"]) for r in rows]
    if not by: return "The others state their own, and FluoroMAP keeps it"
    own = "; ".join("%d say %s um (%s)" % (len(v), k, ", ".join(v[:3]) + (", ..." if len(v) > 3 else "")) for k, v in list(by.items())[:4]); k, v = max(by.items(), key=lambda q: len(q[1])); some = " applied to 0 of" not in line or len(by) > 1  # one run gives the size to images of one kind
    return "The others state a size of their own, which FluoroMAP keeps: %s. If the person says that %s is wrong, %sadd these lines to Segmentation settings.txt, in place of any with the same names, and run again:\nadd      Reference.RepresentativeImage=%s\nadd      Reference.MetadataColumns=PixelX,PixelY,MetadataFrom\nadd      Reference.Metadata=%s,%s,info\nadd      AgreementSkip=pixel" % (own, k, "make those images an experiment of their own, " if some else "", (theirs if os.path.isfile(theirs + v[0]) else exp) + v[0], k, k)
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for a in ("--fiji", "--experiment", "--work"): p.add_argument(a, required=True)
    p.add_argument("--settings", default="")
    p.add_argument("--do", choices=WAYS, default="all"); p.add_argument("--outline-channel", type=int, default=0); p.add_argument("--minutes", type=float, default=0); p.add_argument("--copy", action="store_true"); p.add_argument("--install", action="store_true"); p.add_argument("--visible", action="store_true")
    for q in ("--channels", "--planes", "--frames", "--cells"): p.add_argument(q, default="")
    p.add_argument("--each-frame", action="store_true"); p.add_argument("--pages", default=""); p.add_argument("--brief", default="", help=argparse.SUPPRESS)  # make_brief.py's plan of pictures
    a = p.parse_args(); looking = a.do in ("look", "prepare"); parts = [a.channels, a.planes, a.frames]
    if (any(parts) or a.each_frame or a.pages) and a.do != "prepare": p.error("--channels, --planes, --frames, --pages and --each-frame go with --do prepare")
    said = [re.fullmatch(r"\s*(\d*)\s*(channel|slice|frame)s?\s*", q) for q in a.pages.split(",")] if a.pages else []
    if said and (None in said or len({m.group(2) for m in said}) < len(said) or sum(not m.group(1) for m in said) > 1 or any(m.group(1) and int(m.group(1)) < 1 for m in said)): p.error("--pages takes channels, slices or frames, or several of them with the one that changes fastest first, each with its number except one: \"2 channels, slices\"")
    if any(parts) and a.each_frame: p.error("--each-frame takes series apart, and --channels, --planes and --frames put files together. Run one, then the other on the new copy")
    if a.cells and a.do != "pictures": p.error("--cells goes with --do pictures")
    if any(not re.fullmatch(r"\s*[^/]+/.+/\d+\s*", q) for q in a.cells.split(";") if a.cells): p.error("--cells names a cell as condition/image/number, by the first three columns of a results table, such as Drug/image 1/3")
    if any(q and re.compile(q).groups != 1 for q in parts): p.error("each of --channels, --planes and --frames needs one pair of round brackets, around what counts, as in _w(\\d)")
    a.minutes = a.minutes or (240 if a.visible else 30)
    if not a.settings: a.settings = os.path.join(a.work, "no settings") if looking else p.error("--settings is needed, except with --do look and --do prepare")
    sl = lambda q: os.path.abspath(q).replace("\\", "/").rstrip("/") + "/"
    fiji, exp, frm, work = sl(a.fiji), sl(a.experiment), sl(a.settings), sl(a.work); root = fiji + "plugins/FluoroMAP/"
    if not os.path.isfile(root + "0 Main menu/FluoroMAP Main Menu.js"): sys.exit("FluoroMAP is not installed in " + fiji)
    if any("'" in x or "|" in x for x in (fiji, exp, frm, work)): sys.exit("A folder name holds ' or |, which this runner cannot pass on")
    if frm.startswith(exp + "_") and a.do != "pictures": sys.exit("Keep the settings folder outside the experiment's results folder")
    if work.startswith(exp): sys.exit("Keep the work folder outside the experiment")
    mark = work + "Made by run_fluoromap.txt"; mine = ("home", "tmp", "images", "outlines", "windows", os.path.basename(exp[:-1]))  # what a run clears before it starts, so never in a folder that is somebody's own
    if not os.path.isfile(mark) and [x for x in (os.listdir(work) if os.path.isdir(work) else []) if not frm.startswith(work + x + "/")]: sys.exit("The work folder holds other things, and a run clears the folders it makes there. Give --work a new or an empty folder: " + work)
    if any(frm.startswith(work + d + "/") for d in mine): sys.exit("Keep the settings folder out of the folders a run makes in the work folder")
    unsorted = {}; bad, notes = ([], []) if looking or a.brief else check_settings.check(frm, fiji, a.do != "segment")
    if a.do in ("look", "all", "segment"):  # before anything is copied or opened: do the images lie where FluoroMAP looks?
        inside = not looking and dict(check_settings.pairs(frm + "Repeat analysis settings/Segmentation settings.txt")).get("SetupSeries") == "On" if not bad else False; real = set(sort_images.measured(sort_images.scan(exp)[0])); use = [p for p in sort_images.taken(exp, inside) if p in real]; lines = [l for l in sort_images.check(exp, inside, quick=True)[0] if l.startswith("PROBLEM")]
        many = looking and any(sort_images.ending(q) in sort_images.MANY for q in os.listdir(exp))
        if not use and not looking: print("\n".join(lines)); sys.exit("FluoroMAP would find no image here. Run scripts/sort_images.py --images on this folder: it says what is wrong and lays the images out anew")
        if lines: print("\n".join(lines))
        if not use and not many:  # not sorted yet, and the person may have to see the images to say what they are
            for p in sorted(real, key=sort_images.natural): unsorted.setdefault(p.rpartition("/")[0], []).append(p)
            if not unsorted: sys.exit("There is no image to look at")
    if bad: print("\n".join("PROBLEM  " + b for b in bad)); sys.exit("Nothing was run. Correct the settings first.")
    for x in notes: print("note     " + x + (". Without --visible the run stops there" if x.startswith("a person has to") and not a.visible and a.do in ("all", "segment") else ""))
    exe = next((e for e in ("fiji-windows-x64.exe", "ImageJ-win64.exe", "fiji-linux-x64", "ImageJ-linux64", "fiji-macos", "Contents/MacOS/fiji-macos", "Contents/MacOS/ImageJ-macosx", "fiji") if os.path.isfile(fiji + e)), None)
    if exe is None: sys.exit("No Fiji program found in " + fiji)
    if os.name == "nt" and not fiji.isascii(): sys.exit("Fiji itself can't start from a folder with these letters in its path: " + fiji + "\nIt has to stand in one with only plain English letters in its whole path, such as C:/Fiji. Ask the person before you move or copy it")
    n = (lambda q: q.replace("/", "\\")) if os.name == "nt" else (lambda q: q)
    os.makedirs(work, exist_ok=True); came = [l for l in (open(mark, encoding="utf-8").read().splitlines() if os.path.isfile(mark) and exp.startswith(work) else []) if l.startswith(COPIED)]
    open(mark, "w", encoding="utf-8").write("\n".join(["run_fluoromap.py works in this folder, and clears what it made here when it runs again."] + came) + "\n")
    own = plain(n(work))
    if a.copy and not looking:  # measuring needs the saved outlines, so they go along
        if exp.startswith(work): sys.exit("--copy: this experiment is already in the work folder")
        to = work + os.path.basename(exp[:-1]) + "/"; top = os.path.abspath(exp); shutil.rmtree(to, ignore_errors=True)
        leave = lambda d, names: [] if a.do in ("measure", "pictures") else [n for n in names if (n.startswith("_FluoroMAP Results") if os.path.abspath(d) == top else n == "Temp")]
        size = weigh(exp, leave, work); shutil.copytree(exp, to, ignore=leave); open(mark, "a", encoding="utf-8").write(COPIED + exp + "\n"); exp = to; print("copy     %s (%s)" % (exp, size))
    choice = frm + "Manifests/Flat field choice.txt"
    if a.do in ("all", "segment", "measure") and not os.path.isfile(choice):
        os.makedirs(os.path.dirname(choice), exist_ok=True); open(choice, "w", encoding="utf-8").write("\n  Flat-field correction: none (not asked for)\n"); print("note     flat-field correction: none, since the settings do not say")
    if a.do in ("all", "segment"):
        old = glob.glob(glob.escape(exp) + "_FluoroMAP Results*")
        if old: print("note     " + os.path.basename(old[0]) + " is already there. FluoroMAP replaces its selections")
    seg = {} if looking else dict(check_settings.pairs(frm + "Repeat analysis settings/Segmentation settings.txt")); ch = a.outline_channel or int(seg.get("CellMaskChannel", "1") or 1); nuc = next((int(k[14:]) for k, v in seg.items() if k.startswith("ChannelContent") and v == "Nucleus"), int(seg.get("SplitNucChannel", "0") or 0))
    [shutil.rmtree(work + d, ignore_errors=True) for d in ["home", "tmp"] + (["images"] if looking else ["outlines", "windows"])]  # a stopped run leaves a note in tmp, and FluoroMAP would ask whether to go on with it
    for d in ("home/.imagej", "tmp"): os.makedirs(work + d, exist_ok=True)
    log = work + "log.txt"
    if os.path.exists(log): os.remove(log)
    open(work + "tmp/start.ijm", "w", encoding="ascii", newline="\n").write(START)
    if unsorted: open(work + "tmp/look.txt", "w", encoding="utf-8", newline="\n").write("".join("\t".join([d.replace("/", " - ") or os.path.basename(exp[:-1])] + v) + "\n" for d, v in unsorted.items()))
    if a.do == "prepare":
        shutil.rmtree(work + os.path.basename(exp[:-1]), ignore_errors=True); weigh(exp, lambda d, names: [n for n in names if n[0] in "_."], work); seen = sort_images.scan(exp)[0]; real = set(sort_images.measured(seen)); aside = [p for p in seen if p not in real]; plan, bad, got = joins(exp, parts, set(aside)) if any(parts) else ([], [], [])
        for w, v in zip(("channel", "plane", "frame"), got):
            if v != [""]: print("joining  %d %ss: %s" % (len(v), w, ", ".join("%s %d = %s" % (w, i + 1, x) for i, x in enumerate(v[:12])) + (", ..." if len(v) > 12 else "")))
        if any(parts) and not plan and not bad: sys.exit("No file name holds these parts: " + ", ".join(q for q in parts if q))
        for b in bad[:20]: print("PROBLEM  " + b)
        if aside: print(sort_images.set_aside(aside)); plan.append("\t".join(["", "0", "0", "0"] + aside))  # in the plan and in no image, so the driver passes them by
        open(work + "tmp/plan.txt", "w", encoding="utf-8", newline="\n").write("\n".join(plan) + "\n")
    os.environ["FLUOROMAP_RUN"] = "|".join([HERE.replace("\\", "/") + "/driver.js", work, root, exp, frm, WAYS[a.do], str(a.minutes), str(ch), str(nuc), "1" if a.install else "0", "1" if a.visible else "0", os.path.join(os.path.expanduser("~"), ".local", "share", "appose"), a.cells, "1" if a.each_frame else "0", os.path.abspath(a.brief).replace("\\", "/") if a.brief else "", a.pages])
    cmd = [n(fiji + exe), "-Dimagej.updater.disableAutocheck=true", "-Duser.home=" + own + "home", "-Djava.io.tmpdir=" + own + "tmp", "-Dsun.java2d.d3d=false", "--heap=4g", "-macro", own.replace("\\", "/") + "tmp/start.ijm"]
    if os.name == "nt" and not a.visible: pid, alive, close = start_hidden(cmd, n(fiji))
    else:
        if sys.platform.startswith("linux") and not a.visible and shutil.which("xvfb-run"): cmd = ["xvfb-run", "-a"] + cmd
        q = subprocess.Popen(cmd, cwd=fiji); pid, alive, close = q.pid, lambda: q.poll() is None, lambda: None
    t0 = time.time(); seen = 0; end = ""
    try:
        while alive() and not end and time.time() - t0 < a.minutes * 60 + 120:
            time.sleep(0.5)
            if not os.path.exists(log):
                if time.time() - t0 > 120: end = "END failed: FluoroMAP's menu never opened"
                continue
            L = open(log, encoding="utf-8", errors="replace").read().split("\n")[:-1]
            for l in L[seen:]:
                if not l.startswith("REPORT"): print(l if l.startswith("ASK") else l[:600], flush=True)
                if l.startswith("END"): end = l
            seen = len(L)
    finally:
        if alive(): (subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True) if os.name == "nt" else os.kill(pid, 15))
        close()
    if not end: print("END failed: Fiji closed or ran out of time before FluoroMAP finished")
    said = open(log, encoding="utf-8", errors="replace").read() if os.path.exists(log) else ""; r = glob.glob(glob.escape(exp) + "_FluoroMAP Results*")
    told = re.findall(r"(?m)^REPORT (.*)", said)  # FluoroMAP's own report: what each step left out, and why
    if told:
        lines = told[-1].split(" / "); open(work + "report.txt", "w", encoding="utf-8").write("\n".join(lines) + "\n"); at = lines.index("Messages from each step") + 1 if "Messages from each step" in lines else len(lines)
        say = [l for i, l in enumerate(lines) if i >= at and l.strip() and not re.match(r"(Measurement|Program) complete$|(FRAP|FDAP)$|Written to |Also written: |Saved in |Metadata not compared: the first analysis's", l) and l not in lines[at:i]]  # each thing once
        for l in say[:60]: print("said     " + l[:300])
        if len(say) > 60: print("said     ... the rest is in " + work + "report.txt")
    for w in re.findall(r"(?m)^WINDOW Image exclusion:.*", said):  # a decision only the person can make, and the line that stores it
        need = ["Exclusion.%s%s=keep" % ({"zero": "zero", "saturated": "sat"}[k], n) for n, k in re.findall(r"Channel (\d+) (?:at )?(zero|saturated)", w)]
        print("decide   Some images are clipped in the channels above. Keep them, or leave them out? Ask the person, then add to Segmentation settings.txt (=exclude leaves them out): " + ", ".join(dict.fromkeys(need)) if need else "decide   Some images were acquired differently from the others. Show the person the words above")
    if a.do in ("all", "segment") and r:  # images that were left out, and a typed size that did not reach every image
        for f in sorted(glob.glob(glob.escape(r[0]) + "/_FluoroMAP Documentation/Diagnostics/Skipped images - *.csv")): [print("skipped  " + l[:300]) for l in open(f, encoding="utf-8", errors="replace").read().splitlines()[1:21] if l.strip()]
        rec = glob.glob(glob.escape(r[0]) + "/_FluoroMAP Documentation/Records/Conversion record.txt")
        for l, n, of in re.findall(r"(?m)^(.*set by hand, applied to (\d+) of (\d+) .*)$", open(rec[0], encoding="utf-8", errors="replace").read() if rec else ""):
            if n != of: print("PROBLEM  " + l + ". " + unlike(exp, os.path.abspath(a.experiment).replace("\\", "/") + "/", l, seg))
    if a.do in ("all", "segment") and r and "\nSTEP Segmentation: done" in said and seg.get("SplitMethod", "").startswith("Cellpose"):  # Cellpose goes wrong quietly when it is told the wrong size
        rec = glob.glob(glob.escape(r[0]) + "/_Segmentation record.txt"); told = re.search(r"Object size: ([\d.]+) px", open(rec[0], encoding="utf-8", errors="replace").read()) if rec else None; got = re.search(r"(?m)^SIZE .* (\d+) px", said)
        told = told.group(1) if told else seg.get("CellposeMeasured", "0") or "0"  # the record names a size only when the settings say how it was measured
        if float(told) > 0: print("width    Cellpose was given cells %s px wide%s" % (told, ", and the middle outline is %s px wide" % got.group(1) if got else ", and outlined none that passed the size cutoff"))
        sam = seg.get("CellposeModel", "sam") == "sam"; is_ = float(got.group(1)) if got else 0; small = sam and max(float(told), is_) <= 90; tight = sam and 0 < float(told) <= 90 < is_  # told 90 px or less, sam takes the image as it is, and draws larger cells tightly around the nucleus or not at all
        if float(told) > 0 and not got: print("PROBLEM  Cellpose outlined nothing. The width may be wrong, or CellMaskChannel may not show whole cells. A whole worm, embryo, organoid or sheet of cells needs a threshold: see Other things to outline in references/settings-files.md")
        if float(told) > 0 and got and (tight or not small and not 1 / 1.6 < is_ / float(told) < 1.6):
            w = round(is_ * (1.2 if is_ > float(told) else 1))  # outlines that are cut up or too tight are narrower than the cells
            print("PROBLEM  " + ("The cells are wider than 90 px and Cellpose was told less. It then draws some of them close around the nucleus, and misses others" if tight else "Those widths do not fit each other, so cells are missed or cut up") + ". Measure whole cells in the images again. If you can't tell, try CellposeMeasured=%d and CellposeDiameter=%d. Then run again" % (w, w if not sam else round(w / 2) if w > 90 else 0))
    if r and a.do in ("all", "measure"):
        new = lambda q: [f.replace("\\", "/") for f in sorted(glob.glob(glob.escape(r[0]) + q)) if os.path.getmtime(f) >= t0 - 2]
        for f in [f for k in ("Results", "Objects", "Traces", "Tracks", "Events") for f in new("/_Measurement - */*%s.csv" % k)]: print("results  " + f)
        for d in sorted({os.path.dirname(f) for k in ("CellProfiler", "*Colocalization") for f in new("/*/%s Images/*.tif" % k)}): print("results  " + d + "/")
        for d in sorted({os.path.dirname(f) for f in new("/_Measurement - */Diagnostics/*/*.*")}): print("look at  " + d + "/")
    if a.do == "prepare" and end.startswith("END finished"):  # joined and cut up files may still have to be sorted into conditions
        new = work + os.path.basename(exp[:-1]); sort_images.note(new, [(q[0], [exp + f for f in q[1:]]) for q in (l.split("\t") for l in open(work + "tmp/made.txt", encoding="utf-8").read().splitlines())]); lines, fits = sort_images.check(new, quick=True); whole = [f for f in os.listdir(exp) if os.path.isfile(exp + f) and os.path.isdir(os.path.join(new, sort_images.stem(f)))]
        if whole: lines = [l for l in lines if not l.startswith("ASK      whether these are the conditions")] + ["ASK      which condition each of these images belongs to, unless they are all one. The folders only have the name of the file they came from: " + ", ".join(whole[:8])]
        print("\n".join(lines)); print("FITS     from here on give this folder as --experiment: " + new + "/" if fits else "DOES NOT FIT yet. Sort these images into conditions with scripts/sort_images.py --images \"" + new + "\"")
    if looking and os.path.isdir(work + "images"): print("images   " + work + "images/")
    if unsorted: print("DOES NOT FIT yet. These were the images as they lie now. Sort them into a folder for each condition with scripts/sort_images.py, and look again")
    if not looking and not a.brief and os.path.isdir(work + "outlines"): print("outlines " + work + "outlines/")
    if os.path.isdir(work + "windows"): print("look at  " + work + "windows/")
    if a.do in ("all", "measure") and r: bars(r[0], frm)
    if end.startswith("END finished") and not a.brief and not unsorted:
        only = masks_only(frm) if not looking else False
        print({"look": "next     ask the person all of it at once: every ASK line, and the questions of step 3 in SKILL.md. Open the pictures only when the images may leave the computer",
               "segment": "next     look at every picture in outlines/ (step 7). When they are right, settle what is found inside the cells with MasksOnly=1 (step 8)",
               "measure": "next     look at what was found, in every condition (step 8). When it is right, show the person outlines/To approve and the outlines, and wait for their yes before you measure (step 9)" if only else NEXT,
               "all": NEXT}.get(a.do, "") or "", end="\n" if a.do in ("look", "segment", "measure", "all") else "")
    sys.exit(0 if end.startswith("END finished") else 1)
if __name__ == "__main__": main()
