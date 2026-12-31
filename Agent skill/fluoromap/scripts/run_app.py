# Copyright (C) 2026 University of Rochester
# Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
"""Run one of FluoroMAP's two analysis apps, with nobody at the browser.

  python run_app.py --fiji <Fiji folder> --app measurement|replicates --files <csv> [<csv> ...] --work <folder>
                    [--settings <settings.json> ...] [--ways] [--minutes 10] [--browser <program>]

--app       measurement   Measurement processing: one experiment's results become a figure and a summary
            replicates    Multi-replicate analysis: several experiments are compared, with statistics
--files     measurement   the results files of one experiment, "_<Name> Results.csv", one or several
            replicates    one "Replicate Data (<date>).csv" for each experiment, replicate 1 first
--settings  what to do with them. Leave it out the first time: the app then only loads the files, this prints
            what it found, and "Settings to edit.json" is written to the work folder. Several settings files
            are run one after another, each into a folder of its own
--ways      draws each settings file several ways, such as the groups apart and side by side, bars and violins, and
            puts them on one sheet, lettered, for the person to choose from. For measurement only
--work      a folder for the results
--browser   the Chrome, Edge or Chromium to use, when none is found by itself

It serves the apps FluoroMAP installed, from this computer to this computer only, and opens them in a browser
without a window. The page can reach nothing else, so the data stay here.
Prints what the app said and ends with exit code 0 only when every settings file gave its results.
"""
import argparse, base64, csv, html, io, json, os, re, secrets, shutil, struct, subprocess, sys, tempfile, threading, time, zipfile, zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True
import leave_out, sort_images
for o in (sys.stdout, sys.stderr): o.reconfigure(encoding="utf-8", errors="replace")  # names may hold letters Windows does not print by itself
APPS = {"measurement": ("measurement-processing", "Measurement processing", "fluoromap_version"),
        "replicates": ("multi-replicate", "Multi-replicate analysis", "fluoromap_replicates_version")}
TYPES = {"html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "mjs": "text/javascript; charset=utf-8",
         "cjs": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "json": "application/json", "wasm": "application/wasm",
         "svg": "image/svg+xml", "png": "image/png", "woff2": "font/woff2", "txt": "text/plain; charset=utf-8"}
BROWSERS = {
    "nt": [r"%s\Google\Chrome\Application\chrome.exe", r"%s\Microsoft\Edge\Application\msedge.exe", r"%s\Chromium\Application\chrome.exe"],
    "darwin": ["%s/Google Chrome.app/Contents/MacOS/Google Chrome", "%s/Microsoft Edge.app/Contents/MacOS/Microsoft Edge", "%s/Chromium.app/Contents/MacOS/Chromium"],
    "linux": ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "microsoft-edge", "microsoft-edge-stable"]}


def find_browser():
    if os.name == "nt":
        roots = [os.environ.get(k) for k in ("ProgramFiles", "ProgramFiles(x86)", "LocalAppData")]
        tries = [b % r for b in BROWSERS["nt"] for r in roots if r]
    elif sys.platform == "darwin":
        tries = [b % r for b in BROWSERS["darwin"] for r in ("/Applications", os.path.expanduser("~/Applications"))]
    else:
        tries = [shutil.which(b) or "" for b in BROWSERS["linux"]]
    return next((t for t in tries if os.path.isfile(t)), None)


RESULT = re.compile(r"Plot( - \w+)?\.\w+|Summary\.csv|Replicate Data \(.*\)\.csv|Replicate means\.csv|Test results\.csv|Outliers\.csv|Settings\.json|Source data(\.csv)?")
PLAIN = str.maketrans({"\u2713": "ok,", "\u2717": "NOT OK,", "\u26a0": "!", "\u00b7": "-", "\u00d7": "x", "\u2212": "-", "\u2013": "-", "\u2018": "'", "\u2019": "'", "\u201c": '"', "\u201d": '"'})


