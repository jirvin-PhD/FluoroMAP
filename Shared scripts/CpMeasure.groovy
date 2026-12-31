// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* CpMeasure - FluoroMAP's bridge to cp_measure 0.4.0 (Munoz 2025, MIT),
 * CellProfiler's measurement code as a Python library, through Appose (which
 * Fiji ships): it installs cp_measure's Python environment the first time it is
 * used, keeps one Python worker per Fiji session, sends it a selection's
 * channels and a labels image through shared memory, and gives back cp_measure's
 * features for every label, in microns where they are sizes or lengths.
 *
 * WHAT RUNS: cp_measure 0.4.0's own functions (cp_measure.bulk), every setting
 * at its default: texture at a scale of 3 px and 256 grey levels, granularity
 * at an element size of 10 after its subsampling by 0.25, radial distribution
 * in 4 bins scaled to each object (so its maximum radius of 100 px is not
 * used), radial Zernike to degree 9, shape Zernike to order 9, and the
 * correlation thresholds at 15%. FluoroMAP changes nothing in cp_measure. It
 * chooses what to hand it and converts what comes back:
 *   1. THE REGION IS A LABEL. Every nonzero pixel of a region image is label 1
 *      (mode one), or each value is its own label (labels), or each connected
 *      piece of a 0/255 image is a label (objects: 8-connected on a plane,
 *      26-connected in a z stack, numbered in raster order of each piece's
 *      first pixel, as Find Connected Regions numbers them).
 *   2. THE PIXELS ARE THE IMAGE'S OWN: 8- and 16-bit planes go as integers,
 *      32-bit as float32, never stretched to the data. Two families take them
 *      otherwise, each the way CellProfiler does (cpm_pixels):
 *      granularity as the same counts in float64, since on integers cp_measure
 *      0.4.0's background subtraction wraps and its spectrum comes out negative
 *      on real selections; texture as a fraction of the integer type's range
 *      (x / 255, x / 65535), as CellProfiler reads an image by its bit depth,
 *      so its 256 grey levels are rounded as CellProfiler's are, not cut down.
 *      Texture and Costes need a fixed range (the integer type's), so on a
 *      32-bit image the worker refuses texture and leaves Costes' two features
 *      out. The macro
 *      sets every pixel outside the selection's outline to 0 before the call
 *      (the selection-only rule): only granularity reads pixels outside its
 *      label, and so only granularity is moved by it.
 *      INTENSITY, RADIAL DISTRIBUTION AND A Z STACK'S SIZE AND SHAPE ARE
 *      MEASURED INSIDE AN EMPTY BORDER one pixel wide (cpm_ringed): a
 *      selection's crop is its outline's box, and cp_measure takes no edge or
 *      surface where a region meets the end of its image.
 *      GRANULARITY ERODES AND DILATES IN EDGE MODE NEAREST (cpm_nearest),
 *      cp_measure main's fix (7f32a57) ahead of its release: in 0.4.0's
 *      reflect mode scipy 1.16.3 reads one element before an axis of its
 *      background grid 2 long (a side of 8 to 11 voxels in a z stack, 20 to 35
 *      pixels on a plane), and the same pixels gave another spectrum on every
 *      call. Over a symmetric disk or ball the two modes
 *      give the same minimum and maximum wherever nothing is read outside, so
 *      every other box is measured as 0.4.0 measures it (480
 *      values of ten HyPer7 cells unchanged).
 *      COSTES IS FITTED ONCE A PAIR (cpm_costes), the lower channel first, as
 *      CellProfiler takes its images in order, and each row is given its own
 *      channel's side of that one fit: Costes' search walks its first image,
 *      so a fit of its own for the pair's other row gave another threshold.
 *   3. UNITS: sizes, lengths and positions are converted to microns by the
 *      pixel size and, in a z stack, the voxel depth, the unit in the column's
 *      name (cpm_unit). Intensities stay in the image's own counts. A moment
 *      is the integral of its coordinates' powers over the region, so
 *      SpatialMoment_0_0 is the area. In a z stack a feature whose value
 *      cannot be converted exactly for a voxel deeper than it is wide (the
 *      axis lengths, the mass displacement, the normalized moments and the
 *      inertia tensor) is NaN unless the voxel's depth is its width within 2%.
 *   4. NAMES: CPM_, then CellProfiler's module (Area_Shape for the three shape
 *      families), then cp_measure's own feature name with its words split by
 *      underscores (MeanIntensity is Mean_Intensity), then the unit; in a z
 *      stack _3D last. Features cp_measure always leaves empty are not
 *      written: NormalizedMoment_0_0, _0_1 and _1_0 (and their three in 3D,
 *      with _0_0_0), and on a plane the Z of the two Location features.
 *
 * WHICH FAMILIES MEASURE A Z STACK: in cp_measure 0.4.0, intensity, size and
 * shape, texture (13 directions), granularity and the four correlations.
 * Shape Zernike, Feret, radial distribution and radial Zernike return no
 * feature at all on a 3D label image, silently, so the worker refuses them
 * there. The worker learns every family's features at start by
 * running it on a synthetic disc and ball (cpm_learn), so the columns are
 * cp_measure's own list.
 *
 * THE ENVIRONMENT is pinned in `Shared scripts/cp_measure environment/`: a
 * pixi.toml and the pixi.lock solved from it (every file by URL and SHA-256)
 * for Windows, Linux and Apple-silicon Macs.
 * About 109 MB to download once on Windows, 337 MB installed. No
 * weights: cp_measure has no model.
 *
 * WHERE IT ALL GOES: <Appose's folder>/fluoromap (Appose's is
 * <home>/.local/share/appose, or the appose.envs-dir property), as Nellie's:
 *   cp_measure/   the environment (pixi under Appose)
 *   cache/        pixi's, rattler's and uv's caches, shared with Nellie's and
 *                 Cellpose's, so files they share are hard-linked, not fetched
 *                 twice
 *
 * WHAT HAD TO BE LEARNT:
 *   - cp_measure is not file-based: the arrays go in shared memory and nothing
 *     is written, so no work folder is needed.
 *   - Labels must be integers: the worker takes them as int32.
 *   - It prints nothing on stdout. SyntaxWarnings and RuntimeWarnings go to
 *     stderr, which Appose reports without failing the task; the worker
 *     silences them.
 *   - As Nellie's and Cellpose's: numpy imported on the worker's main thread
 *     first (Service.init; Appose issue 23), PIXI_LOCKED=true, one builder
 *     with the same settings for install and start, Fiji's proxy in the
 *     environment's own pixi config, progress from the cache's growth,
 *     offline once installed.
 *   - On Windows with long paths off, the same import prefix as Nellie's and
 *     Cellpose's for a folder of 80 characters or more (LONG_IMPORTS, the same
 *     text; verify.sh's long_imports). The deepest file of the environment is
 *     129 characters below its folder.
 *
 * Commands, in fluoromap.cpmeasure.args, | between fields (image IDs are the
 * macro's getImageID, negative; root is the root the main menu passes):
 *   status|<root>
 *     -> OK|ready, or OK|install|<MB to download>
 *   install|<root>|<step row>
 *     -> OK|installed|<seconds>, NONET|<what failed>, or NOSPACE|<MB needed>|<MB free>
 *     The step list's row <step row> (-1 for none) and the status bar say how
 *     far it has got, as Nellie's install does
 *   start|<root>
 *     -> OK|<cp_measure>|<python>|<numpy>|<scipy>|<scikit-image>|<centrosome>|<mahotas>|<cpu>|<families on a z stack, ;-joined>
 *     starts the worker, once a session; the fields are for the record
 *   columns|<families, ;-joined>|<z 0 or 1>|<float 0 or 1>
 *     -> OK|<n>, then a line per feature: <family>,<kind>,<stem>,<unit>. Kind
 *     S is a shape feature (once a label), C one a channel, W one an ordered
 *     pair of channels (the first channel's _1, its partner's _2). The unit is
 *     what the column's name ends in, _3D included on a z stack. Float 1 drops
 *     Costes (a 32-bit image)
 *   measure|<image>|<labels>|<mode>|<slots, ;-joined>|<families, ;-joined>|<um per px>|<voxel depth um, 0 on a plane>
 *     -> OK|<labels found>|<values a label>|<seconds>, then a line per label,
 *     lowest first: <label>,<value>,... The image's channels at those slots
 *     (1-based C, frame 1), every plane of a z stack when the depth is above 0;
 *     the labels an 8- or 16-bit image or stack of the image's size and planes,
 *     read by the mode (one, labels or objects). The values follow columns'
 *     order: family by family, a shape family's features once, a channel
 *     family's for each slot in turn, the correlations for each ordered pair
 *     (i, j), i first, j every other slot in turn. NaN where cp_measure gives
 *     none, Costes on a 32-bit image too. No label: no line
 *   stop
 *     -> OK|stopped
 * Anything else wrong answers ERROR|<why>, and the macro stops on it.
 *
 * HOW A MACRO REACHES IT: as every compiled helper (CompiledLoad), the
 * instance kept in ImageJ's property store as fluoromap.cpmeasure.obj, the
 * command in fluoromap.cpmeasure.args, run by its toString(). The worker lives
 * on the instance, so it lasts the Fiji session; the routines stop it when
 * their pass ends, since a Python worker left alive keeps a headless Fiji from
 * exiting.
 *
 * NO ARRAY SUBSCRIPTS IN THE PIXEL LOOPS (fill): under @CompileStatic Groovy 4
 * compiles a[i] to an INVOKEDYNAMIC. They read through ImageProcessor.get and
 * write through IntBuffer.put, as Nellie.groovy's do.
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
class FluoroMapCpMeasure {

	static final String ARGS = "fluoromap.cpmeasure.args"
	static final String STEP_ROW = "fluoromap.steps.row"
	static final String MARKER = "fluoromap-installed.txt"
	static final long MB = 1048576L
	// What a fresh install adds to the cache, and the environment beside it
	// (measured: 109 MB downloaded on Windows, a 350 MB
	// cache and a 337 MB environment)
	static final long FRESH_CACHE = 360L * MB
	static final long ENV_BYTES = 350L * MB
	static final long DOWNLOAD_MB = 109L

	// The worker, kept for the session
	Service service = null
	List<String> workerLines = Collections.synchronizedList(new ArrayList<String>())

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP cp_measure (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "status" && t.length == 2) return status(t[1])
			if (t[0] == "install" && t.length == 3) return install(t[1], num(t[2]))
			if (t[0] == "start" && t.length == 2) return start(t[1])
			if (t[0] == "columns" && t.length == 4) return columns(t[1], num(t[2]), num(t[3]))
			if (t[0] == "measure" && t.length == 8)
				return measure(num(t[1]), num(t[2]), t[3], t[4], t[5], Double.parseDouble(t[6].trim()),
					Double.parseDouble(t[7].trim()))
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
	static File envDir() { return new File(home(), "cp_measure") }
	static File cache() { return new File(home(), "cache") }

	// The pinned manifest and lock: the repository's Shared scripts, or an
	// installation's lib/FluoroMAP, whichever holds them
	static File sourceOf(String root) {
		File a = new File(root, "Shared scripts/cp_measure environment")
		if (new File(a, "pixi.lock").isFile()) return a
		File b = new File(IJ.getDirectory("imagej"), "lib/FluoroMAP/cp_measure environment")
		if (new File(b, "pixi.lock").isFile()) return b
		throw new IllegalStateException("FluoroMAP's files for installing cp_measure are missing from " + a + ". Update FluoroMAP in Fiji")
	}

	static String sha256(byte[] b) {
		MessageDigest md = MessageDigest.getInstance("SHA-256")
		byte[] d = md.digest(b)
		StringBuilder sb = new StringBuilder()
		for (byte x : d) sb.append(String.format("%02x", x))
		return sb.toString()
	}

	// What the installed environment must have been built from
	static String pinOf(File src) {
		return sha256(new File(src, "pixi.toml").bytes) + " " + sha256(new File(src, "pixi.lock").bytes)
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
		IJ.showStatus("cp_measure: " + text)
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

	// Fiji's proxy to pixi, in the environment's own pixi config (as Nellie's)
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
		proxyConfig(env)
		File c = cache()
		// Said before the cache is first measured, which is slow on a network disk (Cellpose.groovy's installEnv)
		post(row, "Installing Python and cp_measure")
		long before = folderBytes(c)
		AtomicReference<String> stage = new AtomicReference<String>("Installing Python and cp_measure")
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
					if (grown > 0L) s = "Installing Python and cp_measure, " + Math.min(99L, Math.floorDiv(100L * grown, FRESH_CACHE)) + "%"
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
import scipy.ndimage
import skimage
import cp_measure.bulk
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

	/* The worker's functions, defined once a session and exported to every task
	 * after: the feature lists cp_measure gives (cpm_learn), the names and units
	 * (cpm_stem, cpm_unit), the columns (cpm_columns) and the measuring
	 * (cpm_measure). No backslash anywhere in it: Groovy reads one in this
	 * string as an escape.
	 */
	static final String LOAD = '''
import math, platform, time, warnings
import numpy as np
from scipy import ndimage as ndi
from importlib.metadata import version
warnings.simplefilter("ignore")
from cp_measure.bulk import get_core_measurements, get_correlation_measurements
import types
import skimage
import skimage.morphology
import cp_measure.core.measuregranularity as _cpm_granularity


def cpm_nearest():
    """scikit-image as cp_measure 0.4.0's granularity module sees it, its grey
    erosion and dilation in edge mode nearest unless told otherwise: cp_measure
    main's fix after 0.4.0 (7f32a57, measuregranularity.py), which passes
    mode="nearest" to the background's erosion and dilation, the spectrum's by a
    disk or ball of radius 1 being the same in either mode. Only that module is
    handed it; every other family, and scikit-image itself, is as installed"""
    m = types.ModuleType("skimage.morphology")
    m.__dict__.update(skimage.morphology.__dict__)

    def erosion(image, footprint=None, **kw):
        kw.setdefault("mode", "nearest")
        return skimage.morphology.erosion(image, footprint=footprint, **kw)

    def dilation(image, footprint=None, **kw):
        kw.setdefault("mode", "nearest")
        return skimage.morphology.dilation(image, footprint=footprint, **kw)

    m.erosion, m.dilation = erosion, dilation
    k = types.ModuleType("skimage")
    k.__dict__.update(skimage.__dict__)
    k.morphology = m
    return k


_cpm_granularity.skimage = cpm_nearest()


def cpm_flat():
    """A region of a z stack one plane thick has a minor axis of 0, and
    scikit-image 0.25 takes it as the root of three moments whose sum is 0 only
    up to rounding: a little below 0 it raised "math domain error", and one such
    punctum lost its whole selection. The sum is held at 0 there. Nothing else
    changes"""
    from skimage.measure import _regionprops as rp
    was = rp.RegionProperties.axis_minor_length.fget

    def axis_minor_length(self):
        if self._ndim != 3:
            return was(self)
        ev = self.inertia_tensor_eigvals
        return math.sqrt(max(0.0, 10 * (-ev[0] + ev[1] + ev[2])))

    rp.RegionProperties.axis_minor_length = property(axis_minor_length)


cpm_flat()

CPM_CORE = get_core_measurements()
CPM_CORR = get_correlation_measurements()
CPM_ORDER = ["intensity", "sizeshape", "zernike", "feret", "texture", "granularity",
             "radial_distribution", "radial_zernikes", "correlation"]
CPM_SHAPE = ["sizeshape", "zernike", "feret"]
CPM_PAIRS = ["pearson", "manders_fold", "rwc", "costes"]
# Features cp_measure always leaves empty: never written
CPM_EMPTY = {2: ["NormalizedMoment_0_0", "NormalizedMoment_0_1", "NormalizedMoment_1_0",
                 "Location_CenterMassIntensity_Z", "Location_MaxIntensity_Z"],
             3: ["NormalizedMoment_0_0_0", "NormalizedMoment_0_0_1", "NormalizedMoment_0_1_0",
                 "NormalizedMoment_1_0_0"]}


def cpm_learn():
    """Each family's features on a plane (2) and a z stack (3), in cp_measure's
    own order, from a synthetic disc and ball: an empty list is a family that
    measures nothing there"""
    rng = np.random.default_rng(1)
    yy, xx = np.mgrid[0:64, 0:64]
    m2 = (((yy - 32) ** 2 + (xx - 30) ** 2) <= 400).astype(np.int32)
    i2 = (rng.random((64, 64)) * 1000 + 100).astype(np.uint16)
    zz, y3, x3 = np.mgrid[0:16, 0:40, 0:40]
    m3 = ((((zz - 8) * 2.0) ** 2 + (y3 - 20) ** 2 + (x3 - 20) ** 2) <= 144).astype(np.int32)
    i3 = (rng.random((16, 40, 40)) * 1000 + 100).astype(np.uint16)
    feats = {}
    for d, m, im in ((2, m2, i2), (3, m3, i3)):
        for fam in CPM_ORDER:
            ks = []
            if fam == "correlation":
                for p in CPM_PAIRS:
                    ks += list(CPM_CORR[p](im, im, m).keys())
            else:
                ks = list(CPM_CORE[fam](m, im).keys())
            feats[(fam, d)] = [k for k in ks if k not in CPM_EMPTY[d]]
    return feats


CPM_FEATS = cpm_learn()


def cpm_words(s):
    """cp_measure's name with its words split by underscores: MeanIntensity
    Mean_Intensity, MADIntensity MAD_Intensity, FracAtD_1of4 Frac_At_D_1of4"""
    out = ""
    for i in range(len(s)):
        ch = s[i]
        if i > 0 and ch.isupper():
            prev = s[i - 1]
            nxt = s[i + 1] if i + 1 < len(s) else ""
            if prev.islower() or prev.isdigit() or (prev.isupper() and nxt.islower()):
                out += "_"
        out += ch
    return out


def cpm_stem(fam, k):
    if fam in CPM_SHAPE:
        return "CPM_Area_Shape_" + cpm_words(k)
    if fam == "texture":
        return "CPM_Texture_" + cpm_words(k)
    return "CPM_" + cpm_words(k)


def cpm_powers(k):
    """The powers of a moment's name, SpatialMoment_1_2 (1, 2)"""
    return [int(x) for x in k.split("_")[1:]]


def cpm_unit(fam, k, d):
    """(unit, rule) for feature k of family fam on a plane (2) or a z stack (3).
    The rule converts the value (cpm_convert). An unknown feature stops the
    worker, so a cp_measure that names a new one is not written in pixels"""
    if fam in ("texture", "granularity", "zernike", "correlation"):
        return ("", "")
    if fam in ("radial_distribution", "radial_zernikes"):
        if k.startswith("RadialDistribution_ZernikePhase_"):
            return ("_radians", "")
        return ("", "")
    if fam == "feret":
        return ("_um", "x")
    if fam == "intensity":
        if k == "Intensity_MassDisplacement":
            return ("_um", "x" if d == 2 else "iso1")
        if k.startswith("Location_"):
            ax = k[-1]
            return ("_um", "z" if ax == "Z" else "x")
        if k.startswith("Intensity_"):
            return ("", "")
    if fam == "sizeshape":
        plain = ["Eccentricity", "FormFactor", "Extent", "Solidity", "Compactness", "EulerNumber"]
        if k in plain:
            return ("", "")
        if k.startswith("HuMoment_"):
            return ("", "")
        if k.startswith("NormalizedMoment_"):
            return ("", "" if d == 2 else "iso0")
        if d == 2:
            if k in ("Area", "BoundingBoxArea", "ConvexArea", "FilledArea"):
                return ("_um2", "a")
            if k in ("EquivalentDiameter", "Perimeter", "PerimeterCrofton", "MajorAxisLength",
                     "MinorAxisLength", "MaximumRadius", "MeanRadius", "MedianRadius"):
                return ("_um", "x")
            if k.startswith("Center_") or k.startswith("BoundingBoxM"):
                return ("_um", "x")
            if k == "Orientation":
                return ("_degrees", "")
            if k.startswith("SpatialMoment_") or k.startswith("CentralMoment_"):
                n = sum(cpm_powers(k)) + 2
                return ("_um" + str(n), "m2")
            if k.startswith("InertiaTensor"):
                return ("_um2", "a")
        else:
            if k in ("Volume", "BoundingBoxVolume", "FilledArea", "ConvexArea"):
                return ("_um3", "v")
            if k == "SurfaceArea":
                return ("_um2", "")
            if k == "EquivalentDiameter":
                return ("_um", "e")
            if k in ("MajorAxisLength", "MinorAxisLength"):
                return ("_um", "iso1")
            if k.startswith("Center_") or k.startswith("BoundingBoxM"):
                return ("_um", "z" if k[-1] == "Z" else "x")
            if k.startswith("SpatialMoment_") or k.startswith("CentralMoment_"):
                n = sum(cpm_powers(k)) + 3
                return ("_um" + str(n), "m3")
            if k.startswith("InertiaTensor"):
                return ("_um2", "iso2")
    raise ValueError("cp_measure feature " + k + " of " + fam + " has no unit rule in FluoroMAP")


def cpm_convert(rule, k, v, px, dz):
    """Feature k's values v (float64, one a label) in microns by its rule"""
    if rule == "":
        return v
    iso = abs(dz - px) <= 0.02 * px
    if rule == "x":
        return v * px
    if rule == "z":
        return v * dz
    if rule == "a":
        return v * px * px
    if rule == "v":
        return v * px * px * dz
    if rule == "e":
        return v * (px * px * dz) ** (1.0 / 3.0)
    if rule == "m2":
        p = cpm_powers(k)
        return v * px ** (p[0] + p[1] + 2)
    if rule == "m3":
        p = cpm_powers(k)
        return v * dz ** (p[0] + 1) * px ** (p[1] + p[2] + 2)
    if not iso:
        return v * np.nan
    if rule == "iso0":
        return v
    if rule == "iso1":
        return v * px
    if rule == "iso2":
        return v * px * px
    raise ValueError("no conversion " + rule)


def cpm_keys(fam, d, flt):
    ks = CPM_FEATS[(fam, d)]
    if fam == "correlation" and flt:
        ks = [k for k in ks if not k.startswith("Correlation_Costes_")]
    return ks


def cpm_columns(fams, d, flt):
    lines = []
    for fam in CPM_ORDER:
        if fam not in fams:
            continue
        ks = cpm_keys(fam, d, flt)
        if not ks:
            raise ValueError(fam + " measures nothing on " + ("a z stack" if d == 3 else "a plane") + " in cp_measure")
        kind = "S" if fam in CPM_SHAPE else ("W" if fam == "correlation" else "C")
        for k in ks:
            u = cpm_unit(fam, k, d)[0]
            if d == 3:
                u = u + "_3D"
            lines.append(",".join([fam, kind, cpm_stem(fam, k), u]))
    return lines


def cpm_text(v):
    """A value as text. An infinity is NaN, no value, as every other feature a
    region has none of: cp_measure divides by a perimeter of 0 on a region of
    one or two pixels, and one such value would make its condition's mean
    infinite"""
    if v != v or v in (math.inf, -math.inf):
        return "NaN"
    return "%.10g" % v


def cpm_add(cols, fam, ks, out, n, px, dz, d):
    for k in ks:
        v = out.get(k)
        if v is None:
            a = np.full(n, np.nan)
        else:
            a = np.asarray(v, dtype=np.float64).reshape(-1)
            if a.size != n:
                raise ValueError(fam + " gave " + str(a.size) + " values of " + k + " for " + str(n) + " labels")
        cols.append(cpm_convert(cpm_unit(fam, k, d)[1], k, a, px, dz))


def cpm_labels(raw, mode):
    if mode == "one":
        return (raw != 0).astype(np.int32)
    if mode == "labels":
        return raw.astype(np.int32)
    if mode == "objects":
        lab, n = ndi.label(raw != 0, structure=np.ones((3,) * raw.ndim))
        return lab.astype(np.int32)
    raise ValueError("no labels mode " + mode)


def cpm_ringed(fam, d):
    """Whether a family needs an empty border around the labels. A selection's
    crop is its outline's own box, so the region meets the crop's sides and, in
    a z stack, always its first and last plane, and cp_measure takes no edge
    where a region meets the end of the image: a z stack's surface area had no
    top or bottom (2 to 3.5 times too small on real cells), its edge
    intensities left out the first and last plane, a rectangle's were 0 and its
    radial distribution was not counted from its sides, and a region filling a
    z stack's whole crop stopped the run. No other feature is changed by it"""
    return fam in ("intensity", "radial_distribution") or (fam == "sizeshape" and d == 3)


def cpm_place(k):
    """Whether feature k is a position in the image, which the border moves by
    one pixel"""
    return k.startswith("Location_") or k.startswith("Center_") or k.startswith("BoundingBoxM")


def cpm_run(fam, lab, a, **kw):
    """Family fam on one channel's pixels a, inside an empty border one pixel
    wide where the family needs one (cpm_ringed), its positions counted from
    the image's own first pixel as without one"""
    if not cpm_ringed(fam, lab.ndim):
        return CPM_CORE[fam](lab, a, **kw)
    out = CPM_CORE[fam](np.pad(lab, 1), np.pad(a, 1), **kw)
    return {k: (np.asarray(v, dtype=np.float64) - 1.0 if cpm_place(k) else v) for k, v in out.items()}


def cpm_measure(img, raw, mode, fams, px, dz):
    """Every label's features: (the labels, lowest first; one array a column)"""
    lab = cpm_labels(raw, mode)
    d = lab.ndim
    flt = img.dtype.kind == "f"
    if flt and "texture" in fams:
        raise ValueError("texture needs a fixed range, and a 32-bit image has none")
    ids = np.unique(lab[lab > 0])
    n = len(ids)
    nch = img.shape[0]
    cols = []
    for fam in CPM_ORDER:
        if fam not in fams:
            continue
        ks = cpm_keys(fam, d, flt)
        if not ks:
            raise ValueError(fam + " measures nothing on " + ("a z stack" if d == 3 else "a plane") + " in cp_measure")
        if fam in CPM_SHAPE:
            out = {}
            if n > 0:
                if fam == "sizeshape" and d == 3:
                    out = cpm_run(fam, lab, img[0], spacing=(dz, px, px))
                else:
                    out = cpm_run(fam, lab, img[0])
            cpm_add(cols, fam, ks, out, n, px, dz, d)
        elif fam == "correlation":
            fits = {}
            for i in range(nch):
                for j in range(nch):
                    if j == i:
                        continue
                    out = {}
                    if n > 0:
                        for p in CPM_PAIRS:
                            if p == "costes" and flt:
                                continue
                            if p == "costes":
                                out.update(cpm_costes(fits, img, lab, i, j))
                            else:
                                out.update(CPM_CORR[p](img[i], img[j], lab))
                    cpm_add(cols, fam, ks, out, n, px, dz, d)
        else:
            for i in range(nch):
                out = {}
                if n > 0:
                    out = cpm_run(fam, lab, cpm_pixels(fam, img[i]))
                cpm_add(cols, fam, ks, out, n, px, dz, d)
    return ids, cols


def cpm_costes(fits, img, lab, i, j):
    """Costes' two coefficients for the row's channel i against partner j, its
    own first (_1), from ONE fit a pair, kept in fits: the lower channel, as
    CellProfiler takes its image list in order, is the fit's first image, and
    the pair's other row is given that fit's coefficients the other way round.
    CellProfiler 4.2.8 fits a pair once and reads both images' coefficients
    from it; Costes' search walks its first image, so a fit of its own with the
    row's channel first gives that row another threshold"""
    a, b = min(i, j), max(i, j)
    if (a, b) not in fits:
        fits[(a, b)] = CPM_CORR["costes"](img[a], img[b], lab)
    c = fits[(a, b)]
    if i == a:
        return c
    out = {}
    for k, v in c.items():
        if k.endswith("_1"):
            out[k[:-1] + "2"] = v
        elif k.endswith("_2"):
            out[k[:-1] + "1"] = v
        else:
            out[k] = v
    return out


def cpm_pixels(fam, a):
    """The pixels a family is handed. Granularity takes the counts as float64,
    the same values: on integer pixels cp_measure 0.4.0's background
    subtraction wraps, and its spectrum comes out negative and wrong on real
    selections. Texture takes the counts as a fraction of the
    integer type's range, x / 255 or x / 65535, as CellProfiler reads an 8- or
    16-bit image by its bit depth: cp_measure then puts them in 256 grey levels
    by rounding, as CellProfiler does, where on integers it cuts them down.
    Neither is stretched to the data. Every other family takes the
    pixels as they are."""
    if fam == "granularity":
        return a.astype(np.float64)
    if fam == "texture" and a.dtype.kind in "ui":
        return a.astype(np.float64) / float(np.iinfo(a.dtype).max)
    return a


def cpm_table(ids, cols):
    rows = []
    for r in range(len(ids)):
        rows.append(str(int(ids[r])) + "," + ",".join(cpm_text(float(c[r])) for c in cols))
    return chr(10).join(rows)


task.export(cpm_columns=cpm_columns, cpm_measure=cpm_measure, cpm_table=cpm_table)
task.outputs["cp_measure"] = version("cp_measure")
task.outputs["python"] = platform.python_version()
task.outputs["numpy"] = np.__version__
task.outputs["scipy"] = version("scipy")
task.outputs["skimage"] = version("scikit-image")
task.outputs["centrosome"] = version("centrosome")
task.outputs["mahotas"] = version("mahotas")
task.outputs["cpu"] = platform.processor() or platform.machine()
task.outputs["z"] = ";".join(f for f in CPM_ORDER if CPM_FEATS[(f, 3)])
'''

	static final String COLUMNS = '''
lines = cpm_columns(list(fams), int(d), int(flt) == 1)
task.outputs["n"] = len(lines)
task.outputs["text"] = chr(10).join(lines)
'''

	static final String MEASURE = '''
import time
import numpy as np
t0 = time.time()
x = np.array(img.ndarray())
r = np.array(lab.ndarray())
ids, cols = cpm_measure(x, r, mode, list(fams), float(px), float(dz))
task.outputs["n"] = len(ids)
task.outputs["cols"] = len(cols)
task.outputs["text"] = cpm_table(ids, cols)
task.outputs["seconds"] = time.time() - t0
'''

	String startAnswer = ""
	// The root the worker was started from, for run to start it again
	String startRoot = ""

	String start(String root) {
		if (!envReady(root)) return "ERROR|cp_measure is not installed yet"
		if (service != null && !service.isAlive()) stop()
		if (service == null) {
			Environment env = builder(sourceOf(root)).build()
			service = env.python()
			service.debug({ String s -> keep(s) } as java.util.function.Consumer<String>)
			service.init(initScript())
			Service.Task task = null
			// A worker that could not load is let go, so the next start tries again
			try { task = run(LOAD, new HashMap<String, Object>()) } catch (Throwable e) { stop(); throw e }
			startRoot = root
			Map<String, Object> o = task.outputs
			startAnswer = "OK|" + o.get("cp_measure") + "|" + o.get("python") + "|" + o.get("numpy") + "|" +
				o.get("scipy") + "|" + o.get("skimage") + "|" + o.get("centrosome") + "|" + o.get("mahotas") + "|" +
				String.valueOf(o.get("cpu")).replace('|', '/') + "|" + o.get("z")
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

	Service.Task run(String script, Map<String, Object> inputs) {
		if (script != LOAD) awake()
		try {
			return service.task(script, inputs).waitFor()
		} catch (TaskException e) {
			String why = e.getMessage() == null ? e.toString() : e.getMessage()
			throw new IllegalStateException("cp_measure failed: " + lastOf(why))
		}
	}

	void stop() {
		if (service != null) {
			try { service.close() } catch (Throwable ignored) { }
		}
		service = null
		startAnswer = ""
	}

	static List<String> families(String text) {
		List<String> out = new ArrayList<String>()
		for (String f : text.split(";")) {
			if (f.trim() != "") out.add(f.trim())
		}
		return out
	}

	String columns(String fams, int z, int flt) {
		if (service == null) return "ERROR|cp_measure is not started"
		Map<String, Object> inputs = new HashMap<String, Object>()
		inputs.put("fams", families(fams))
		inputs.put("d", z == 1 ? 3 : 2)
		inputs.put("flt", flt)
		Service.Task task = run(COLUMNS, inputs)
		Map<String, Object> o = task.outputs
		return "OK|" + ((Number) o.get("n")).intValue() + "\n" + o.get("text")
	}

	// ---- an image, both ways --------------------------------------------------

	// One plane's pixels onto buf, in the image's own type, buf moved past them
	static void putPlane(ByteBuffer buf, ImageProcessor ip, int bd, int n) {
		Object px = ip.getPixels()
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

	/* The channels at the slots given, every plane (nz of them, frame 1), as
	 * C(Z)YX in the image's own type, into one shared-memory array
	 */
	static NDArray channelsToArray(ImagePlus imp, List<Integer> slots, int nz, boolean z, int bd) {
		int w = imp.getWidth()
		int h = imp.getHeight()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray.Shape sh = z ? new NDArray.Shape(NDArray.Shape.Order.C_ORDER, slots.size(), nz, h, w)
			: new NDArray.Shape(NDArray.Shape.Order.C_ORDER, slots.size(), h, w)
		NDArray nd = new NDArray(dt, sh)
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		int n = w * h
		for (Integer c : slots) {
			for (int k = 1; k <= nz; k++) {
				putPlane(buf, imp.getStack().getProcessor(imp.getStackIndex(c.intValue(), k, 1)), bd, n)
			}
		}
		return nd
	}

	// The labels image, every plane, as int32 (Z)YX
	static NDArray labelsToArray(ImagePlus lab, int nz, boolean z) {
		int w = lab.getWidth()
		int h = lab.getHeight()
		NDArray.Shape sh = z ? new NDArray.Shape(NDArray.Shape.Order.C_ORDER, nz, h, w)
			: new NDArray.Shape(NDArray.Shape.Order.C_ORDER, h, w)
		NDArray nd = new NDArray(NDArray.DType.INT32, sh)
		IntBuffer ib = nd.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
		int n = w * h
		for (int k = 1; k <= nz; k++) fill(ib, lab.getStack().getProcessor(k), n)
		return nd
	}

	static void fill(IntBuffer ib, ImageProcessor ip, int n) {
		for (int i = 0; i < n; i++) ib.put(ip.get(i))
	}

	// What is wrong with the measure command's images, "" for nothing
	static String imagesWrong(ImagePlus imp, ImagePlus lab, List<Integer> slots, String mode, double px, double dz, int labId) {
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return imp.getTitle() + " is an RGB color image, which cp_measure cannot read here"
		for (Integer c : slots) {
			if (c.intValue() < 1 || c.intValue() > imp.getNChannels()) return imp.getTitle() + " has no channel " + c
		}
		if (slots.size() == 0) return "no channel was given"
		if (!(px > 0)) return "the pixel size must be above 0, not " + px
		if (dz < 0) return "the voxel depth must be 0 on a plane or above 0 in a z stack, not " + dz
		if (dz > 0 && imp.getNSlices() < 2) return imp.getTitle() + " is not a z stack"
		if (dz == 0 && imp.getNSlices() > 1) return imp.getTitle() + " is a z stack: give its voxel depth"
		if (mode != "one" && mode != "labels" && mode != "objects") return "no labels mode " + mode
		int nz = dz > 0 ? imp.getNSlices() : 1
		if (lab == null || (lab.getBitDepth() != 8 && lab.getBitDepth() != 16) || lab.getWidth() != imp.getWidth()
				|| lab.getHeight() != imp.getHeight() || lab.getStackSize() != nz)
			return "the labels (image " + labId + ") are not an 8- or 16-bit image of " + imp.getTitle() + "'s size with " + nz + " planes"
		return ""
	}

	String measure(int id, int labId, String mode, String slotText, String fams, double px, double dz) {
		if (service == null) return "ERROR|cp_measure is not started"
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|image " + id + " is not open"
		ImagePlus lab = WindowManager.getImage(labId)
		List<Integer> slots = new ArrayList<Integer>()
		for (String s : slotText.split(";")) {
			if (s.trim() != "") slots.add(Integer.valueOf(num(s)))
		}
		String why = imagesWrong(imp, lab, slots, mode, px, dz, labId)
		if (why != "") return "ERROR|" + why
		boolean z = dz > 0
		int nz = z ? imp.getNSlices() : 1
		NDArray img = channelsToArray(imp, slots, nz, z, imp.getBitDepth())
		NDArray labs = labelsToArray(lab, nz, z)
		try {
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("lab", labs)
			inputs.put("mode", mode)
			inputs.put("fams", families(fams))
			inputs.put("px", px)
			inputs.put("dz", dz)
			Service.Task task = run(MEASURE, inputs)
			Map<String, Object> o = task.outputs
			String text = String.valueOf(o.get("text"))
			int n = ((Number) o.get("n")).intValue()
			return "OK|" + n + "|" + ((Number) o.get("cols")).intValue() + "|" +
				String.format(Locale.ROOT, "%.3f", ((Number) o.get("seconds")).doubleValue()) + (n > 0 ? "\n" + text : "")
		} finally {
			img.close()
			labs.close()
		}
	}
}
