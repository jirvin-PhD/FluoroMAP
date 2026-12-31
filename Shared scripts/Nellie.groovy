// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Nellie - FluoroMAP's bridge to Nellie (Lefebvre et al. 2025, Nat Methods
 * 22:751), through Appose (which Fiji ships): it installs Nellie's Python
 * environment the first time it is used, keeps one Python worker per Fiji
 * session, sends it a selection's channel and outline through shared memory,
 * and draws the organelles Nellie finds as a 0/255 mask and, when asked, a
 * 16-bit labels image.
 *
 * WHAT RUNS: Nellie 1.0.4's own Filter (the multiscale Frangi filter) and
 * Label (the cut and the objects), every setting at Nellie's default, on the
 * CPU. FluoroMAP changes three things, in one subclass of Filter (ClipFilter)
 * and one of Label (ClipLabel), and nothing else of Nellie's:
 *   1. every level the filter takes from the image is Nellie's own rule taken
 *      over the outline's pixels only: gamma (the lesser of triangle and Otsu
 *      over the smoothed channel's positive values, rescaled by the spacing),
 *      the Frobenius norm's scale (its largest Hessian component) and its cut
 *      (the lesser of triangle and Otsu, halved), the 2D blob term's scale
 *      (its largest value) and the floor (the 1st percentile of the filtered
 *      values), each scale's and each frame's own, from the same sample grid
 *      over the crop and with the same cap of a million samples. The
 *      smoothing and derivatives still run over the whole crop, so a
 *      structure outside the outline moves the mask inside only from within
 *      the kernels' reach, about 1.2 µm, through the filtered values it puts
 *      just inside the edge;
 *   2. the cut is Nellie's own rule (the lesser of triangle and Otsu on log10
 *      of the Frangi values above 0), taken over the outline's pixels only,
 *      so no neighbour in the crop moves it;
 *   3. the Frangi image is zeroed outside the outline after the filter and the
 *      cut, before Nellie fills holes, labels, gates by size and smooths, so
 *      the objects are defined inside the cell, as Mito morphology ANDs its
 *      mask with the cell before it labels.
 * So Nellie's filter levels, its cut and its objects are all taken inside the
 * outline. With the outline over the whole crop the two subclasses give stock
 * Nellie's filtered image and labels exactly, in 2D, Z and T.
 * Against the filter's levels taken over the crop, on
 * 40 HyPer7 selections (their polygon outlines): the
 * organelle count moves 7.0% at the median (-25% to +65%) and the labelled
 * pixels inside 7.5% (-45% to +18%), most on the TBHP cells, and the Frobenius
 * cut does most of it.
 * Nellie's Network, Markers and Hierarchy are not called: FluoroMAP measures
 * the organelles itself, with Mito morphology's code, so every readout is
 * defined as Mito morphology's.
 *
 * THE ENVIRONMENT is pinned in `Shared scripts/Nellie environment/`: a
 * pixi.toml, the pixi.lock solved from it (every file by URL and SHA-256) for
 * Windows, Linux and Apple-silicon Macs, and napari-placeholder/, an empty
 * package named napari that satisfies Nellie's napari[all] requirement, which
 * its measuring code never imports. The lock names the placeholder by the
 * relative path ./napari-placeholder, so the install copies it beside the
 * manifest. No weights: Nellie has no model.
 *
 * WHERE IT ALL GOES: <Appose's folder>/fluoromap (Appose's is
 * <home>/.local/share/appose, or the appose.envs-dir property), as Cellpose's:
 *   nellie/        the environment (pixi under Appose)
 *   nellie-work/   a folder per Fiji session, one in it per measured selection, deleted after it
 *   cache/         pixi's, rattler's and uv's caches, shared with Cellpose's,
 *                  so files both need (numpy) are hard-linked, not fetched twice
 *
 * WHAT HAD TO BE LEARNT (Nellie 1.0.4 at d638a7c):
 *   - Nellie is file-based: every stage is a memmapped OME-TIFF. The worker
 *     writes the selection's plane as a TIFF in a folder of its own, and the
 *     folder is fresh every call: ImInfo reuses a converted file by its name,
 *     so a reused name would measure the previous selection's pixels. A call
 *     that fails leaves its folder, so a folder of the call's number is
 *     deleted before it is used (freshWork; one can be a
 *     session old), and every Fiji session has its own (two that share one
 *     stop the second on the first's files).
 *   - The pixel size is given outright (change_dim_res), never read from TIFF
 *     tags, so an oddly tagged file cannot reach Nellie.
 *   - Nellie logs to stderr through the root logger, which it sets to INFO
 *     when imported; Appose's protocol is on stdout. Stdout is redirected to
 *     stderr around Nellie's calls as a guard.
 *   - Low memory: Nellie switches it on itself when a frame's bytes x 6 exceed
 *     0.7 x the free RAM, and in it the thresholds become per chunk and the
 *     outline cannot be applied. A 2D selection is about 1 MB. The answer says
 *     whether it switched, and ClipFilter and ClipLabel stop rather than
 *     measure chunks.
 *   - As Cellpose's: numpy imported on the worker's main thread first
 *     (Service.init; Appose issue 23), PIXI_LOCKED=true, one builder with the
 *     same settings for install and start, Fiji's proxy in the environment's
 *     own pixi config, progress from the cache's growth, offline once
 *     installed.
 *   - on Windows with long paths off, past a home of
 *     116 characters Nellie's deepest module (one of ome_types', the home's
 *     length plus 143) stops on ModuleNotFoundError, and a series' files in
 *     nellie-work pass 260 from about the same length. For a folder of 80 or
 *     more the worker gets Cellpose.groovy's import prefix (LONG_IMPORTS, the
 *     same text) in its init script and each call's folder with the \\?\
 *     prefix (workPath), and both work up to a home of 146: past it Appose's
 *     own worker, which Python imports before the init script, passes 260.
 *     Neither is in the builder, which Appose compares, so nothing rebuilds.
 *
 * Commands, in fluoromap.nellie.args, | between fields (image IDs are the
 * macro's getImageID, negative; root is the root the main menu passes):
 *   status|<root>
 *     -> OK|ready, or OK|install|<MB to download>
 *   install|<root>|<step row>
 *     -> OK|installed|<seconds>, NONET|<what failed>, or NOSPACE|<MB needed>|<MB free>
 *     The step list's row <step row> (-1 for none) and the status bar say how
 *     far it has got, as Cellpose's install does
 *   start|<root>
 *     -> OK|<nellie>|<python>|<numpy>|<scipy>|<scikit-image>|<cpu>
 *     starts the worker, once a session; the fields are for the record
 *   measure|<image>|<channel>|<outline>|<µm per pixel>|<mask>|<labels or 0>
 *     -> OK|<organelles>|<cut over the outline>|<cut over the crop>|<low memory 0/1>|<seconds>
 *     the channel's first slice and frame (1-based C), as the image holds it
 *     (8, 16 or 32-bit); the outline an 8-bit image of its size, non-zero
 *     inside. The mask (8-bit, the image's size) gets 255 on every organelle
 *     and 0 elsewhere: Nellie's organelles are its 8-connected components, so
 *     the mask's particles are the organelles. The labels image, when given
 *     (16-bit), gets Nellie's labels. A cut is NA when the outline holds no
 *     Frangi value above 0, and then nothing is found
 *   measure3d|<image>|<channel>|<outline>|<µm per pixel>|<voxel depth µm>|<mask>|<labels or 0>
 *     -> the same answer, on a z stack: the channel through every plane at
 *     frame 1, the outline one plane drawn through every plane, the mask an
 *     8-bit stack of the image's size and planes, the labels a 16-bit stack.
 *     In 3D Nellie fills enclosed holes and labels 26-connected
 *   measuret|<image>|<channel>|<outline>|<µm per pixel>|<frame interval s, 0 for none>|<mask>
 *     -> OK|<organelles a frame>|<cuts over the outline>|<cuts over the crop>|<low memory 0/1>|<seconds>,
 *     each per-frame field ";"-joined: a time series of one plane a frame,
 *     the channel on every frame, the outline one plane on every frame, the
 *     mask an 8-bit stack with a plane per frame. Nellie's cut is taken frame
 *     by frame. Its tracking is not run
 *   motilityt|<image>|<channel>|<outline>|<µm per pixel>|<frame interval s, 0 for none>|<mask>
 *     -> measuret's answer, then 7 fields of motility and one of coverage,
 *     each a value a frame ";"-joined, "NA" where a frame has none:
 *     measuret's segmentation, the same code, then Nellie's own tracking on the
 *     organelles inside the outline (its Network, Markers, Hu-moment tracking
 *     and Hierarchy's voxel motility, every setting at Nellie's default), and
 *     on each frame the mean over the organelles' pixels of its linear speed
 *     (um/s), linear acceleration (um/s/s), and relative linear speed (um/s),
 *     angular speed (rad/s), linear and angular accelerations and
 *     directionality (0 to 1) about each branch's least-moving pixel, as
 *     Nellie's image level averages them; then the share of those pixels a
 *     velocity reached. The last frame has no speed and the first and last no
 *     acceleration. With no frame interval Nellie takes 1 s, so every value is
 *     per frame
 *   motility3dt|<image>|<channel>|<outline>|<µm per pixel>|<voxel depth µm>|<frame interval s, 0 for none>|<mask or 0>
 *     -> motilityt's answer, on a z stack through time: the channel through
 *     every plane of every frame (TZYX), the outline one plane drawn through
 *     every plane of every frame, Nellie's cut taken frame by frame as
 *     measure3d takes it on one frame, then Nellie's tracking in 3D, each
 *     readout the mean over the organelles' voxels, the speeds in µm/s
 *     through x, y and z, the turning in rad/s. The mask, when given, an
 *     8-bit stack of the image's size with a plane for every plane of every
 *     frame (z within t), gets 255 on every organelle; 0 asks for none. The
 *     segmentation is the same code as measure3d's on each frame cut out, and
 *     gives the same organelles
 *   stop
 *     -> OK|stopped
 * Anything else wrong answers ERROR|<why>, and the macro stops on it.
 *
 * HOW A MACRO REACHES IT: as every compiled helper (CompiledLoad), the
 * instance kept in ImageJ's property store as fluoromap.nellie.obj, the
 * command in fluoromap.nellie.args, run by its toString(). The worker lives on
 * the instance, so it lasts the Fiji session.
 *
 * NO ARRAY SUBSCRIPTS IN THE PIXEL LOOPS (draw): under @CompileStatic Groovy 4
 * compiles a[i] to an INVOKEDYNAMIC. They read through IntBuffer.get and write
 * through ImageProcessor.set, as Cellpose.groovy's do.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.IJ
import ij.ImagePlus
import ij.WindowManager
import ij.process.ImageProcessor
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.IntBuffer
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference
import org.apposed.appose.Appose
import org.apposed.appose.Builder
import org.apposed.appose.Environment
import org.apposed.appose.NDArray
import org.apposed.appose.Service
import org.apposed.appose.TaskException
import org.apposed.appose.builder.PixiBuilder
import org.apposed.appose.util.Environments

@CompileStatic
class FluoroMapNellie {

	static final String ARGS = "fluoromap.nellie.args"
	static final String STEP_ROW = "fluoromap.steps.row"
	static final String MARKER = "fluoromap-installed.txt"
	static final String PLACEHOLDER = "napari-placeholder"
	static final long MB = 1048576L
	// What a fresh install adds to the cache, and the environment beside it
	// (about 140 MB downloaded on Windows, 550 MB on disk)
	static final long FRESH_CACHE = 200L * MB
	static final long ENV_BYTES = 600L * MB
	static final long DOWNLOAD_MB = 140L

	// The worker, kept for the session
	Service service = null
	long calls = 0L
	List<String> workerLines = Collections.synchronizedList(new ArrayList<String>())

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP Nellie (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "status" && t.length == 2) return status(t[1])
			if (t[0] == "install" && t.length == 3) return install(t[1], num(t[2]))
			if (t[0] == "start" && t.length == 2) return start(t[1])
			if (t[0] == "measure" && t.length == 7)
				return measure(num(t[1]), num(t[2]), num(t[3]), Double.parseDouble(t[4].trim()), num(t[5]), num(t[6]))
			if (t[0] == "measuret" && t.length == 7)
				return measuret(num(t[1]), num(t[2]), num(t[3]), Double.parseDouble(t[4].trim()),
					Double.parseDouble(t[5].trim()), num(t[6]))
			if (t[0] == "motilityt" && t.length == 7)
				return motilityt(num(t[1]), num(t[2]), num(t[3]), Double.parseDouble(t[4].trim()),
					Double.parseDouble(t[5].trim()), num(t[6]))
			if (t[0] == "measure3d" && t.length == 8)
				return measure3d(num(t[1]), num(t[2]), num(t[3]), Double.parseDouble(t[4].trim()),
					Double.parseDouble(t[5].trim()), num(t[6]), num(t[7]))
			if (t[0] == "motility3dt" && t.length == 8)
				return motility3dt(num(t[1]), num(t[2]), num(t[3]), Double.parseDouble(t[4].trim()),
					Double.parseDouble(t[5].trim()), Double.parseDouble(t[6].trim()), num(t[7]))
			if (t[0] == "stop") { stop(); return "OK|stopped" }
			return "ERROR|no command, or the wrong number of fields: [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + firstLine(e)
		}
	}

	static int num(String s) { return (int) Double.parseDouble(s.trim()) }

	// A failure's first line: this helper's own in its words alone, any other with its kind
	static String firstLine(Throwable e) {
		String s = e instanceof IllegalStateException && e.getMessage() != null ? e.getMessage() : e.toString()
		int n = s.indexOf('\n')
		return (n < 0 ? s : s.substring(0, n)).replace('|', '/')
	}

	// ---- where things are -------------------------------------------------

	static File home() { return new File(Environments.apposeEnvsDir(), "fluoromap") }
	static File envDir() { return new File(home(), "nellie") }
	static File workDir() { return new File(home(), "nellie-work") }
	static File cache() { return new File(home(), "cache") }

	// The pinned manifest, lock and placeholder: the repository's Shared
	// scripts, or an installation's lib/FluoroMAP, whichever holds them
	static File sourceOf(String root) {
		File a = new File(root, "Shared scripts/Nellie environment")
		if (new File(a, "pixi.lock").isFile()) return a
		File b = new File(IJ.getDirectory("imagej"), "lib/FluoroMAP/Nellie environment")
		if (new File(b, "pixi.lock").isFile()) return b
		throw new IllegalStateException("FluoroMAP's files for installing Nellie are missing from " + a + ". Update FluoroMAP in Fiji")
	}

	static File placeholderToml(File src) { return new File(new File(src, PLACEHOLDER), "pyproject.toml") }

	static String sha256(byte[] b) {
		MessageDigest md = MessageDigest.getInstance("SHA-256")
		byte[] d = md.digest(b)
		StringBuilder sb = new StringBuilder()
		for (byte x : d) sb.append(String.format("%02x", x))
		return sb.toString()
	}

	// What the installed environment must have been built from
	static String pinOf(File src) {
		return sha256(new File(src, "pixi.toml").bytes) + " " + sha256(new File(src, "pixi.lock").bytes) + " " +
			sha256(placeholderToml(src).bytes)
	}

	/* THE ONE BUILDER. Appose compares these settings with the ones the
	 * environment was built with and rebuilds on any difference, so install
	 * and start make it the same way.
	 */
	static PixiBuilder builder(File src) {
		File c = cache()
		return Appose.pixi().content(new File(src, "pixi.toml").getText("UTF-8")).base(envDir())
			.env("PIXI_CACHE_DIR", new File(c, "pixi").absolutePath)
			.env("RATTLER_CACHE_DIR", new File(c, "rattler").absolutePath)
			.env("UV_CACHE_DIR", new File(c, "uv").absolutePath)
			.env("PIXI_LOCKED", "true")
	}

	static boolean envReady(String root) {
		File mk = new File(envDir(), MARKER)
		if (!mk.isFile()) return false
		return mk.getText("UTF-8").trim() == pinOf(sourceOf(root))
	}

	// ---- status and install -------------------------------------------------

	static String status(String root) {
		if (envReady(root)) return "OK|ready"
		return "OK|install|" + DOWNLOAD_MB
	}

	static void post(int row, String text) {
		if (row >= 0) System.setProperty(STEP_ROW + row, "running|" + text)
		IJ.showStatus("Nellie: " + text)
	}

	static long folderBytes(File f) {
		if (f == null || !f.exists()) return 0L
		if (f.isFile()) return f.length()
		long n = 0L
		File[] ks = f.listFiles()
		if (ks == null) return 0L
		for (File k : ks) n += folderBytes(k)
		return n
	}

	static boolean isNetwork(Throwable e) {
		Throwable t = e
		while (t != null) {
			String s = (t.toString() + " " + t.getMessage()).toLowerCase()
			if (t instanceof java.net.ConnectException || t instanceof java.net.UnknownHostException
				|| t instanceof java.net.SocketTimeoutException || t instanceof java.net.NoRouteToHostException
				|| t instanceof javax.net.ssl.SSLException) return true
			if (s.contains("failed to fetch") || s.contains("error sending request") || s.contains("tcp connect")
				|| s.contains("dns error") || s.contains("tunnel error") || s.contains("connection refused")
				|| s.contains("timed out") || s.contains("unable to connect")) return true
			t = t.getCause()
		}
		return false
	}

	// Fiji's proxy to pixi, in the environment's own pixi config (as Cellpose's)
	static void proxyConfig(File env) {
		String host = System.getProperty("https.proxyHost")
		String port = System.getProperty("https.proxyPort")
		if (host == null || host.trim() == "") {
			host = System.getProperty("http.proxyHost")
			port = System.getProperty("http.proxyPort")
		}
		File cfg = new File(env, ".pixi/config.toml")
		if (host == null || host.trim() == "") {
			if (cfg.isFile()) cfg.delete()
			return
		}
		String url = "http://" + host.trim() + ":" + (port == null || port.trim() == "" ? "80" : port.trim())
		cfg.parentFile.mkdirs()
		cfg.setText("[proxy-config]\nhttps = \"" + url + "\"\nhttp = \"" + url + "\"\n", "UTF-8")
	}

	static String install(String root, int row) {
		long t0 = System.currentTimeMillis()
		File src = sourceOf(root)
		File h = home()
		h.mkdirs()
		long need = FRESH_CACHE + ENV_BYTES + 500L * MB
		long free = h.getUsableSpace()
		if (!envReady(root) && free < need)
			return "NOSPACE|" + (long) Math.ceil(need / (double) MB) + "|" + Math.floorDiv(free, MB)
		try {
			if (!envReady(root)) installEnv(src, row)
		} catch (Throwable e) {
			if (isNetwork(e)) return "NONET|" + firstLine(e)
			throw e
		}
		return "OK|installed|" + String.format(Locale.ROOT, "%.1f", (System.currentTimeMillis() - t0) / 1000.0d)
	}

	static void installEnv(File src, int row) {
		File env = envDir()
		env.mkdirs()
		new File(env, MARKER).delete()
		new File(env, "pixi.lock").bytes = new File(src, "pixi.lock").bytes
		// The lock names the placeholder by its path beside the manifest
		File ph = new File(env, PLACEHOLDER)
		ph.mkdirs()
		new File(ph, "pyproject.toml").bytes = placeholderToml(src).bytes
		proxyConfig(env)
		File c = cache()
		// Said before the cache is first measured, which is slow on a network disk (Cellpose.groovy's installEnv)
		post(row, "Installing Python and Nellie")
		long before = folderBytes(c)
		AtomicReference<String> stage = new AtomicReference<String>("Installing Python and Nellie")
		AtomicLong done = new AtomicLong(0L)
		PixiBuilder b = builder(src)
		b.subscribeProgress(new Builder.ProgressConsumer() {
			void accept(String title, long cur, long max) {
				// floorDiv: Groovy's / on two longs makes a BigDecimal
				if (max > 0) stage.set("Downloading the installer, " + Math.floorDiv(100L * cur, max) + "%")
			}
		})
		Thread poll = new Thread(new Runnable() {
			void run() {
				while (done.get() == 0L) {
					long grown = folderBytes(c) - before
					String s = stage.get()
					if (grown > 0L) s = "Installing Python and Nellie, " + Math.min(99L, Math.floorDiv(100L * grown, FRESH_CACHE)) + "%"
					post(row, s)
					try { Thread.sleep(1500L) } catch (InterruptedException ignored) { return }
				}
			}
		})
		poll.setDaemon(true)
		poll.start()
		try {
			b.build()
		} finally {
			done.set(1L)
			poll.interrupt()
		}
		new File(env, MARKER).setText(pinOf(src) + "\n", "UTF-8")
	}

	// ---- the worker -----------------------------------------------------------

	// On the worker's main thread, before any task (Appose issue 23)
	static final String INIT = '''
import numpy
import tifffile
import nellie.utils.base_logger
from nellie.segmentation.filtering import Filter
from nellie.segmentation.labelling import Label
'''

	// The worker's init script: the import prefix for a long folder, then INIT
	static String initScript() {
		return (windows() && home().absolutePath.length() >= LONG_HOME ? LONG_IMPORTS : "") + INIT
	}

	static boolean windows() {
		return System.getProperty("os.name", "").toLowerCase().startsWith("windows")
	}

	/* PYTHON'S IMPORTS PAST 260 CHARACTERS, as Cellpose.groovy's, and the same
	 * text (verify.sh's long_imports): on Windows only, for a folder (home())
	 * of LONG_HOME characters or more, the worker puts the \\?\ prefix
	 * (\\?\UNC\ for a network share) on every absolute entry of sys.path and
	 * of each imported package's __path__, so every module, extension and DLL
	 * after it is opened by its prefixed path, which Windows reads past 260
	 * where long paths are off. Every file in Nellie's environment lies within
	 * 138 characters of the folder, so under 80 nothing Python opens reaches
	 * 260 and the init script has no import lines. The deepest module Nellie
	 * imports, one of ome_types', is the folder's length plus 113, so its
	 * import fails on ModuleNotFoundError from a folder of 147. Python's
	 * imports before the init script, Appose's own worker among them, reach
	 * the folder's length plus 83 at most: the folder works up to 176
	 * characters. An entry already prefixed, or relative, is left
	 * alone. The names start with _ so the worker does not export them.
	 */
	static final int LONG_HOME = 80
	static final String LONG_IMPORTS = '''import os as _o, sys as _s
_b = _o.sep
def _long(_p):
    if not isinstance(_p, str) or not _o.path.isabs(_p) or _p.startswith((_b + _b + '?' + _b, _b + _b + '.' + _b)):
        return _p
    _p = _o.path.abspath(_p)
    if _p.startswith(_b + _b):
        return _b + _b + '?' + _b + 'UNC' + _p[1:]
    return _b + _b + '?' + _b + _p
_s.path[:] = [_long(_p) for _p in _s.path]
for _m in list(_s.modules.values()):
    _l = getattr(_m, '__path__', None)
    if type(_l) is list:
        _l[:] = [_long(_p) for _p in _l]
_s.path_importer_cache.clear()
'''

	/* NELLIE'S FILES PAST 260 CHARACTERS: the folder each call hands the worker
	 * (nellie-work/<session>/<call>), with the same prefix for a folder of LONG_HOME or
	 * more on Windows, as LONG_CACHE hands numba its folder in Cellpose.groovy.
	 * Nellie writes each stage as a file named from the selection, its axes,
	 * resolutions, channel and frames, under out/nellie_necessities/ there: on
	 * a six-frame series the deepest is the folder's length plus 112
	 * characters, on its 2D selection plus 96, and a longer series or a finer
	 * resolution goes deeper. Without the prefix a series under a home of 120
	 * stops writing them. Under LONG_HOME the path is the folder's own.
	 */
	static String workPath(File f) {
		String p = f.absolutePath
		if (!windows() || home().absolutePath.length() < LONG_HOME) return p
		p = f.toPath().toAbsolutePath().normalize().toString()
		if (p.startsWith("\\\\?\\")) return p
		if (p.startsWith("\\\\")) return "\\\\?\\UNC" + p.substring(1)
		return "\\\\?\\" + p
	}

	/* The measuring function, defined once a session and exported to every
	 * task after. It takes every axis Nellie takes (YX, ZYX, TYX, TZYX), with
	 * the outline one plane or one per frame; FluoroMAP's routines send YX.
	 */
	static final String LOAD = '''
import contextlib, gc, logging, os, platform, shutil, sys, time
import numpy as np
import tifffile
from importlib.metadata import version
import nellie.utils.base_logger
logging.getLogger().setLevel(logging.WARNING)
from nellie.im_info.verifier import FileInfo, ImInfo
from nellie.segmentation.filtering import Filter
from nellie.segmentation.labelling import Label, _UNSET
from nellie.utils.gpu_functions import otsu_threshold, triangle_threshold


class ClipFilter(Filter):
    # Nellie's Filter with every level it takes from the image taken over the
    # outline's pixels alone: gamma, the Frobenius norm's scale and its cut,
    # the 2D blob term's scale, and the floor at the 1st percentile. Its
    # smoothing and derivatives still run over the whole crop. Each override
    # is Nellie 1.0.4's own code with the level's pixels changed, so with the
    # outline over the whole crop it gives Nellie's filtered image exactly
    outline = None
    per_frame = False
    frame_t = 0

    def _clip_outline(self, shape):
        o = ClipFilter.outline
        o = o[ClipFilter.frame_t] if ClipFilter.per_frame else o
        if tuple(o.shape) != tuple(shape):
            raise RuntimeError("Nellie's filter took a level over an array the outline does not fit")
        return self.xp.asarray(o)

    def _run_frame(self, t, mask=True):
        ClipFilter.frame_t = t
        return super()._run_frame(t, mask=mask)

    # Low memory filters in chunks, each with levels of its own
    def _run_frame_chunked(self, *args, **kwargs):
        raise RuntimeError("Nellie switched to its low-memory mode, in which the outline cannot be applied")

    # Gamma, the Frobenius cut and the floor: Nellie's own sample, the same
    # grid over the crop, its points inside the outline
    def _subsample_for_thresholds(self, arr):
        if arr.size == 0:
            return arr
        strides = self._sample_strides(arr.shape, self.max_threshold_samples)
        o = self._downsample(self._clip_outline(arr.shape), strides)
        arr = self._downsample(arr, strides)
        arr = arr[(arr > 0) & o]
        if arr.size > self.max_threshold_samples:
            arr = arr[::max(1, arr.size // self.max_threshold_samples)]
        return arr

    # An infinite norm becomes the largest finite norm inside the outline
    def _get_frob_mask(self, frobenius_norm):
        inf_mask = self.xp.isinf(frobenius_norm)
        if self.xp.any(inf_mask):
            finite_vals = frobenius_norm[~inf_mask & self._clip_outline(frobenius_norm.shape)]
            frobenius_norm = frobenius_norm.copy()
            frobenius_norm[inf_mask] = float(self.xp.max(finite_vals)) if finite_vals.size > 0 else 0.0
        return super()._get_frob_mask(frobenius_norm)

    # The Frobenius norm over the largest Hessian component inside the outline
    def _compute_hessian(self, image, mask=True):
        h_mask, h = super()._compute_hessian(image, mask=False)
        if not mask:
            return h_mask, h
        if image.ndim == 2:
            frob_sq = h["hxx"] ** 2 + h["hyy"] ** 2 + 2.0 * (h["hxy"] ** 2)
        else:
            frob_sq = (h["hxx"] ** 2 + h["hyy"] ** 2 + h["hzz"] ** 2
                       + 2.0 * (h["hxy"] ** 2 + h["hxz"] ** 2 + h["hyz"] ** 2))
        o = self._clip_outline(image.shape)
        max_abs = 0.0
        for comp in h.values():
            inside = comp[o]
            if inside.size > 0:
                max_abs = max(max_abs, float(self.xp.max(self.xp.abs(inside))))
        if max_abs <= 0:
            max_abs = 1.0
        return self._get_frob_mask(self.xp.sqrt(frob_sq) / max_abs), h

    # The 2D blob term over its largest value inside the outline
    def _filter_log(self, frame, mask):
        frame = frame.astype(self.work_dtype, copy=False)
        lapofg = None
        for i, s in enumerate(self.sigmas):
            sigma_vec = self._get_sigma_vec(s)
            current_lapofg = -self.ndi.gaussian_laplace(frame, sigma_vec) * (float(s) ** 2)
            current_lapofg = current_lapofg * mask
            if i == 0:
                lapofg = current_lapofg
            else:
                min_indices = current_lapofg > lapofg
                lapofg[min_indices] = current_lapofg[min_indices]
        lapofg[lapofg < 0] = 0.0
        inside = lapofg[self._clip_outline(lapofg.shape)]
        lapofg_max = self.xp.max(inside) if inside.size > 0 else 0.0
        lapofg = (lapofg) / (lapofg_max + 1e-12)
        return lapofg / 10.0


class ClipLabel(Label):
    outline = None
    per_frame = False
    cuts = None
    frame_t = 0

    def _outline_for(self, t):
        o = ClipLabel.outline
        return o[t] if ClipLabel.per_frame else o

    def _compute_frame_thresholds(self, original_view, frangi_view):
        frame = np.asarray(frangi_view)
        whole = self._compute_frangi_threshold(frame)
        vals = self._sample_nonzero(frame, mask=self._outline_for(ClipLabel.frame_t))
        inside = None
        if vals.size > 0:
            lv = np.log10(vals)
            tri = 10 ** triangle_threshold(lv, nbins=self.histogram_nbins, xp=np)
            ots = 10 ** otsu_threshold(lv, nbins=self.histogram_nbins, xp=np)[0]
            inside = float(min(tri, ots))
        ClipLabel.cuts.append([inside, None if whole is None else float(whole)])
        return None, inside

    # The frame is set where Label first reads it: its cut is computed before
    # the frame is labelled, so a per-frame outline would otherwise be a frame late
    def _get_frame_views(self, t):
        ClipLabel.frame_t = t
        return super()._get_frame_views(t)

    def _run_frame_full_volume(self, t, original_view, frangi_view, intensity_thresh, frangi_thresh):
        ClipLabel.frame_t = t
        return super()._run_frame_full_volume(t, original_view, frangi_view, intensity_thresh, frangi_thresh)

    def _run_frame_chunked_z(self, *args, **kwargs):
        raise RuntimeError("Nellie switched to its low-memory mode, in which the outline cannot be applied")

    def _get_labels(self, frame, frangi_thresh=_UNSET):
        o = self._outline_for(ClipLabel.frame_t)
        return super()._get_labels(frame * self.xp.asarray(o), frangi_thresh)


def nellie_outline(img, outline, axes):
    # The outline as each frame's mask: the frame's own shape (YX or ZYX),
    # one plane drawn through every plane of a stack, or one per frame
    spatial = img.shape[1:] if "T" in axes else img.shape
    o = np.asarray(outline, dtype=bool)
    if o.shape == spatial:
        return o, False
    if "Z" in axes and o.shape == spatial[1:]:
        return np.broadcast_to(o, spatial), False
    if "T" in axes and o.shape == (img.shape[0],) + tuple(spatial):
        return o, True
    if "T" in axes and "Z" in axes and o.shape == (img.shape[0],) + tuple(spatial[1:]):
        return np.broadcast_to(o[:, None], (img.shape[0],) + tuple(spatial)), True
    raise ValueError("an outline of shape " + str(o.shape) + " fits no frame of " + str(img.shape) + " " + axes)


def nellie_measure(img, outline, axes, px, dz, dt, folder):
    t0 = time.time()
    os.makedirs(folder, exist_ok=True)
    p = os.path.join(folder, "selection.tif")
    md = {"unit": "um", "axes": axes}
    if "Z" in axes:
        md["spacing"] = dz
    if "T" in axes and dt > 0:
        md["finterval"] = dt
    tifffile.imwrite(p, img, imagej=True, resolution=(1 / px, 1 / px), metadata=md)
    fi = FileInfo(p, output_dir=os.path.join(folder, "out"))
    with contextlib.redirect_stdout(sys.stderr):
        fi.find_metadata()
        fi.load_metadata()
        fi.change_dim_res("X", px)
        fi.change_dim_res("Y", px)
        if "Z" in axes:
            fi.change_dim_res("Z", dz)
        if "T" in axes:
            fi.change_dim_res("T", dt if dt > 0 else 1.0)
        im = ImInfo(fi)
        o, per = nellie_outline(img, outline, axes)
        ClipFilter.outline = ClipLabel.outline = o
        ClipFilter.per_frame = ClipLabel.per_frame = per
        ClipLabel.cuts = []
        s = time.time()
        f = ClipFilter(im, device="cpu")
        f.run()
        t_filter = time.time() - s
        s = time.time()
        lab = ClipLabel(im, device="cpu")
        lab.run()
        t_label = time.time() - s
        labels = np.asarray(tifffile.imread(im.pipeline_paths["im_instance_label"])).reshape(img.shape).astype(np.int32)
        low = bool(f.low_memory) or bool(lab.low_memory)
    cuts = ClipLabel.cuts
    del f, lab, im, fi
    gc.collect()
    shutil.rmtree(folder)
    return labels, {"cuts": cuts, "low_memory": low, "t_filter": t_filter, "t_label": t_label,
                    "seconds": time.time() - t0}


task.export(nellie_measure=nellie_measure)
task.outputs["nellie"] = version("nellie")
task.outputs["python"] = platform.python_version()
task.outputs["numpy"] = np.__version__
task.outputs["scipy"] = version("scipy")
task.outputs["skimage"] = version("scikit-image")
task.outputs["cpu"] = platform.processor() or platform.machine()
'''

	static final String MEASURE = '''
import numpy as np
x = np.array(img.ndarray())
o = np.array(outline.ndarray()) != 0
labels, info = nellie_measure(x, o, "YX", float(px), 0.0, 0.0, folder)
out.ndarray()[...] = labels
cut = info["cuts"][0] if info["cuts"] else [None, None]
task.outputs["n"] = int(len(np.unique(labels[labels > 0])))
task.outputs["max"] = int(labels.max()) if labels.size else 0
task.outputs["cut_outline"] = "NA" if cut[0] is None else repr(cut[0])
task.outputs["cut_crop"] = "NA" if cut[1] is None else repr(cut[1])
task.outputs["low"] = 1 if info["low_memory"] else 0
task.outputs["seconds"] = info["seconds"]
'''

	/* A time series: the channel's frames TYX, the outline one plane on every
	 * frame. Nellie's cut is its own rule taken frame by frame, so it follows
	 * bleaching. Each frame's organelle count and cuts come back ";"-joined
	 */
	static final String MEASURET = '''
import numpy as np
x = np.array(img.ndarray())
o = np.array(outline.ndarray()) != 0
labels, info = nellie_measure(x, o, "TYX", float(px), 0.0, float(dt), folder)
out.ndarray()[...] = labels
cuts = info["cuts"]
task.outputs["counts"] = ";".join(str(int(len(np.unique(f[f > 0])))) for f in labels)
task.outputs["max"] = int(labels.max()) if labels.size else 0
task.outputs["cut_outline"] = ";".join("NA" if c[0] is None else repr(c[0]) for c in cuts)
task.outputs["cut_crop"] = ";".join("NA" if c[1] is None else repr(c[1]) for c in cuts)
task.outputs["low"] = 1 if info["low_memory"] else 0
task.outputs["seconds"] = info["seconds"]
'''

	// A z stack: the channel's planes ZYX, one outline plane drawn through them
	static final String MEASURE3D = '''
import numpy as np
x = np.array(img.ndarray())
o = np.array(outline.ndarray()) != 0
labels, info = nellie_measure(x, o, "ZYX", float(px), float(dz), 0.0, folder)
out.ndarray()[...] = labels
cut = info["cuts"][0] if info["cuts"] else [None, None]
task.outputs["n"] = int(len(np.unique(labels[labels > 0])))
task.outputs["max"] = int(labels.max()) if labels.size else 0
task.outputs["cut_outline"] = "NA" if cut[0] is None else repr(cut[0])
task.outputs["cut_crop"] = "NA" if cut[1] is None else repr(cut[1])
task.outputs["low"] = 1 if info["low_memory"] else 0
task.outputs["seconds"] = info["seconds"]
'''

	String startAnswer = ""
	// The root the worker was started from, for run to start it again
	String startRoot = ""

	String start(String root) {
		if (!envReady(root)) return "ERROR|Nellie is not installed yet"
		if (service != null && !service.isAlive()) stop()
		if (service == null) {
			clearOld()
			Environment env = builder(sourceOf(root)).build()
			service = env.python()
			service.debug({ String s -> keep(s) } as java.util.function.Consumer<String>)
			service.init(initScript())
			Service.Task task = null
			// A worker that could not load is let go, so the next start tries again
			try { task = run(LOAD, new HashMap<String, Object>()) } catch (Throwable e) { stop(); throw e }
			startRoot = root
			Map<String, Object> o = task.outputs
			startAnswer = "OK|" + o.get("nellie") + "|" + o.get("python") + "|" + o.get("numpy") + "|" +
				o.get("scipy") + "|" + o.get("skimage") + "|" + String.valueOf(o.get("cpu")).replace('|', '/')
		}
		return startAnswer
	}

	void keep(String s) {
		workerLines.add(s)
		while (workerLines.size() > 40) workerLines.remove(0)
	}

	/* A worker that has ended (out of memory, or closed from outside) is started
	 * again before a task goes to it: Appose would wait for its answer for ever
	 */
	void awake() {
		if (startRoot == "" || service == null || service.isAlive()) return
		stop()
		start(startRoot)
	}

	/* What a failed task said, in one line: the last line of a Python traceback
	 * names the error. A worker that died left no traceback, and the last line
	 * of Appose's message is then "<none>" or an old warning
	 */
	static String lastOf(String why) {
		if (why.contains("Worker crashed with exit code"))
			return "its Python program stopped, most often because the computer ran out of memory"
		String[] ls = why.trim().split("\n")
		return ls[ls.length - 1].trim()
	}

	/* The failures an ordinary image can cause, in words that say what to do;
	 * any other as Python gave it. Too little memory ends in four ways: Nellie
	 * decides on its low-memory mode before it starts, numpy refuses an array,
	 * Nellie 1.0.4's own answer to that in the filter stops on a variable it
	 * never set (gammas), and in the labels it cannot write its file twice
	 */
	static String plainWhy(String last) {
		if (last.contains("argmax of an empty sequence"))
			return "its channel is blank or equally bright everywhere in the selection"
		if (last.contains("low-memory mode") || last.contains("MemoryError") || last.contains("Unable to allocate")
				|| last.contains("name 'gammas' is not defined") || (last.contains("Invalid argument") && last.contains("im_instance_label")))
			return "there is not enough free memory for a selection this large. Close other programs and run it again"
		return last
	}

	Service.Task run(String script, Map<String, Object> inputs) {
		if (script != LOAD) awake()
		try {
			return service.task(script, inputs).waitFor()
		} catch (TaskException e) {
			String why = e.getMessage() == null ? e.toString() : e.getMessage()
			throw new IllegalStateException("Nellie failed: " + plainWhy(lastOf(why)))
		}
	}

	void stop() {
		if (service != null) {
			try { service.close() } catch (Throwable ignored) { }
		}
		service = null
		startAnswer = ""
	}

	/* EACH CALL'S OWN FOLDER, nellie-work/<session>/<call>: the session is this
	 * Fiji's process number and when the helper was made, so two Fijis running
	 * Nellie at once never share one, and the calls are counted by this
	 * instance. The folder is fresh: one of that number left by a call that
	 * failed is deleted first, and start clears the sessions that have ended
	 * (clearOld). ImInfo reuses a converted file by its name, so a stale
	 * folder would hand Nellie the old call's pixels: on a stack of another shape
	 * the filter's outline does not fit and the call fails, and on one of the same
	 * shape it would measure the old pixels without a word.
	 * A folder that cannot be cleared (a file in it held open: Windows refuses to
	 * delete it) stops the call, saying which, and is never worked in
	 */
	final String session = ProcessHandle.current().pid() + "-" + Long.toString(System.currentTimeMillis(), 36)

	File freshWork() {
		calls++
		File folder = new File(new File(workDir(), session), String.valueOf(calls))
		if (folder.exists()) {
			folder.deleteDir()
			if (folder.exists())
				throw new IllegalStateException("Nellie could not empty its temporary folder, " + folder.getAbsolutePath()
					+ ". Close any program using it, delete the folder and run again")
		}
		return folder
	}

	// The work folders of Fijis that have closed. One still in use, or that Windows will not delete, is left
	void clearOld() {
		File[] all = workDir().listFiles()
		if (all == null) return
		for (File f : all) {
			if (f.name == session) continue
			int dash = f.name.indexOf('-')
			String pid = dash > 0 ? f.name.substring(0, dash) : ""
			if (pid.isLong() && ProcessHandle.of(pid.toLong()).isPresent()) continue
			f.deleteDir()
		}
	}

	// ---- an image, both ways --------------------------------------------------

	static ImageProcessor plane(ImagePlus imp, int chan) {
		return imp.getStack().getProcessor(imp.getStackIndex(chan, 1, 1))
	}

	static NDArray toArray(ImageProcessor ip, int bd) {
		int w = ip.getWidth()
		int h = ip.getHeight()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray nd = new NDArray(dt, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, h, w))
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		Object px = ip.getPixels()
		int n = w * h
		if (bd == 8) buf.put((byte[]) px, 0, n)
		else if (bd == 16) buf.asShortBuffer().put((short[]) px, 0, n)
		else buf.asFloatBuffer().put((float[]) px, 0, n)
		return nd
	}

	static String sameSize(ImagePlus a, ImagePlus imp, int bd, String what, int ref) {
		if (a == null || a.getBitDepth() != bd || a.getWidth() != imp.getWidth() || a.getHeight() != imp.getHeight())
			return "the " + what + " (image " + ref + ") is not a " + bd + "-bit image of " + imp.getTitle() + "'s size"
		return ""
	}

	String measure(int id, int chan, int outlineId, double px, int maskId, int labelsId) {
		if (service == null) return "ERROR|Nellie is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return "ERROR|" + imp.getTitle() + " is an RGB color image, which Nellie cannot read"
		if (chan < 1 || chan > imp.getNChannels()) return "ERROR|" + imp.getTitle() + " has no channel " + chan
		if (!(px > 0)) return "ERROR|the pixel size must be above 0, not " + px
		ImagePlus ol = WindowManager.getImage(outlineId)
		String why = sameSize(ol, imp, 8, "outline", outlineId)
		if (why != "") return "ERROR|" + why
		ImagePlus mask = WindowManager.getImage(maskId)
		why = sameSize(mask, imp, 8, "mask", maskId)
		if (why != "") return "ERROR|" + why
		ImagePlus labels = labelsId == 0 ? null : WindowManager.getImage(labelsId)
		if (labelsId != 0) {
			why = sameSize(labels, imp, 16, "labels image", labelsId)
			if (why != "") return "ERROR|" + why
		}
		NDArray img = toArray(plane(imp, chan), bd)
		NDArray outl = toArray(ol.getProcessor(), 8)
		NDArray out = new NDArray(NDArray.DType.INT32,
			new NDArray.Shape(NDArray.Shape.Order.C_ORDER, imp.getHeight(), imp.getWidth()))
		try {
			File folder = freshWork()
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("outline", outl)
			inputs.put("out", out)
			inputs.put("px", px)
			inputs.put("folder", workPath(folder))
			Service.Task task = run(MEASURE, inputs)
			Map<String, Object> o = task.outputs
			int top = ((Number) o.get("max")).intValue()
			if (labels != null && top > 65535) return "ERROR|" + top + " organelles do not fit a 16-bit labels image"
			IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
			draw(lab, mask.getProcessor(), labels == null ? null : labels.getProcessor(), imp.getWidth() * imp.getHeight())
			return "OK|" + ((Number) o.get("n")).intValue() + "|" + o.get("cut_outline") + "|" + o.get("cut_crop") +
				"|" + ((Number) o.get("low")).intValue() + "|" + ((Number) o.get("seconds")).doubleValue()
		} finally {
			img.close()
			outl.close()
			out.close()
		}
	}

	/* A z stack's channel chan, every plane at frame 1, as ZYX in the image's
	 * own type (8, 16 or 32-bit), into one shared-memory array, plane by plane
	 */
	static NDArray stackToArray(ImagePlus imp, int chan, int bd) {
		int w = imp.getWidth()
		int h = imp.getHeight()
		int nz = imp.getNSlices()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray nd = new NDArray(dt, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nz, h, w))
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		int n = w * h
		for (int z = 1; z <= nz; z++) {
			Object px = imp.getStack().getProcessor(imp.getStackIndex(chan, z, 1)).getPixels()
			if (bd == 8) {
				buf.put((byte[]) px, 0, n)
			} else if (bd == 16) {
				buf.asShortBuffer().put((short[]) px, 0, n)
				buf.position(buf.position() + 2 * n)
			} else {
				buf.asFloatBuffer().put((float[]) px, 0, n)
				buf.position(buf.position() + 4 * n)
			}
		}
		return nd
	}

	static String sameStack(ImagePlus a, ImagePlus imp, int bd, String what, int ref) {
		if (a == null || a.getBitDepth() != bd || a.getWidth() != imp.getWidth() || a.getHeight() != imp.getHeight()
				|| a.getStackSize() != imp.getNSlices())
			return "the " + what + " (image " + ref + ") is not a " + bd + "-bit stack of " + imp.getTitle() + "'s size and planes"
		return ""
	}

	/* measure3d: as measure, on a z stack. The image's channel through every
	 * plane at frame 1, the outline one 8-bit plane of its size (drawn through
	 * every plane), dz the voxel depth in microns. The mask, an 8-bit stack of
	 * the image's size and planes, gets 255 on every organelle; the labels, when
	 * given, a 16-bit stack, Nellie's labels (26-connected in 3D)
	 */
	String measure3d(int id, int chan, int outlineId, double px, double dz, int maskId, int labelsId) {
		if (service == null) return "ERROR|Nellie is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return "ERROR|" + imp.getTitle() + " is an RGB color image, which Nellie cannot read"
		if (chan < 1 || chan > imp.getNChannels()) return "ERROR|" + imp.getTitle() + " has no channel " + chan
		// Nellie's filter keeps only what fills the plane above and the plane below, so on two planes it finds nothing
		if (imp.getNSlices() < 3) return "ERROR|Nellie failed: the selection has fewer than 3 z slices, and Nellie needs 3 or more"
		if (!(px > 0)) return "ERROR|the pixel size must be above 0, not " + px
		if (!(dz > 0)) return "ERROR|the voxel depth must be above 0, not " + dz
		ImagePlus ol = WindowManager.getImage(outlineId)
		String why = sameSize(ol, imp, 8, "outline", outlineId)
		if (why != "") return "ERROR|" + why
		ImagePlus mask = WindowManager.getImage(maskId)
		why = sameStack(mask, imp, 8, "mask", maskId)
		if (why != "") return "ERROR|" + why
		ImagePlus labels = labelsId == 0 ? null : WindowManager.getImage(labelsId)
		if (labelsId != 0) {
			why = sameStack(labels, imp, 16, "labels stack", labelsId)
			if (why != "") return "ERROR|" + why
		}
		int w = imp.getWidth()
		int h = imp.getHeight()
		int nz = imp.getNSlices()
		NDArray img = stackToArray(imp, chan, bd)
		NDArray outl = toArray(ol.getProcessor(), 8)
		NDArray out = new NDArray(NDArray.DType.INT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nz, h, w))
		try {
			File folder = freshWork()
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("outline", outl)
			inputs.put("out", out)
			inputs.put("px", px)
			inputs.put("dz", dz)
			inputs.put("folder", workPath(folder))
			Service.Task task = run(MEASURE3D, inputs)
			Map<String, Object> o = task.outputs
			int top = ((Number) o.get("max")).intValue()
			if (labels != null && top > 65535) return "ERROR|" + top + " organelles do not fit a 16-bit labels stack"
			IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
			int n = w * h
			for (int z = 0; z < nz; z++) {
				lab.position(z * n)
				IntBuffer plane = lab.slice()
				draw(plane, mask.getStack().getProcessor(z + 1), labels == null ? null : labels.getStack().getProcessor(z + 1), n)
			}
			return "OK|" + ((Number) o.get("n")).intValue() + "|" + o.get("cut_outline") + "|" + o.get("cut_crop") +
				"|" + ((Number) o.get("low")).intValue() + "|" + ((Number) o.get("seconds")).doubleValue()
		} finally {
			img.close()
			outl.close()
			out.close()
		}
	}

	/* A time series' channel chan, every frame at plane 1, as TYX in the
	 * image's own type, into one shared-memory array, frame by frame
	 */
	static NDArray framesToArray(ImagePlus imp, int chan, int bd) {
		int w = imp.getWidth()
		int h = imp.getHeight()
		int nt = imp.getNFrames()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray nd = new NDArray(dt, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nt, h, w))
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		int n = w * h
		for (int t = 1; t <= nt; t++) {
			Object px = imp.getStack().getProcessor(imp.getStackIndex(chan, 1, t)).getPixels()
			if (bd == 8) {
				buf.put((byte[]) px, 0, n)
			} else if (bd == 16) {
				buf.asShortBuffer().put((short[]) px, 0, n)
				buf.position(buf.position() + 2 * n)
			} else {
				buf.asFloatBuffer().put((float[]) px, 0, n)
				buf.position(buf.position() + 4 * n)
			}
		}
		return nd
	}

	/* measuret: as measure, on a time series of one plane a frame. The image's
	 * channel on every frame, the outline one 8-bit plane of its size (on every
	 * frame), dt the frame interval in seconds (0 when the series has no clock;
	 * Nellie's segmentation does not read it). The mask, an 8-bit stack with a
	 * plane per frame, gets 255 on every organelle of that frame.
	 *   -> OK|<organelles a frame, ";"-joined>|<cuts over the outline>|<cuts over the crop>|<low memory 0/1>|<seconds>
	 */
	String measuret(int id, int chan, int outlineId, double px, double dt, int maskId) {
		if (service == null) return "ERROR|Nellie is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return "ERROR|" + imp.getTitle() + " is an RGB color image, which Nellie cannot read"
		if (chan < 1 || chan > imp.getNChannels()) return "ERROR|" + imp.getTitle() + " has no channel " + chan
		if (imp.getNFrames() < 2) return "ERROR|" + imp.getTitle() + " is not a time series"
		if (imp.getNSlices() != 1) return "ERROR|" + imp.getTitle() + " has z planes as well as frames"
		if (!(px > 0)) return "ERROR|the pixel size must be above 0, not " + px
		if (dt < 0) return "ERROR|the frame interval cannot be below 0, not " + dt
		ImagePlus ol = WindowManager.getImage(outlineId)
		String why = sameSize(ol, imp, 8, "outline", outlineId)
		if (why != "") return "ERROR|" + why
		ImagePlus mask = WindowManager.getImage(maskId)
		int nt = imp.getNFrames()
		if (mask == null || mask.getBitDepth() != 8 || mask.getWidth() != imp.getWidth() || mask.getHeight() != imp.getHeight()
				|| mask.getStackSize() != nt)
			return "ERROR|the mask (image " + maskId + ") is not an 8-bit stack of " + imp.getTitle() + "'s size with a plane per frame"
		int w = imp.getWidth()
		int h = imp.getHeight()
		NDArray img = framesToArray(imp, chan, bd)
		NDArray outl = toArray(ol.getProcessor(), 8)
		NDArray out = new NDArray(NDArray.DType.INT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nt, h, w))
		try {
			File folder = freshWork()
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("outline", outl)
			inputs.put("out", out)
			inputs.put("px", px)
			inputs.put("dt", dt)
			inputs.put("folder", workPath(folder))
			Service.Task task = run(MEASURET, inputs)
			Map<String, Object> o = task.outputs
			IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
			int n = w * h
			for (int t = 0; t < nt; t++) {
				lab.position(t * n)
				IntBuffer plane = lab.slice()
				draw(plane, mask.getStack().getProcessor(t + 1), null, n)
			}
			return "OK|" + o.get("counts") + "|" + o.get("cut_outline") + "|" + o.get("cut_crop") +
				"|" + ((Number) o.get("low")).intValue() + "|" + ((Number) o.get("seconds")).doubleValue()
		} finally {
			img.close()
			outl.close()
			out.close()
		}
	}

	/* NELLIE'S TRACKING, for motilityt alone (Mito morphology T (Nellie)),
	 * defined once a worker, the first time it is asked for (trackService), so
	 * LOAD and every other command are as they were. nellie_track is
	 * nellie_measure's segmentation line for line on a TYX series, with the
	 * same ClipFilter, ClipLabel and outline rule (read from the task that
	 * defined nellie_measure, so the filter and the cut are the same code),
	 * keeping its folder; then the
	 * label file is cleared outside the outline, so every later step sees only
	 * the organelles inside it, as the mask measured is; then Nellie's Network,
	 * Markers and HuMomentTracking at their defaults on the CPU, and of its
	 * Hierarchy the voxel step alone, as Hierarchy._run_hierarchy starts it (the
	 * frame count, the two flow interpolators, its images, Voxels): its node,
	 * branch, organelle and image tables are not built, and Hierarchy.run's
	 * saving of them fails on a frame where nothing was found (Nellie 1.0.4).
	 * Per frame, the mean over the organelles' pixels of seven of
	 * the voxel readouts, as Nellie's image level means them. Not kept: its
	 * angular velocity and acceleration, which are about the image's corner
	 * (arctan2 of each pixel's position), so they change with where the crop
	 * was cut.
	 */
	static final String TRACK = '''
import contextlib, gc, os, shutil, sys, time
import numpy as np
import tifffile
from nellie.im_info.verifier import FileInfo, ImInfo
from nellie.segmentation.networking import Network
from nellie.segmentation.mocap_marking import Markers
from nellie.tracking.hu_tracking import HuMomentTracking
from nellie.feature_extraction.hierarchical import Hierarchy, Voxels
from nellie.tracking.flow_interpolation import FlowInterpolator

ClipFilter = nellie_measure.__globals__["ClipFilter"]
ClipLabel = nellie_measure.__globals__["ClipLabel"]
nellie_outline = nellie_measure.__globals__["nellie_outline"]

NELLIE_MOTILITY = ["linear_vel", "linear_acc", "rel_linear_vel", "rel_angular_vel",
                   "rel_linear_acc", "rel_angular_acc", "rel_directionality"]


def nellie_track(img, outline, px, dt, folder):
    t0 = time.time()
    os.makedirs(folder, exist_ok=True)
    p = os.path.join(folder, "selection.tif")
    md = {"unit": "um", "axes": "TYX"}
    if dt > 0:
        md["finterval"] = dt
    tifffile.imwrite(p, img, imagej=True, resolution=(1 / px, 1 / px), metadata=md)
    fi = FileInfo(p, output_dir=os.path.join(folder, "out"))
    with contextlib.redirect_stdout(sys.stderr):
        fi.find_metadata()
        fi.load_metadata()
        fi.change_dim_res("X", px)
        fi.change_dim_res("Y", px)
        fi.change_dim_res("T", dt if dt > 0 else 1.0)
        im = ImInfo(fi)
        o, per = nellie_outline(img, outline, "TYX")
        ClipFilter.outline = ClipLabel.outline = o
        ClipFilter.per_frame = ClipLabel.per_frame = per
        ClipLabel.cuts = []
        s = time.time()
        f = ClipFilter(im, device="cpu")
        f.run()
        t_filter = time.time() - s
        s = time.time()
        lab = ClipLabel(im, device="cpu")
        lab.run()
        t_label = time.time() - s
        lp = im.pipeline_paths["im_instance_label"]
        labels = np.asarray(tifffile.imread(lp)).reshape(img.shape).astype(np.int32)
        mm = tifffile.memmap(lp, mode="r+")
        mv = mm.reshape(img.shape)
        o = np.asarray(outline, dtype=bool)
        if o.ndim == 2:
            mv[:, ~o] = 0
        else:
            mv[~o] = 0
        mm.flush()
        del mv, mm
        s = time.time()
        net = Network(im, device="cpu")
        net.run()
        mk = Markers(im, device="cpu")
        mk.run()
        hu = HuMomentTracking(im, device="cpu")
        hu.run()
        h = Hierarchy(im, skip_nodes=True, enable_adjacency=False, device="cpu")
        h._get_t()
        h.flow_interpolator_fw = FlowInterpolator(im)
        h.flow_interpolator_bw = FlowInterpolator(im, forward=False)
        h._allocate_memory()
        h.voxels = Voxels(h)
        h.voxels.run()
        t_track = time.time() - s
        nt = img.shape[0]
        mot = []
        for name in NELLIE_MOTILITY:
            vals = []
            for t in range(nt):
                v = np.asarray(getattr(h.voxels, name)[t], dtype=np.float64)
                vals.append(float(np.nanmean(v)) if v.size and np.any(~np.isnan(v)) else None)
            mot.append(vals)
        cover = []
        for t in range(nt):
            v = np.asarray(h.voxels.linear_vel[t], dtype=np.float64)
            cover.append(float(np.mean(~np.isnan(v))) if v.size else None)
        low = (bool(f.low_memory) or bool(lab.low_memory) or bool(getattr(net, "low_memory", False))
               or bool(getattr(mk, "low_memory", False)) or bool(getattr(hu, "low_memory", False))
               or bool(getattr(h, "low_memory", False)))
    cuts = ClipLabel.cuts
    del f, lab, net, mk, hu, h, im, fi
    gc.collect()
    shutil.rmtree(folder)
    return labels, {"cuts": cuts, "low_memory": low, "t_filter": t_filter, "t_label": t_label, "t_track": t_track,
                    "motility": mot, "cover": cover, "seconds": time.time() - t0}


task.export(nellie_track=nellie_track)
'''

	static final String MOTILITYT = '''
import numpy as np
x = np.array(img.ndarray())
o = np.array(outline.ndarray()) != 0
labels, info = nellie_track(x, o, float(px), float(dt), folder)
out.ndarray()[...] = labels
cuts = info["cuts"]
task.outputs["counts"] = ";".join(str(int(len(np.unique(f[f > 0])))) for f in labels)
task.outputs["max"] = int(labels.max()) if labels.size else 0
task.outputs["cut_outline"] = ";".join("NA" if c[0] is None else repr(c[0]) for c in cuts)
task.outputs["cut_crop"] = ";".join("NA" if c[1] is None else repr(c[1]) for c in cuts)
task.outputs["low"] = 1 if info["low_memory"] else 0
task.outputs["seconds"] = info["seconds"]
task.outputs["motility"] = "|".join(";".join("NA" if v is None else repr(v) for v in m) for m in info["motility"])
task.outputs["cover"] = ";".join("NA" if v is None else repr(v) for v in info["cover"])
'''

	// The worker TRACK was defined in: a new worker defines it again
	Service trackService = null

	/* motilityt: measuret's segmentation and answer, then Nellie's tracking
	 * (TRACK) and its motility per frame, appended as measuret's answer's 7
	 * fields of motility and the coverage
	 */
	String motilityt(int id, int chan, int outlineId, double px, double dt, int maskId) {
		if (service == null) return "ERROR|Nellie is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return "ERROR|" + imp.getTitle() + " is an RGB color image, which Nellie cannot read"
		if (chan < 1 || chan > imp.getNChannels()) return "ERROR|" + imp.getTitle() + " has no channel " + chan
		if (imp.getNFrames() < 2) return "ERROR|" + imp.getTitle() + " is not a time series"
		if (imp.getNSlices() != 1) return "ERROR|" + imp.getTitle() + " has z planes as well as frames"
		if (!(px > 0)) return "ERROR|the pixel size must be above 0, not " + px
		if (dt < 0) return "ERROR|the frame interval cannot be below 0, not " + dt
		ImagePlus ol = WindowManager.getImage(outlineId)
		String why = sameSize(ol, imp, 8, "outline", outlineId)
		if (why != "") return "ERROR|" + why
		ImagePlus mask = WindowManager.getImage(maskId)
		int nt = imp.getNFrames()
		if (mask == null || mask.getBitDepth() != 8 || mask.getWidth() != imp.getWidth() || mask.getHeight() != imp.getHeight()
				|| mask.getStackSize() != nt)
			return "ERROR|the mask (image " + maskId + ") is not an 8-bit stack of " + imp.getTitle() + "'s size with a plane per frame"
		awake()
		if (trackService != service) {
			run(TRACK, new HashMap<String, Object>())
			trackService = service
		}
		int w = imp.getWidth()
		int h = imp.getHeight()
		NDArray img = framesToArray(imp, chan, bd)
		NDArray outl = toArray(ol.getProcessor(), 8)
		NDArray out = new NDArray(NDArray.DType.INT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nt, h, w))
		try {
			File folder = freshWork()
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("outline", outl)
			inputs.put("out", out)
			inputs.put("px", px)
			inputs.put("dt", dt)
			inputs.put("folder", workPath(folder))
			Service.Task task = run(MOTILITYT, inputs)
			Map<String, Object> o = task.outputs
			IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
			int n = w * h
			for (int t = 0; t < nt; t++) {
				lab.position(t * n)
				IntBuffer plane = lab.slice()
				draw(plane, mask.getStack().getProcessor(t + 1), null, n)
			}
			return "OK|" + o.get("counts") + "|" + o.get("cut_outline") + "|" + o.get("cut_crop") +
				"|" + ((Number) o.get("low")).intValue() + "|" + ((Number) o.get("seconds")).doubleValue() +
				"|" + o.get("motility") + "|" + o.get("cover")
		} finally {
			img.close()
			outl.close()
			out.close()
		}
	}

	/* NELLIE'S TRACKING ON A Z STACK THROUGH TIME, for motility3dt alone (Mito
	 * morphology 3D T (Nellie)), an addition beside TRACK, which it leaves as it
	 * is: defined once a worker, the first time it is asked for
	 * (track3dtService). nellie_track3dt is nellie_track on a TZYX series, line
	 * for line, but for the voxel depth given to Nellie (the file's spacing and
	 * change_dim_res("Z")) and the outline, one plane drawn through every plane
	 * of every frame, cleared from the label file on every plane (mv[:, :, ~o]).
	 * Its segmentation is nellie_measure's on each frame (the same ClipFilter,
	 * ClipLabel and nellie_outline, read from the task that defined
	 * nellie_measure), and Nellie's Filter and Label take each frame alone, so
	 * each frame's organelles are the ones measure3d finds on that frame cut
	 * out. Then Network, Markers, HuMomentTracking and Hierarchy's
	 * voxel step, all in 3D at Nellie's spacing, so a displacement through z is
	 * in microns as one through x and y. The seven readouts and the coverage
	 * are TRACK's; in 3D Nellie's relative angular velocity is the cross
	 * product's, about each branch's least-moving voxel.
	 */
	static final String TRACK3DT = '''
import contextlib, gc, os, shutil, sys, time
import numpy as np
import tifffile
from nellie.im_info.verifier import FileInfo, ImInfo
from nellie.segmentation.networking import Network
from nellie.segmentation.mocap_marking import Markers
from nellie.tracking.hu_tracking import HuMomentTracking
from nellie.feature_extraction.hierarchical import Hierarchy, Voxels
from nellie.tracking.flow_interpolation import FlowInterpolator

ClipFilter = nellie_measure.__globals__["ClipFilter"]
ClipLabel = nellie_measure.__globals__["ClipLabel"]
nellie_outline = nellie_measure.__globals__["nellie_outline"]

NELLIE_MOTILITY_3DT = ["linear_vel", "linear_acc", "rel_linear_vel", "rel_angular_vel",
                       "rel_linear_acc", "rel_angular_acc", "rel_directionality"]


def nellie_track3dt(img, outline, px, dz, dt, folder):
    t0 = time.time()
    os.makedirs(folder, exist_ok=True)
    p = os.path.join(folder, "selection.tif")
    md = {"unit": "um", "axes": "TZYX", "spacing": dz}
    if dt > 0:
        md["finterval"] = dt
    tifffile.imwrite(p, img, imagej=True, resolution=(1 / px, 1 / px), metadata=md)
    fi = FileInfo(p, output_dir=os.path.join(folder, "out"))
    with contextlib.redirect_stdout(sys.stderr):
        fi.find_metadata()
        fi.load_metadata()
        fi.change_dim_res("X", px)
        fi.change_dim_res("Y", px)
        fi.change_dim_res("Z", dz)
        fi.change_dim_res("T", dt if dt > 0 else 1.0)
        im = ImInfo(fi)
        o, per = nellie_outline(img, outline, "TZYX")
        ClipFilter.outline = ClipLabel.outline = o
        ClipFilter.per_frame = ClipLabel.per_frame = per
        ClipLabel.cuts = []
        s = time.time()
        f = ClipFilter(im, device="cpu")
        f.run()
        t_filter = time.time() - s
        s = time.time()
        lab = ClipLabel(im, device="cpu")
        lab.run()
        t_label = time.time() - s
        lp = im.pipeline_paths["im_instance_label"]
        labels = np.asarray(tifffile.imread(lp)).reshape(img.shape).astype(np.int32)
        mm = tifffile.memmap(lp, mode="r+")
        mv = mm.reshape(img.shape)
        o = np.asarray(outline, dtype=bool)
        if o.ndim == 2:
            mv[:, :, ~o] = 0
        else:
            mv[~o] = 0
        mm.flush()
        del mv, mm
        s = time.time()
        net = Network(im, device="cpu")
        net.run()
        mk = Markers(im, device="cpu")
        mk.run()
        hu = HuMomentTracking(im, device="cpu")
        hu.run()
        h = Hierarchy(im, skip_nodes=True, enable_adjacency=False, device="cpu")
        h._get_t()
        h.flow_interpolator_fw = FlowInterpolator(im)
        h.flow_interpolator_bw = FlowInterpolator(im, forward=False)
        h._allocate_memory()
        h.voxels = Voxels(h)
        h.voxels.run()
        t_track = time.time() - s
        nt = img.shape[0]
        mot = []
        for name in NELLIE_MOTILITY_3DT:
            vals = []
            for t in range(nt):
                v = np.asarray(getattr(h.voxels, name)[t], dtype=np.float64)
                vals.append(float(np.nanmean(v)) if v.size and np.any(~np.isnan(v)) else None)
            mot.append(vals)
        cover = []
        for t in range(nt):
            v = np.asarray(h.voxels.linear_vel[t], dtype=np.float64)
            cover.append(float(np.mean(~np.isnan(v))) if v.size else None)
        low = (bool(f.low_memory) or bool(lab.low_memory) or bool(getattr(net, "low_memory", False))
               or bool(getattr(mk, "low_memory", False)) or bool(getattr(hu, "low_memory", False))
               or bool(getattr(h, "low_memory", False)))
    cuts = ClipLabel.cuts
    del f, lab, net, mk, hu, h, im, fi
    gc.collect()
    shutil.rmtree(folder)
    return labels, {"cuts": cuts, "low_memory": low, "t_filter": t_filter, "t_label": t_label, "t_track": t_track,
                    "motility": mot, "cover": cover, "seconds": time.time() - t0}


task.export(nellie_track3dt=nellie_track3dt)
'''

	// The organelles drawn back only when a mask was given (keep 1)
	static final String MOTILITY3DT = '''
import numpy as np
x = np.array(img.ndarray())
o = np.array(outline.ndarray()) != 0
labels, info = nellie_track3dt(x, o, float(px), float(dz), float(dt), folder)
if keep:
    out.ndarray()[...] = labels
cuts = info["cuts"]
task.outputs["counts"] = ";".join(str(int(len(np.unique(f[f > 0])))) for f in labels)
task.outputs["max"] = int(labels.max()) if labels.size else 0
task.outputs["cut_outline"] = ";".join("NA" if c[0] is None else repr(c[0]) for c in cuts)
task.outputs["cut_crop"] = ";".join("NA" if c[1] is None else repr(c[1]) for c in cuts)
task.outputs["low"] = 1 if info["low_memory"] else 0
task.outputs["seconds"] = info["seconds"]
task.outputs["motility"] = "|".join(";".join("NA" if v is None else repr(v) for v in m) for m in info["motility"])
task.outputs["cover"] = ";".join("NA" if v is None else repr(v) for v in info["cover"])
'''

	// The worker TRACK3DT was defined in: a new worker defines it again
	Service track3dtService = null

	/* A z stack through time's channel chan, every plane of every frame, as
	 * TZYX in the image's own type, into one shared-memory array, z within t
	 */
	static NDArray seriesToArray(ImagePlus imp, int chan, int bd) {
		int w = imp.getWidth()
		int h = imp.getHeight()
		int nz = imp.getNSlices()
		int nt = imp.getNFrames()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray nd = new NDArray(dt, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nt, nz, h, w))
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		int n = w * h
		for (int t = 1; t <= nt; t++) {
			for (int z = 1; z <= nz; z++) {
				Object px = imp.getStack().getProcessor(imp.getStackIndex(chan, z, t)).getPixels()
				if (bd == 8) {
					buf.put((byte[]) px, 0, n)
				} else if (bd == 16) {
					buf.asShortBuffer().put((short[]) px, 0, n)
					buf.position(buf.position() + 2 * n)
				} else {
					buf.asFloatBuffer().put((float[]) px, 0, n)
					buf.position(buf.position() + 4 * n)
				}
			}
		}
		return nd
	}

	/* motility3dt: motilityt on a z stack through time (TRACK3DT). The image's
	 * channel through every plane of every frame, the outline one 8-bit plane
	 * of its size (drawn through every plane of every frame), dz the voxel
	 * depth in microns, dt the frame interval in seconds (0 when the series has
	 * no clock: Nellie then takes 1 s). The mask, when given (maskId not 0), an
	 * 8-bit stack of the image's size with nz x nt planes, gets 255 on every
	 * organelle. The answer is motilityt's
	 */
	String motility3dt(int id, int chan, int outlineId, double px, double dz, double dt, int maskId) {
		if (service == null) return "ERROR|Nellie is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return "ERROR|" + imp.getTitle() + " is an RGB color image, which Nellie cannot read"
		if (chan < 1 || chan > imp.getNChannels()) return "ERROR|" + imp.getTitle() + " has no channel " + chan
		if (imp.getNFrames() < 2) return "ERROR|" + imp.getTitle() + " is not a time series"
		// Nellie's filter keeps only what fills the plane above and the plane below, so on two planes it finds nothing
		if (imp.getNSlices() < 3) return "ERROR|Nellie failed: the selection has fewer than 3 z slices, and Nellie needs 3 or more"
		if (!(px > 0)) return "ERROR|the pixel size must be above 0, not " + px
		if (!(dz > 0)) return "ERROR|the voxel depth must be above 0, not " + dz
		if (dt < 0) return "ERROR|the frame interval cannot be below 0, not " + dt
		ImagePlus ol = WindowManager.getImage(outlineId)
		String why = sameSize(ol, imp, 8, "outline", outlineId)
		if (why != "") return "ERROR|" + why
		int nz = imp.getNSlices()
		int nt = imp.getNFrames()
		ImagePlus mask = maskId == 0 ? null : WindowManager.getImage(maskId)
		if (maskId != 0) {
			if (mask == null || mask.getBitDepth() != 8 || mask.getWidth() != imp.getWidth() || mask.getHeight() != imp.getHeight()
					|| mask.getStackSize() != nz * nt)
				return "ERROR|the mask (image " + maskId + ") is not an 8-bit stack of " + imp.getTitle() + "'s size with a plane for every plane of every frame"
		}
		awake()
		if (track3dtService != service) {
			run(TRACK3DT, new HashMap<String, Object>())
			track3dtService = service
		}
		int w = imp.getWidth()
		int h = imp.getHeight()
		NDArray img = seriesToArray(imp, chan, bd)
		NDArray outl = toArray(ol.getProcessor(), 8)
		NDArray out = mask == null ? null : new NDArray(NDArray.DType.INT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nt, nz, h, w))
		try {
			File folder = freshWork()
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("outline", outl)
			if (out != null) inputs.put("out", out)
			inputs.put("keep", out != null ? 1 : 0)
			inputs.put("px", px)
			inputs.put("dz", dz)
			inputs.put("dt", dt)
			inputs.put("folder", workPath(folder))
			Service.Task task = run(MOTILITY3DT, inputs)
			Map<String, Object> o = task.outputs
			if (out != null) {
				IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
				int n = w * h
				for (int k = 0; k < nz * nt; k++) {
					lab.position(k * n)
					IntBuffer plane = lab.slice()
					draw(plane, mask.getStack().getProcessor(k + 1), null, n)
				}
			}
			return "OK|" + o.get("counts") + "|" + o.get("cut_outline") + "|" + o.get("cut_crop") +
				"|" + ((Number) o.get("low")).intValue() + "|" + ((Number) o.get("seconds")).doubleValue() +
				"|" + o.get("motility") + "|" + o.get("cover")
		} finally {
			img.close()
			outl.close()
			if (out != null) out.close()
		}
	}

	static void draw(IntBuffer lab, ImageProcessor mask, ImageProcessor labels, int n) {
		for (int i = 0; i < n; i++) {
			int a = lab.get(i)
			mask.set(i, a != 0 ? 255 : 0)
			if (labels != null) labels.set(i, a)
		}
	}
}