def tell(text):
    """Print in the characters any console has"""
    code = sys.stdout.encoding or "ascii"
    print(text.translate(PLAIN).encode(code, "replace").decode(code), flush=True)


def serve(bundle, token, job, state):
    """The installed apps and this job's files, on 127.0.0.1 only"""
    root = os.path.realpath(bundle)

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *a): pass

        def send(self, code, body=b"", kind="text/plain; charset=utf-8"):
            self.send_response(code)
            self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body))); self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            if self.command != "HEAD": self.wfile.write(body)

        def ours(self):
            return self.headers.get("Host") == "127.0.0.1:%d" % self.server.server_port

        def do_GET(self):
            path = self.path.split("?")[0].split("#")[0]
            if not self.ours(): return self.send(403)
            if path.startswith("/" + token + "/"):
                name = path[len(token) + 2:]
                if name == "page.html": return self.send(200, open(os.path.join(HERE, "app_page.html"), "rb").read(), TYPES["html"])
                if name == "job.json": return self.send(200, json.dumps(job["page"]).encode("utf-8"), TYPES["json"])
                m = re.fullmatch(r"(file|settings)/(\d+)", name)
                if m and m.group(1) == "file" and int(m.group(2)) < len(job["file"]): return self.send(200, job["file"][int(m.group(2))], "application/octet-stream")
                if m and state["found"] and int(m.group(2)) < len(job["settings"]):  # a part left out would keep what the settings file before it said
                    return self.send(200, json.dumps(complete(job["page"]["app"], {**job["template"](state["found"]), **job["settings"][int(m.group(2))]}), ensure_ascii=False).encode("utf-8"), TYPES["json"])
                return self.send(404)
            from urllib.parse import unquote
            f = os.path.realpath(os.path.join(root, *unquote(path).split("/")))
            if f != root and not f.startswith(root + os.sep): return self.send(404)
            if os.path.isdir(f):
                if not path.endswith("/"):
                    self.send_response(301); self.send_header("Location", path + "/"); self.send_header("Content-Length", "0"); return self.end_headers()
                f = os.path.join(f, "index.html")
            if not os.path.isfile(f): return self.send(404)
            self.send(200, open(f, "rb").read(), TYPES.get(f.rsplit(".", 1)[-1].lower(), "application/octet-stream"))

        do_HEAD = do_GET

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length") or 0)); path = self.path
            if not self.ours() or not path.startswith("/" + token + "/"): return self.send(403)
            name = path[len(token) + 2:]
            if name == "say": state["said"].append(body.decode("utf-8", "replace")); state["at"] = time.time()
            elif name.startswith("zip/"): state["zip"][int(name[4:])] = body
            elif name == "found": state["found"] = json.loads(body)
            elif name == "done": state["done"] = True
            self.send(200)

    class Server(ThreadingHTTPServer):
        daemon_threads = True

        def handle_error(self, *a): pass  # a browser drops connections as it likes

    server = Server(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def same(a, b):
    """A value asked for against the value the app wrote back: 300 and "300" are the same"""
    if isinstance(a, bool) or isinstance(b, bool): return a is b
    if isinstance(a, list) or isinstance(b, list):
        a, b = (x if isinstance(x, list) else [x] for x in (a, b))
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    try: return abs(float(a) - float(b)) < 1e-9
    except (TypeError, ValueError): return str(a if a is not None else "") == str(b if b is not None else "")


def differences(asked, used, at=""):
    """Every setting asked for that the app did not take, in words"""
    out = []
    for k, v in asked.items():
        here = at + k
        if here in ("data_fingerprint", "exported_at", "sources", "csv_source", "outlier_test.applied_to", "outlier_test.within") or k.endswith("_version"): continue
        if here == "statistics.ref_level" and not v: continue  # blank is the first one
        if not isinstance(used, dict) or k not in used:
            if v in ({}, [], "", None): continue
            if at.startswith("replicates.") and v in (True, k.split("___")[-1]): continue  # a name kept as it is
            out.append("%s is not something the app knows, so it was not used" % here); continue
        if k.endswith("_order") and isinstance(used[k], list): used = dict(used, **{k: [x for x in used[k] if x in v]})  # the app adds the names left out, at the end
        if isinstance(v, dict): out += differences(v, used[k], here + ".")
        elif isinstance(v, list) and v and isinstance(v[0], dict):
            if len(v) != len(used[k] or []): out.append("%s has %d entries and the app used %d" % (here, len(v), len(used[k] or [])))
            else:
                for i, (x, y) in enumerate(zip(v, used[k])): out += differences(x, y, "%s[%d]." % (here, i))
        elif not same(v, used[k]): out.append("%s was asked to be %s and the app used %s" % (here, json.dumps(v, ensure_ascii=False), json.dumps(used[k], ensure_ascii=False)))
    return out


def complete(app, s):
    """The app drops an order that doesn't name every condition or group, so the names left out of it go to its end"""
    r, g = s.get("replicates") or {}, s.get("groups") or {}
    names = [v.get("display_name") or k for k, v in (s.get("conditions") or {}).items()] if app == "measurement" else list((r.get("condition_renames") or {}).values())
    groups = list((g.get("names") or {}).values())[:int(g.get("count") or 1)] if app == "measurement" else list((r.get("group_renames") or {}).values())
    for k, every in (("condition_order", names), ("group_order", groups)):
        if isinstance(s.get(k), list) and s[k] and every: s = dict(s, **{k: list(dict.fromkeys(s[k] + every))})
    return s


def disorder(asked, folder):
    """The groups whose conditions the app put in another order than asked, by its Summary"""
    f, order = os.path.join(folder, "Summary.csv"), asked.get("condition_order"); by = {}
    if not isinstance(order, list) or not os.path.isfile(f): return []
    for r in csv.DictReader(open(f, encoding="utf-8-sig", newline="")): by.setdefault(r.get("Group"), []).append(r.get("Condition"))
    return ["%s" % ", ".join(v) for v in by.values() if [c for c in v if c in order] != [c for c in order if c in v]]


def browse(browser, flags, target, done, seconds=90):
    """Let the browser write a file, out of sight and in a profile of its own"""
    profile = tempfile.mkdtemp(prefix="fm")
    q = subprocess.Popen([browser, "--headless=new", "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check", "--disable-extensions", "--disable-sync", "--disable-background-networking", "--disable-component-update", "--host-resolver-rules=MAP * ~NOTFOUND"] + flags + [target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); t0 = time.time(); size = -1
    try:
        while time.time() - t0 < seconds:
            time.sleep(0.4); now = os.path.getsize(done) if os.path.isfile(done) else 0
            if now > 0 and now == size and (q.poll() is not None or time.time() - t0 > 4): return True
            if q.poll() is not None and now == 0 and time.time() - t0 > 20: return False
            size = now
        return False
    finally:
        if q.poll() is None: subprocess.run(["taskkill", "/PID", str(q.pid), "/T", "/F"], capture_output=True) if os.name == "nt" else q.terminate()
        for _ in range(20):
            shutil.rmtree(profile, ignore_errors=True)
            if not os.path.exists(profile): break
            time.sleep(0.25)


def trim(png):
    """Cut the blank end off a screenshot, whose rows all repeat the last one"""
    d = open(png, "rb").read(); at, parts = 8, []
    while at < len(d): n = struct.unpack(">I", d[at:at + 4])[0]; parts.append((d[at + 4:at + 8], d[at + 8:at + 8 + n])); at += 12 + n
    wide, high, bits, kind = struct.unpack(">IIBB", parts[0][1][:10]); step = 1 + wide * bits // 8 * {0: 1, 2: 3, 6: 4}.get(kind, 0); raw = zlib.decompress(b"".join(b for k, b in parts if k == b"IDAT"))
    if step == 1 or len(raw) != step * high: return
    end = raw[-step:]; keep = high
    while keep > 1 and raw[(keep - 1) * step:keep * step] == end: keep -= 1
    keep = min(high, keep + 30); out = d[:8]
    for k, b in [(b"IHDR", struct.pack(">II", wide, keep) + parts[0][1][8:]), (b"IDAT", zlib.compress(raw[:keep * step])), (b"IEND", b"")]: out += struct.pack(">I", len(b)) + k + b + struct.pack(">I", zlib.crc32(k + b) & 0xffffffff)
    open(png, "wb").write(out)


def ways(s, cells, one):
    """The same numbers drawn several ways: what each one is good for, and its settings. cells: how many a condition has, one: what they are"""
    p, many = s.get("plot") or {}, max(cells or [0]) > 150; few = min(cells or [0]) < 5; g = s.get("groups") or {}; names = g.get("names") or {}; conds = s.get("conditions") or {}; dots = {} if few or not many else {"plot_dots": False}
    if not many: dots = {"plot_dots": True}
    line = p.get("plot_errorbars", True); bars = "Bars: the mean and its standard error." if line else "Bars: the mean."
    way = lambda words, **q: (words, dict(s, plot=dict(p, **{"plot_tool": "comparison", "include_violin": False, **dots, **q}))); point = " Each dot is one %s." % one if dots["plot_dots"] else ""
    box = lambda **q: way(("As A, with boxes: " if q else "Boxes: ") + "the middle half of the values, and the median." + point, plot_type="box", **q); violin = lambda **q: way(("As A, with violins: " if q else "Violins: ") + "wide where many values lie" + (", with the mean." if line else "."), plot_type="violin", **{**q, "plot_dots": False})
    if int(g.get("count") or 1) < 2: return [way(bars + point, plot_type="bar")] + ([] if few else [box()]) + ([violin()] if min(cells or [0]) >= 30 else [])
    out = [way("Each group by itself, to compare the conditions inside it." + point, plot_type="bar", plot_order_mode="separated"), way("The groups side by side, to compare them under each condition." + point, plot_type="bar", plot_order_mode="conditions")]
    if not few: out.append((violin if many else box)(plot_order_mode="separated"))
    if not any(m.get("within") in ("Conditions", "Groups") for m in s.get("math_operations") or []):  # a fold of each group's own control needs the groups
        full = {c: (str(names.get(str(q.get("group")), "")) + " " + (q.get("display_name") or c)).strip() for c, q in conds.items()}; order = lambda k, v: k.index(v) if v in k else len(k); first = s.get("group_order") if isinstance(s.get("group_order"), list) else list(names.values())
        row = sorted(conds, key=lambda c: (order(first, str(names.get(str(conds[c].get("group")), ""))), order(s.get("condition_order") or [], conds[c].get("display_name") or c))); words, q = way("No groups, every condition by itself." + point, plot_type="bar", plot_order_mode="conditions")
        out.append((words, dict(q, groups={"count": 1, "names": {"1": "Group 1"}}, group_order={}, conditions={c: dict(conds[c], display_name=full[c], group=1) for c in conds}, condition_order=list(dict.fromkeys(full[c] for c in row)))))
    return out


def counted(files):
    """How many cells each condition has, in the first of the files, and what they are"""
    out, what = {}, "selection"
    with open(files[0], encoding="utf-8-sig", errors="replace", newline="") as f:
        for r in csv.DictReader(f): out.setdefault(r.get("Condition"), set()).add((r.get("Image"), r.get("Selection") or r.get("CellNumber"))); what = (r.get("Object") or "selection").lower()
    return {k: len(v) for k, v in out.items()}, "selection" if what == "unknown" else what


def sheet(browser, title, shown, to):
    """The figures beside each other, lettered: shown holds (letter, words, picture, its width in inches)"""
    e = html.escape; wide = max(w for *_, w in shown) * 96; cols = 1 if wide > 620 else 2; high = []
    for *_, f, w in shown: d = open(f, "rb").read(26); x, y = struct.unpack(">II", d[16:24]); high.append(w * 96 * y / x)
    body = "".join('<div><p><b>%s</b> %s</p><img src="data:image/png;base64,%s" style="width:%dpx"></div>' % (l, e(words), base64.b64encode(open(f, "rb").read()).decode("ascii"), w * 96) for l, words, f, w in shown)
    page = '<!DOCTYPE html><meta charset="utf-8"><style>body{font:13px/1.4 "Segoe UI","Helvetica Neue",Arial,sans-serif;color:#1a1a1a;background:#fff;margin:18px 22px}h1{font-size:17px;margin:0 0 2px}.g{display:grid;grid-template-columns:repeat(%d,%dpx);gap:20px 34px;margin-top:14px;align-items:end}.g p{margin:0 0 6px}b{font-size:18px;margin-right:6px}img{display:block;border:1px solid #ddd}</style><h1>%s</h1>%s<div class="g">%s</div>' % (cols, wide + 2, e(title), "The same numbers, drawn %d ways" % len(shown) if len(shown) > 1 else "Too few values for boxes or violins", body)
    d = tempfile.mkdtemp(prefix="fm"); f = os.path.join(d, "ways.html"); open(f, "w", encoding="utf-8").write(page); rows = -(-len(shown) // cols)
    try:
        if os.path.isfile(to): os.remove(to)
        ok = browse(browser, ["--hide-scrollbars", "--force-device-scale-factor=2", "--window-size=%d,%d" % (cols * (wide + 2) + 34 * (cols - 1) + 60, sum(sorted(high)[-rows:]) + 90 * rows + 90), "--screenshot=" + to], "file:///" + f.replace("\\", "/").lstrip("/").replace(" ", "%20"), to)
        if ok: trim(to)
        return ok
    finally: shutil.rmtree(d, ignore_errors=True)


def template(app, found, files, two=None):
    """A settings file that changes nothing, for the names the app found. two: the group and the condition in each name"""
    conds, export = found["conditions"], {"width": 5.5, "height": 4, "dpi": "300", "format": "png"}
    if app == "measurement":
        text, size = {"plot_title_size": 9, "y_font_size": 8, "y_axis_text_size": 7, "x_font_size": 7, "group_font_size": 7, "n_font_size": 6}, dict(export, width=3.5 if len(conds) < 5 else 5.5 if len(conds) < 9 else 7.2, height=2.8 if len(conds) < 5 else 3.4)
        one, other = (list(dict.fromkeys(two[c][i] for c in conds)) for i in (0, 1)) if two else ([], [])
        if two: return dict(template(app, found, files), groups={"count": len(one), "names": {str(i + 1): g for i, g in enumerate(one)}}, group_order=one, conditions={c: {"display_name": two[c][1], "group": one.index(two[c][0]) + 1, "plot_include": True} for c in conds}, condition_order=other)
        return {"fluoromap_version": "1.0", "experiment_title": "", "experiment_date": "", "sources": [{"label": l} for l in found["labels"]],
                "selected_measurement": (found["measurements"] or [""])[0], "measurement_renames": [],
                "groups": {"count": 1, "names": {"1": "Group 1"}},
                "conditions": {c: {"display_name": c, "group": 1, "plot_include": True} for c in conds}, "condition_order": conds,
                "outlier_test": {"fence": "disabled"}, "math_operations": [],
                "plot": {"plot_tool": "comparison", "plot_type": "bar", "plot_order_mode": "separated" if two else "conditions", "y_axis_title": (found["measurements"] or [""])[0], "plot_units": "", "plot_dots": False, **text}, "export": size}
    names = [("%d___%s" % (i + 1, c), c) for i, f in enumerate(files) for c in f["conditions"]]; groups = [("%d___%s" % (i + 1, g), g) for i, f in enumerate(files) for g in f["groups"]]
    return {"fluoromap_replicates_version": "1.0", "experiment_title": "", "condition_order": conds, "group_order": found["groups"],
            "replicates": {"condition_renames": dict(names), "group_renames": dict(groups), "condition_include": {k: True for k, _ in names}, "group_include": {k: True for k, _ in groups}},
            "outlier_test": {"fence": "disabled"},
            "statistics": {"compare": "none", "ref_mode": "pairwise", "ref_level": "", "paired": "yes", "normality": "yes", "correction": "none", "test": "paired_t"},
            "plot": {"plot_type": "superplot", "y_axis_title": files[0]["value"], "units": "", "n_descriptor": "replicates"}, "brackets": {"show": True, "label": "stars"}, "export": export}


def read_replicate(path):
    """What one Replicate Data file holds, for the settings to edit"""
    rows = list(csv.DictReader(io.StringIO(open(path, encoding="utf-8-sig", errors="replace").read())))
    known = ("Group", "Condition", "Experiment_Date", "Replicate", "Image", "CellNumber", "Outlier_Test", "Object")
    seen = lambda k: list(dict.fromkeys(r.get(k) or "" for r in rows))
    return {"conditions": seen("Condition"), "groups": seen("Group"), "value": next((k for k in (rows[0] if rows else {}) if k and k not in known), "Mean")}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--fiji", required=True); p.add_argument("--app", choices=APPS, required=True); p.add_argument("--files", nargs="+", required=True)
    p.add_argument("--settings", nargs="*", default=[]); p.add_argument("--ways", action="store_true"); p.add_argument("--work", required=True); p.add_argument("--minutes", type=float, default=10); p.add_argument("--browser", default="")
    a = p.parse_args(); folder, title, version = APPS[a.app]
    bundle = os.path.join(os.path.abspath(a.fiji), "lib", "FluoroMAP", "Apps")
    if not os.path.isfile(os.path.join(bundle, folder, "index.html")): sys.exit("The analysis apps are not installed in " + bundle)
    browser = a.browser or find_browser()
    if not browser: sys.exit("No Chrome, Edge or Chromium was found. Name one with --browser, or let the person open %s from FluoroMAP's menu" % title)
    for f in a.files + a.settings:
        if not os.path.isfile(f): sys.exit("There is no file " + f)
    for f in a.files:
        if leave_out.whole(f) and not leave_out.current(f): sys.exit("PROBLEM  %s was not made from the results that are beside it now. Run scripts/leave_out.py on them again" % f)
    asked = []
    for f in a.settings:
        try: s = json.load(open(f, encoding="utf-8-sig"))
        except ValueError as e: sys.exit("PROBLEM  %s is not readable JSON: %s" % (f, e))
        if version not in s: sys.exit('PROBLEM  %s is not a settings file of %s: it needs "%s": "1.0"' % (f, title, version))
        if a.app == "measurement" and not re.fullmatch(r"\d{1,2}[/-]\d{1,2}[/-](\d{4}|\d{2})|\d{4}[/-]\d{1,2}[/-]\d{1,2}", str(s.get("experiment_date") or "").strip()):
            sys.exit('PROBLEM  %s: "experiment_date" must be the day of the experiment, as 12/31/2026 or 2026-12-31. The app gives no results without it' % f)
        asked.append(s)
    for f, s in zip(a.settings, asked):
        q, x = s.get("plot") or {}, s.get("export") or {}; says = str(q.get("y_axis_title") or "") + (" (%s)" % q["plot_units"] if q.get("plot_units") else ""); room = int((float(x.get("height") or 4) * 72 - 4) / (0.525 * float(q.get("y_font_size") or 9)))
        if len(says) > room: print("CHECK     %s: the axis title has %d characters, and a figure %s inches high has room for about %d. Shorten y_axis_title, or it is cut off" % (os.path.basename(f), len(says), x.get("height") or 4, room))
        head = str(s.get("experiment_title") or ""); room = int((float(x.get("width") or 5.5) * 72 - 24) / (0.53 * float(q.get("plot_title_size") or q.get("title_size") or 10)))  # it is centered over the bars, not over the picture
        if len(head) > room: print("CHECK     %s: the title has %d characters, and a figure %s inches wide has room for about %d. Shorten experiment_title, or it is cut off" % (os.path.basename(f), len(head), x.get("width") or 5.5, room))
    work = os.path.abspath(a.work); os.makedirs(work, exist_ok=True); drawn = []
    if a.ways:
        if a.app != "measurement" or not a.settings: sys.exit("--ways draws the settings files of Measurement processing several ways, so it needs --app measurement and --settings")
        (size, one), given, a.settings, asked, before = counted(a.files), a.settings, [], [], asked
        for f, s in zip(given, before):
            if (s.get("plot") or {}).get("plot_tool", "comparison") != "comparison": sys.exit("%s: --ways is for conditions side by side, so plot_tool has to be comparison" % f)
            name = os.path.splitext(os.path.basename(f))[0]; mine = []
            for l, (words, q) in zip("ABCD", ways(s, [size[c] for c, v in (s.get("conditions") or {c: {} for c in size}).items() if c in size and v.get("plot_include", True)], one)):
                to = os.path.join(work, "%s - %s.json" % (name, l)); open(to, "w", encoding="utf-8").write(json.dumps(q, indent=2, ensure_ascii=False) + "\n"); a.settings.append(to); asked.append(q); mine.append((l, words, os.path.join(work, "%s - %s" % (name, l), "Plot.png"), float((q.get("export") or {}).get("width") or 5.5)))
            drawn.append((name, (s.get("plot") or {}).get("y_axis_title") or s.get("selected_measurement") or name, mine))
    outs = [os.path.join(work, os.path.splitext(os.path.basename(f))[0]) for f in a.settings]
    if len(set(outs)) < len(outs): sys.exit("Two settings files have the same name, and each needs a folder of its own")
    for o in outs:  # a run replaces its own earlier results and nothing else
        others = [x for x in (os.listdir(o) if os.path.isdir(o) else []) if not RESULT.fullmatch(x)]
        if others or os.path.isfile(o): sys.exit("%s is already there and holds something else%s. Give --work another folder, or the settings file another name" % (o, ": " + ", ".join(others[:3]) if others else ""))
    token = secrets.token_hex(16); state = {"said": [], "zip": {}, "found": None, "done": False, "at": time.time()}
    names = [os.path.basename(f) for f in a.files]; info = [read_replicate(f) for f in a.files] if a.app == "replicates" else []
    if a.app == "replicates": names = ["Replicate %d - %s" % (i + 1, re.sub(r"^Replicate \d+ - ", "", n)) for i, n in enumerate(names)]  # the app orders them by this
    job = {"page": {"app": a.app, "path": "/" + folder + "/", "files": names, "dates": [s.get("experiment_date") for s in asked]},
           "file": [open(f, "rb").read() for f in a.files], "settings": asked, "template": lambda found: template(a.app, found, info)}
    server = serve(bundle, token, job, state); profile = tempfile.mkdtemp(prefix="fm")
    cmd = [browser, "--headless=new", "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check", "--disable-extensions", "--disable-sync",
           "--disable-background-networking", "--disable-component-update", "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1", "--window-size=1600,1000",
           "http://127.0.0.1:%d/%s/page.html" % (server.server_port, token)]
    q = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); t0 = time.time(); shown = 0; end = ""; left_undone = False
    try:
        while not end:
            time.sleep(0.3); done = state["done"]
            for l in state["said"][shown:]:
                shown += 1
                if len(l) > 3000: l, rest = l[:3000].rsplit(",", 1)[0], l.count(","); l += ", ... %d names in all, listed in Names found.json" % (rest + 1)
                if l.startswith("said") and re.search(r"skipped|not applied|No analysis was run|(is|are) blank", l): l = "PROBLEM  the app said: " + l[4:].strip()
                left_undone = left_undone or l.startswith("PROBLEM"); tell(l)
            if done: end = "finished"
            elif q.poll() is not None: end = "the browser closed before the app finished"
            elif time.time() - t0 > a.minutes * 60: end = "it took longer than %g minutes" % a.minutes
    finally:
        if q.poll() is None: subprocess.run(["taskkill", "/PID", str(q.pid), "/T", "/F"], capture_output=True) if os.name == "nt" else q.terminate()
        server.shutdown()
        for _ in range(20):  # the browser lets go of its folder a moment after it ends
            shutil.rmtree(profile, ignore_errors=True)
            if not os.path.exists(profile): break
            time.sleep(0.25)
    ok = end == "finished" and not left_undone
    if end != "finished": print("END failed: " + end)
    if state["found"]: open(os.path.join(work, "Names found.json"), "w", encoding="utf-8").write(json.dumps(state["found"], indent=1, ensure_ascii=False) + "\n")
    elif end == "finished": sys.exit("END failed: the app could not use these files. What it said above tells why")
    if ok and not a.settings:
        t = os.path.join(work, "Settings to edit.json")
        open(t, "w", encoding="utf-8").write(json.dumps(template(a.app, state["found"], info), indent=2, ensure_ascii=False) + "\n"); print("wrote     " + t); two = sort_images.factors(state["found"]["conditions"]) if a.app == "measurement" else None
        for l in sort_images.crossed(state["found"]["conditions"]) if two else []: tell(l)
        if two: t = os.path.join(work, "Settings to edit - with groups.json"); open(t, "w", encoding="utf-8").write(json.dumps(template(a.app, state["found"], info, two), indent=2, ensure_ascii=False) + "\n"); print("wrote     " + t)
    for i, f in enumerate(a.settings):
        body = state["zip"].get(i)
        if not body or body[:2] != b"PK": print("PROBLEM  %s gave no results" % os.path.basename(f)); ok = False; continue
        shutil.rmtree(outs[i], ignore_errors=True); os.makedirs(outs[i])
        with zipfile.ZipFile(io.BytesIO(body)) as z: z.extractall(outs[i])
        used = json.load(open(os.path.join(outs[i], "Settings.json"), encoding="utf-8"))
        wrong = differences(asked[i], used)
        if a.app == "measurement": wrong += ["condition_order was not used: the figure has " + d for d in disorder(asked[i], outs[i])]
        for w in wrong: tell("PROBLEM  %s: %s" % (os.path.basename(f), w))
        if (asked[i].get("statistics") or {}).get("compare", "none") != "none" and not os.path.isfile(os.path.join(outs[i], "Test results.csv")):
            wrong.append("no statistics"); print("PROBLEM  %s: the app ran no statistics. What it said above tells why" % os.path.basename(f))
        ok = ok and not wrong; far = leave_out.beyond(outs[i]) if a.app == "measurement" else ""
        if far: print("CHECK     %s: %s Widen the axis, or turn plot_dots off. If you keep it, the brief says it under the figure" % (os.path.basename(f), far))
        tell("results   %s/ holds %s" % (outs[i].replace("\\", "/"), ", ".join(sorted(os.listdir(outs[i])))))
    for name, title, mine in drawn:
        here = [q for q in mine if os.path.isfile(q[2])]; to = os.path.join(work, name + " - ways.png")
        for l, words, *_ in here: tell("WAY       %s - %s: %s" % (name, l, words))
        if here and sheet(browser, title, here, to): tell("choose    %s shows them side by side. Let the person pick one. Each is finished, in the folder of its letter" % to.replace("\\", "/"))
        elif here: print("PROBLEM  the browser wrote no sheet. The figures are in the folders above"); ok = False
    print("END finished" if ok else "END with problems, see above")
    if ok: print("next      " + ("give one of those files its words and choices, and run this again with --settings" if not a.settings else "show the person that sheet and let them pick one. Then draw the other readouts the same way, and make the brief (step 13 in SKILL.md)" if drawn else "look at each Plot.png. This is not the end: the person still needs the brief (step 13 in SKILL.md). scripts/make_brief.py takes %s" % ("these folders as --plots" if a.app == "measurement" else "this Plot.png as --pictures, and the first app's folders as --plots")))
    sys.exit(0 if ok else 1)


if __name__ == "__main__": main()
