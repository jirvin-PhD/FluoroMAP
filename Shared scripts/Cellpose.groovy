// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Cellpose - FluoroMAP's bridge to Cellpose, through Appose (which Fiji ships):
 * it installs a model's Python environment and weights the first time that
 * model is used, keeps one Python worker per Fiji session, sends it an image's
 * channels through shared memory, and draws the labels it returns as
 * FluoroMAP's 0/255 outline mask.
 *
 * TWO MODELS, TWO ENVIRONMENTS. Cellpose-SAM (`sam`, the weights `cpsam`, the
 * model the Cellpose-SAM preprint describes and lists the training sets of;
 * not `cpsam_v2`, Cellpose 4.2's default and the Cellpose4 article's version)
 * needs Cellpose 4; cyto3 (`cyto3`) needs Cellpose 3, since Cellpose 4 ships
 * only its own models and both install as the package `cellpose`. Each
 * environment is pinned in `Shared scripts/Cellpose environments/<folder>/`:
 * a pixi.toml and the pixi.lock solved from it (every file by URL and
 * SHA-256), for Windows, Linux and Apple-silicon Macs, torch on the CPU.
 *
 * WHERE IT ALL GOES: one folder, <Appose's folder>/fluoromap (Appose's is
 * <home>/.local/share/appose, or the appose.envs-dir property), so the whole
 * install is one folder to delete, writable without admin rights:
 *   cellpose-sam/, cellpose3/  the environments (pixi under Appose)
 *   models/                    the weights, downloaded here, each checked
 *                              against its SHA-256 as it arrives; Cellpose is
 *                              pointed here (CELLPOSE_LOCAL_MODELS_PATH), so it
 *                              never downloads anything itself
 *   cache/                     pixi's, rattler's, uv's and numba's caches. The
 *                              environments share files with it by hard links,
 *                              so the second model reuses the first's torch.
 *                              numba's cache is here and not beside cellpose's
 *                              own files, whose depth broke Windows' 260-
 *                              character path limit in a deep home folder.
 *                              On Windows the worker hands numba this folder
 *                              with the \\?\ prefix (LONG_CACHE), since its
 *                              longest file is still the home's length plus
 *                              154 characters, past 260 for a home over
 *                              about 105
 * pixi itself is Appose's, in <Appose's folder>/.pixi.
 *
 * WHAT HAD TO BE LEARNT (Fiji 2.18, Appose 0.12.0):
 *   - Windows: numpy imported inside a task hangs the task for ever (Appose
 *     issue 23), so the worker imports numpy, torch and cellpose on its main
 *     thread first (Service.init), and every task after reuses them.
 *   - Appose puts a builder's flags before pixi's subcommand, where pixi refuses
 *     `install --frozen`; PIXI_LOCKED=true, pixi's own variable, makes the
 *     install refuse a lock that does not match its pixi.toml instead.
 *   - Appose rebuilds an environment whenever the builder's settings differ
 *     from those it was built with (its appose.json), the environment
 *     variables included, so every builder here is made by one method with
 *     the same five. Fiji's proxy, when it has one, goes to pixi in the
 *     environment's own .pixi/config.toml, which Appose does not compare.
 *   - pixi's output comes back all at once when it ends, and Appose's own
 *     install progress never fired, so the install's progress is the cache
 *     folder's growth against what a fresh install of that model adds.
 *   - A later build() of an installed environment takes about 0.1 s and
 *     reaches no network, so an installed machine runs offline.
 *   - with Windows' long paths off,
 *     numba under a home of 116 characters stops on FileNotFoundError, its
 *     temporary file 270 characters long. Given its folder with the \\?\
 *     prefix it writes that file and a second worker reads the cache back.
 *     The prefix goes on in the worker's init script and not in the
 *     builder's NUMBA_CACHE_DIR, which Appose compares, so no installed
 *     environment rebuilds.
 *   - past a home of 116 characters
 *     Python's own imports from the environment stop on ModuleNotFoundError
 *     (scipy's deepest module is the home's length plus 143). With \\?\ on
 *     sys.path and on each imported package's __path__ (LONG_IMPORTS), in
 *     the init script, every module, .pyd and DLL after it opens by its
 *     prefixed path, importlib.metadata still reads the versions, and cyto3
 *     segments as it does under a short home, up to a home of 143: past it
 *     Appose's own worker, which Python imports before the init script,
 *     passes 260. pixi run reaches a junction's environment by its real
 *     path, so a test names Python by its path under the home.
 *
 * GPU ROUTES: GPU Cellpose is found and installed by itself, with the CPU
 * always there to fall back on. The CPU environment is always
 * installed, first, so a GPU that fails leaves Cellpose working.
 *   - THE HARDWARE (hardware()): on Windows the display adapters in the
 *     registry (reg query, no administrator rights), each with its name, PCI
 *     ID and driver version; on Linux /sys/class/drm; on a Mac its chip
 *     (sysctl) and macOS version. An NVIDIA card's name, driver and compute
 *     capability come from nvidia-smi, which its driver installs, or with
 *     none its driver from Windows' version of it or Linux's /proc. Its route
 *     is the first of:
 *       rocm  an AMD card on Windows whose architecture AMD's PyTorch for
 *             ROCm 7.2.1 carries (ROCM_WINDOWS, by PCI device ID). Proved on
 *             an RX 7900 XT
 *       cuda  an NVIDIA card under 64-bit Windows or Linux, its driver
 *             CUDA_DRIVER or later and its compute capability CUDA_CC or
 *             more (PyTorch 2.15.0's CUDA 13.2 build). Run on an NVIDIA A100
 *             under Linux, not yet under Windows
 *       mps   an Apple-silicon Mac on macOS MPS_MACOS or later
 *       cpu   anything else, an AMD card on Linux included (not built), with
 *             the card and why in the note
 *     fluoromap.cellpose.hardware, for a test, gives a route and card in
 *     place of the machine's (HARDWARE_PROP).
 *   - HARDWARE THAT COULD NOT BE READ (unread: on a computer at
 *     full load Windows took over 15 s to list the cards, and a run went to
 *     the CPU with no reason given) is not a computer with no card. A command
 *     that does not end is stopped and started again with longer (TRY_S), reg,
 *     nvidia-smi and sysctl alike. Past the last try Cellpose runs on the CPU
 *     and the note says why, for device, so for the record. An answer from
 *     nvidia-smi that never came is not made up from the system's own words
 *     for the card, as it is with no nvidia-smi: the card's name is in THE
 *     TEST's key, and another name would test it again. The answer is not
 *     kept for the session: start always reads the cards again, and the other
 *     commands do once it is UNREAD_KEEP_MS old (readAgain).
 *   - THE CUDA ENVIRONMENTS (cellpose-sam-cuda/, cellpose3-cuda/), pinned in
 *     `Cellpose environments/<model> CUDA/` for Windows and Linux: torch
 *     2.15.0, the CPU's, its CUDA 13.2 build from PyTorch's own index, every
 *     file pinned by URL and SHA-256 in the lock as the CPU's are. The first
 *     downloads about 2.3 GB on Windows (3.3 GB on Linux, NVIDIA's libraries
 *     from PyPI), the second about 300 MB.
 *   - THE MPS ROUTE installs nothing: PyPI's torch for Apple silicon carries
 *     MPS, so the CPU's own environment is the GPU's, its worker started with
 *     the model put on the GPU (Cellpose's own choice of mps), and the test's
 *     files go in a folder of their own (cellpose-sam-mps/). The few
 *     operations MPS lacks run on the CPU (PYTORCH_ENABLE_MPS_FALLBACK).
 *   - THE ROCm ENVIRONMENTS, one per model beside the CPU's (cellpose-sam-
 *     rocm/, cellpose3-rocm/), pinned in `Cellpose environments/<model>
 *     ROCm/`, Windows only. AMD's torch is not on PyPI: its five files
 *     (ROCM_FILES, 1.96 GB) are downloaded by this helper into
 *     <folder>/rocm-7.2.1/, each checked against its SHA-256 as it arrives,
 *     as the weights are, and the pixi.toml names them by the relative path
 *     ../rocm-7.2.1/, so the lock is the same on every machine. pixi records
 *     no SHA-256 for a path, so their checksum is this helper's, taken once as
 *     they arrive (a .sha256 beside each after). They stay: pixi looks for
 *     them on every build(), and refuses the lock without them.
 *     The two environments share AMD's torch through the cache's hard links,
 *     so the second adds about 270 MB. AMD's rocm_sdk_devel is not needed.
 *   - THE TEST (gputest), once after the GPU's environment installs, and again
 *     whenever the route, the card, its driver (macOS, on a Mac) or either
 *     pinned environment changes (the key in fluoromap-gpu-test.txt, in the
 *     GPU's environment, or cellpose-sam-mps/ on a Mac): one
 *     synthetic field (testImage, the same numbers on every machine) is
 *     segmented on the GPU, once to warm it (its first call searches its
 *     kernels, 26 s on a fresh machine), then GPU_TIMED times; then in the
 *     CPU environment once to warm and CPU_TIMED times. The GPU is used only
 *     when its objects agree with the CPU's (F1 at IoU over 0.5 of GPU_AGREE
 *     or more) and its quickest run is GPU_FASTER times faster than the
 *     CPU's or more. Not per run: a run's first GPU call carries 3 s or more
 *     of kernel setup, which a quick test would count against the GPU. The
 *     CPU must find TEST_OBJECTS of its 49 objects or more, or the test
 *     proves nothing and chooses the CPU. The GPU's part has GPU_LIMIT_MS
 *     to finish, its worker killed past it, and a test that never finished
 *     (a GPU that hung the machine, a Fiji closed part way) is found by its
 *     marker (GPU_TESTING) at the next install, which then chooses the CPU
 *     without running it again: gputest runs it again on request.
 *   - THE GPU'S INSTALL never fails the CPU's. One that fails (the network,
 *     the disk, pixi, the test's CPU half) leaves no verdict and is not tried
 *     again in this Fiji session, so a run does not start a 2 GB download
 *     each time. It is tried again in the next session, and after GPU_TRIES
 *     failures for the same key the verdict is cpu, until the key changes.
 *   - The model goes onto the card hardware() found, the CUDA device whose
 *     architecture (AMD's gfx, NVIDIA's compute capability) or name is the
 *     card's (torch numbers an AMD processor's own graphics among them), the
 *     first when none matches; on a Mac, Cellpose's own mps.
 *   - EVERY START picks the GPU's environment when its test passed for the
 *     key as it is now, its GPU load given GPU_LIMIT_MS too. A GPU worker
 *     that does not start, or that loads the model onto the CPU, gives way
 *     to the CPU's. A task that fails in the GPU's worker runs again in the
 *     CPU's (run): when the CPU's succeeds, the CPU stays for the rest of the
 *     Fiji session, unless the GPU's failure was its memory (an image too
 *     large for it), when the next start goes back to the GPU; when the
 *     CPU's fails too, the failure is the task's, the GPU's unless its words
 *     or a dead worker say otherwise. rebuild3d's flows are the GPU worker's
 *     alone, so it fails there with words that say to segment the stack
 *     again. device answers which ran, with its torch, and why the CPU took
 *     over when it did.
 *   - fluoromap.cellpose.device, a Java property, set to cpu keeps the GPU
 *     out (no GPU install, no GPU start), or to gpu uses an installed GPU
 *     environment whatever its test said: for tests, not the operator.
 *   - ROCm's kernel caches, MIOpen's and comgr's, go under cache/miopen, and
 *     CUDA's under cache/cuda (the GPU worker's init script), not the home's
 *     .miopen, %LOCALAPPDATA%\comgr or .nv, so the install stays one folder.
 *
 * Commands, in fluoromap.cellpose.args, | between fields (image IDs are the
 * macro's getImageID, negative; root is the root the main menu passes):
 *   hardware
 *     -> OK|<route>|<vendor>|<card>|<driver>|<architecture>|<why not the GPU>
 *     what hardware() found (GPU ROUTES, above), - for a field it has none of
 *   status|<root>|<model>
 *     -> OK|ready, or OK|install|<MB to download>   (no network, no worker)
 *     install when the CPU's environment or weights are missing, or when the
 *     machine has a GPU route whose environment is not installed and tested
 *     for the key
 *   runs|<root>|<model>
 *     -> OK|<gpu, cpu, undecided or none>|<the card, or why the CPU, or ->
 *     what the model's next run is on, for the main menu's cards (no network,
 *     no worker): none when status would install the CPU's environment or
 *     weights, undecided when they are installed and the GPU still has to be
 *     installed and tested, or when the graphics cards could not be read, with
 *     why in the card's place, since the next run reads them again
 *   forget
 *     -> OK|<the card>, or CPU|<why>   no card a GPU route can use (OK|- when
 *     the cards could not be read: the next run reads them again)
 *     every model's GPU test verdict, on every route, with what failed this
 *     session, and the hardware read again, so the next run tests the card it
 *     finds. The environments stay
 *   clear
 *     -> OK|<folders deleted>, or
 *        LEFT|<files>                  Cellpose is gone, but for these files
 *        INUSE|<folder>                nothing deleted (CLEARING, below)
 *   install|<root>|<model>|<step row>
 *     -> OK|installed|<seconds>, or
 *        NONET|<what failed>          no internet, or a proxy that refused
 *        NOSPACE|<MB needed>|<MB free>
 *     The step list's row <step row> (fluoromap.steps.row<k>, -1 for none) is
 *     posted running with the stage and how far it has got, and the ImageJ
 *     status bar says the same; the macro posts the row done. NONET and
 *     NOSPACE are the CPU's alone: the GPU's install and test never fail it
 *     (THE GPU'S INSTALL, above). An install|0 is the GPU's test alone
 *   gputest|<root>|<model>[|<step row>]
 *     -> OK|<gpu or cpu>|<GPU s>|<CPU s>|<F1>|<why>
 *     the GPU test again (THE TEST, above), its verdict written for the key
 *   start|<root>|<model>[|<step row>]
 *     -> OK|<weights>|<SHA-256>|<cellpose>|<torch>|<python>|<device>|<threads>
 *     starts the worker (about 6 s, 15 to 30 s the very first time) and loads
 *     the model, once a session; the fields are for the Segmentation record.
 *     The device is CPU, or GPU and the card's name
 *   device
 *     -> OK|<device>|<why the CPU took over, or ->|<torch>
 *     the device the worker runs on now, after any fall back to the CPU, and
 *     that environment's torch (none and - before a start)
 *   segment|<image>|<channel>|<nucleus channel or 0>|<diameter px>|<mask>|<labels or 0>[|<step row>[|<more channels>]]
 *     -> OK|<objects>|<seconds>|<diameter used>|<network s>|<building s>
 *     the channels of the image's first slice and frame (1-based C), as the
 *     image holds them (8, 16 or 32-bit), to Cellpose with its defaults: flow
 *     threshold 0.4, cell probability 0, minimum size 15 px. Both models take
 *     the diameter given. Cellpose-SAM runs at its native scale on 0, and
 *     cyto3 takes its size model's estimate on this image on 0. A diameter
 *     rescales the image by 30 / diameter. The mask (8-bit, the image's size, 0
 *     for none) gets 255 on every object and 0 elsewhere, with one-pixel lines between
 *     touching objects, by Seeded split's rule: a pixel of label a with an
 *     8-neighbour of a higher label b is background. The labels image, when
 *     given (16-bit, the image's size), gets the labels themselves
 *   size|<image>|<channel>|<nucleus channel or 0>[|<step row>[|<more channels>]]
 *     -> OK|<diameter px>|<seconds>|<network s>|<building s>
 *     the typical object on one image: for
 *     cyto3 its size model's estimate, 0 when its pass finds nothing (Cellpose 3
 *     answers its default, 30, there, which reads as a
 *     measurement); for Cellpose-SAM the median equivalent diameter of the
 *     objects a pass at a third of the scale finds (diameter 90), or a second
 *     at an eighth (240) when its objects are 350 px or more and cover more of
 *     the picture, 0 with none. Image processing decides the run's one scale
 *     from it
 *     THE OPTIONAL SECOND PASS is these two on the nucleus
 *     channel alone, by the same model: size with 0 for the nucleus channel, and
 *     segment with 0 for it and 0 for the mask, the labels alone. cyto3 and not
 *     Cellpose 3's nuclei model: on HeLaCytoNuc's hand-drawn nuclei, 30 fields,
 *     cyto3 F1 0.893, cpsam 0.888, the nuclei model 0.802, whose misses cost
 *     the no-nucleus rule 292 of 2227 cells to cyto3's 21
 *   segment3d|<z stack>|<labels stack>|<diameter px>|<anisotropy>|<smoothing>|<key>[|<step row>]
 *     -> OK|<objects>|<seconds>|<diameter used>|<network s>|<building s>
 *     a z stack in 3D (Z STACKS, below): one channel, one frame, two planes or
 *     more, as it holds them; the labels stack (16-bit, its size) gets the
 *     objects. The diameter as segment's, but cyto3 needs one over 0 (its size
 *     model reads one plane). The anisotropy is the z step over the pixel. The
 *     smoothing is the flows' Gaussian sigma in voxels, one for every axis or
 *     z,y,x, 0 for none. The key names the stack for rebuild3d
 *   rebuild3d|<labels stack>|<smoothing>|<key>[|<step row>]
 *     -> segment3d's answer, its network 0 s
 *     the objects of the stack segment3d last ran, at another smoothing, from
 *     its kept flows, with no network: ERROR when the flows kept are not the
 *     key's, or none are
 *   stop
 *     -> OK|stopped
 * Anything else wrong answers ERROR|<why>, and the macro stops on it.
 *
 * CLEARING, for a bad install,
 * deletes both models' environments on every route, the weights, AMD's files
 * and the cache. THE CACHE GOES TOO, though Nellie and cp_measure share it: the
 * environments are hard links into it, so a file spoiled in one is spoiled in
 * the other and an install from it would bring it back. Those two still start
 * without it and with no network. Their environments, and Appose's
 * pixi, are left alone. EVERY FOLDER IS RENAMED BEFORE ANY IS DELETED: Windows
 * refuses to rename a folder with a file open in it, so a Cellpose running in
 * another Fiji stops the clearing with everything put back, not half deleted.
 * A folder left part deleted keeps its new name (GONE), which nothing reads,
 * and the next clear deletes the rest. A junction or a link is removed, never
 * what it points to.
 *
 * THE STEP ROW, the field after start's, segment's, size's, segment3d's and
 * rebuild3d's own, is optional: given, the step list's row <step row> gets a
 * clock while Cellpose works (THE CLOCK, below); -2 puts the clock on ImageJ's
 * status bar instead, for a program with no step list (STATUS_ROW); left out,
 * or -1, nothing is posted, as before it was added.
 *
 * Z STACKS (Many nuclei 3D's Cellpose): segment3d runs
 * Cellpose's true 3D (do_3D: the stack stretched in z by the anisotropy, the
 * network over it three ways, xy, xz and yz, its flows averaged), with the
 * defaults segment uses. Not stitched planes, which on the embryo crop merged
 * nuclei stacked in z. The smoothing is not eval's flow3D_smooth, which
 * Cellpose 3 takes as one sigma for every axis: the helper asks eval for the
 * flows alone (compute_masks False), smooths them itself, sigma per axis, so
 * a length in microns can be the same on every axis of any stack, and builds
 * the objects with the model's own _compute_masks (BUILD3D). One sigma on
 * every axis gives eval's own objects. The flows stay in the worker (fm3,
 * four float32 numbers a voxel) until the next segment3d lets them go, so a
 * new smoothing rebuilds the objects without the network (the answer's
 * times say how the two halves share the time). Memory and time grow with
 * the stretched stack: about 6 min on the CPU for 128 x 128 x 40 at
 * anisotropy 5 (Cellpose-SAM).
 *
 * MORE CHANNELS (Cellpose-SAM can take more channels as a
 * hint), the last field of segment and size, optional, after the step row:
 * further channels (1-based C, comma between, "0" or nothing for none) that
 * Cellpose reads beside the channel and the nucleus channel, after them in
 * that order. The objects are still outlined on the channel's cells, and the
 * others are hints. Cellpose-SAM alone takes them, 3 channels in all
 * (mostChannels), from the installed Cellpose's own source: Cellpose 4's
 * patch layer takes three, any order; fewer weigh as zeros, more are cut to
 * the first three with a warning. cyto3 takes none: Cellpose 3 refuses any
 * count but 2 for its built-in models, and reads the second as nuclei, so a
 * hint there would be read as a nucleus channel. A command past its model's
 * count, naming a channel twice, or giving cyto3 one, answers ERROR rather
 * than letting Cellpose drop or misread one.
 *
 * THE TIMES, to say where a long run's time went,
 * the last three fields of segment's and size's
 * answers: the seconds Cellpose's eval took, then the two halves inside it,
 * its network (_run_net) and its building of the objects from the network's
 * flows (_compute_masks). The load wraps both methods of the model (TIMED),
 * each adding its seconds to the model's _fm_s, which every segment and size
 * clears and reads; Cellpose's own code runs unchanged inside. A call can run
 * the network more than once: cyto3's size model runs it to guess the size,
 * then segments at the guess. The rest of the seconds is Cellpose's
 * normalising and the copies in and out.
 *
 * HOW A MACRO REACHES IT (IJM Book of Laws, "Compiled speed from a macro, with nothing
 * to install"): one CompiledLoad line keeps one instance in ImageJ's property
 * store as fluoromap.cellpose.obj; a call puts the command in
 * fluoromap.cellpose.args, cleared as it is read, and asks the store for the
 * instance, whose toString() runs it. The worker lives on the instance, so it
 * lasts the Fiji session.
 *
 * NO ARRAY SUBSCRIPTS IN THE PIXEL LOOPS (render, labelsOut, labelsAt): under
 * @CompileStatic Groovy 4 compiles a[i] to an INVOKEDYNAMIC. The loops read
 * through IntBuffer.get and write through ImageProcessor.set. Every method
 * under 8000 bytes of bytecode.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.IJ
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.process.ImageProcessor
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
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
class FluoroMapCellpose {

	static final String ARGS = "fluoromap.cellpose.args"
	static final String STEP_ROW = "fluoromap.steps.row"
	static final String MARKER = "fluoromap-installed.txt"
	static final long MB = 1048576L

	/* One model: its environment folder (here and in the repository), what a
	 * fresh install adds to the cache, and its weights, each pinned by size
	 * and SHA-256. Cellpose-SAM's are the Hugging Face repository at one
	 * revision, so the URL cannot move under the pin.
	 */
	static class Model {
		String key, label, envDir, source, weights
		long freshCache
		List<Weight> files = []
	}
	static class Weight {
		String name, url, sha
		long size
	}

	static Model sam() {
		Model m = new Model(key: "sam", label: "Cellpose-SAM", envDir: "cellpose-sam", source: "Cellpose-SAM",
			weights: "cpsam", freshCache: 1080L * MB)
		m.files << new Weight(name: "cpsam", size: 1233587898L,
			url: "https://huggingface.co/mouseland/cellpose-sam/resolve/7c61431b5fbb078f3296754bd15d9f51b320f837/cpsam",
			sha: "e1440429eb384f95afe32bcba6510f90d518eaedc917ede549bed6804004abe2")
		return m
	}
	static Model cyto3() {
		Model m = new Model(key: "cyto3", label: "cyto3", envDir: "cellpose3", source: "cyto3",
			weights: "cyto3", freshCache: 1100L * MB)
		m.files << new Weight(name: "cyto3", size: 26566255L, url: "https://www.cellpose.org/models/cyto3",
			sha: "2dc3087a8abd7da46d1ab0ddd5824639933cc3ff63b382af3fa1939a392db93c")
		m.files << new Weight(name: "size_cyto3.npy", size: 3627L, url: "https://www.cellpose.org/models/size_cyto3.npy",
			sha: "87f91feb48019b4dfb0400e7bbb89aca5873368686815aa7b4431c0faee97fc5")
		return m
	}
	static Model model(String key) {
		if (key == "sam") return sam()
		if (key == "cyto3") return cyto3()
		throw new IllegalArgumentException("no model " + key)
	}

	// The worker, kept for the session: one at a time, for the model it loaded
	Service service = null
	String serviceModel = ""
	// Which environment the worker runs in, the device its model is on, and why the CPU took over
	boolean serviceGpu = false
	String serviceDevice = ""
	String serviceTorch = ""
	String deviceNote = ""
	// The root the worker was started from, for a fall back to the CPU mid-run
	String serviceRoot = ""
	// A GPU that failed this session is not tried again until Fiji restarts
	boolean gpuBroken = false
	boolean loadingGpu = false
	// A model is being loaded, so run neither wakes the worker nor limits the task
	boolean loading = false
	// The worker's first lines failed (keep)
	volatile boolean initFailed = false
	volatile String initWhy = ""
	// The pixels the next task works on, for a GPU's limit (gpuLimit)
	double taskPx = 0.0d
	List<String> workerLines = Collections.synchronizedList(new ArrayList<String>())

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP Cellpose (no arguments set)"
		System.clearProperty(ARGS)
		return answer(a)
	}

	// One command's answer. The main menu calls it by name, so it never sets ARGS, which is a macro's
	String answer(String a) {
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "start") readAgain(0L)
			else if (t[0] in ["hardware", "status", "runs", "install", "gputest"]) readAgain(UNREAD_KEEP_MS)
			if (t[0] == "hardware" && t.length == 1) return hardwareAnswer(hardware())
			if (t[0] == "device" && t.length == 1) return "OK|" + (service == null ? "none" : serviceDevice) + "|" + dash(deviceNote) +
				"|" + (service == null ? "-" : dash(serviceTorch))
			if (t[0] == "gputest" && (t.length == 3 || t.length == 4)) return gputest(t[1], model(t[2]), rowOf(t, 3))
			if (t[0] == "status" && t.length == 3) return status(t[1], model(t[2]))
			if (t[0] == "runs" && t.length == 3) return runs(t[1], model(t[2]))
			if (t[0] == "forget" && t.length == 1) return forget()
			if (t[0] == "clear" && t.length == 1) return clear()
			if (t[0] == "install" && t.length == 4) return install(t[1], model(t[2]), num(t[3]))
			if (t[0] == "start" && (t.length == 3 || t.length == 4)) return start(t[1], model(t[2]), rowOf(t, 3))
			if (t[0] == "segment" && t.length >= 7 && t.length <= 9)
				return segment(num(t[1]), num(t[2]), num(t[3]), moreOf(t, 8), Double.parseDouble(t[4].trim()), num(t[5]), num(t[6]), rowOf(t, 7))
			if (t[0] == "size" && t.length >= 4 && t.length <= 6) return size(num(t[1]), num(t[2]), num(t[3]), moreOf(t, 5), rowOf(t, 4))
			if (t[0] == "segment3d" && (t.length == 7 || t.length == 8))
				return segment3d(num(t[1]), num(t[2]), Double.parseDouble(t[3].trim()), Double.parseDouble(t[4].trim()),
					smoothOf(t[5]), t[6], rowOf(t, 7))
			if (t[0] == "rebuild3d" && (t.length == 4 || t.length == 5)) return rebuild3d(num(t[1]), smoothOf(t[2]), t[3], rowOf(t, 4))
			if (t[0] == "stop") { stop(); return "OK|stopped" }
			return "ERROR|no command, or the wrong number of fields: [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + firstLine(e)
		}
	}

	static int num(String s) { return (int) Double.parseDouble(s.trim()) }

	// The optional step row at field i, -1 without it
	static int rowOf(String[] t, int i) { return t.length > i ? num(t[i]) : -1 }

	// The optional more channels at field i, comma between: none without it, or for "" or "0"
	static int[] moreOf(String[] t, int i) {
		if (t.length <= i) return new int[0]
		String s = t[i].trim()
		if (s == "" || s == "0") return new int[0]
		String[] p = s.split(",", -1)
		int[] out = new int[p.length]
		for (int k = 0; k < p.length; k++) out[k] = num(p[k])
		return out
	}

	// The flow smoothing's sigmas, z, y, x in voxels (Z STACKS, above): one for all three, or three
	static double[] smoothOf(String s) {
		String[] p = s.split(",", -1)
		if (p.length != 1 && p.length != 3) throw new IllegalArgumentException("the smoothing is one sigma, or three: z,y,x")
		double[] out = new double[3]
		for (int k = 0; k < 3; k++) {
			double v = Double.parseDouble(p[p.length == 1 ? 0 : k].trim())
			if (!(v >= 0.0d) || Double.isInfinite(v)) throw new IllegalArgumentException("a smoothing sigma is 0 or more: " + s)
			out[k] = v
		}
		return out
	}

	// How many channels a model reads in all (MORE CHANNELS, above): cyto3's two are the channel and nuclei
	static int mostChannels(String key) { return key == "sam" ? 3 : 2 }

	// A failure's first line: this helper's own in its words alone, any other with its kind
	static String firstLine(Throwable e) {
		String s = e instanceof IllegalStateException && e.getMessage() != null ? e.getMessage() : e.toString()
		int n = s.indexOf('\n')
		return (n < 0 ? s : s.substring(0, n)).replace('|', '/')
	}

	// ---- where things are -------------------------------------------------

	static File home() { return new File(Environments.apposeEnvsDir(), "fluoromap") }
	static File envOf(Model m) { return new File(home(), m.envDir) }
	static File models() { return new File(home(), "models") }
	static File cache() { return new File(home(), "cache") }

	// The pinned manifest and lock: the repository's Shared scripts, or an
	// installation's lib/FluoroMAP, whichever holds them
	static File sourceOf(String root, Model m) {
		File a = new File(root, "Shared scripts/Cellpose environments/" + m.source)
		if (new File(a, "pixi.lock").isFile()) return a
		File b = new File(IJ.getDirectory("imagej"), "lib/FluoroMAP/Cellpose environments/" + m.source)
		if (new File(b, "pixi.lock").isFile()) return b
		throw new IllegalStateException("FluoroMAP's files for installing Cellpose are missing from " + a + ". Update FluoroMAP in Fiji")
	}

	static String sha256(byte[] b) {
		MessageDigest md = MessageDigest.getInstance("SHA-256")
		return hex(md.digest(b))
	}
	static String hex(byte[] d) {
		StringBuilder sb = new StringBuilder()
		for (byte x : d) sb.append(String.format("%02x", x))
		return sb.toString()
	}

	// What the installed environment must have been built from
	static String pinOf(File src) {
		byte[] toml = new File(src, "pixi.toml").bytes
		byte[] lock = new File(src, "pixi.lock").bytes
		return sha256(toml) + " " + sha256(lock)
	}

	/* THE ONE BUILDER. Appose compares these settings with the ones the
	 * environment was built with and rebuilds on any difference, so install
	 * and start must make it the same way.
	 */
	static PixiBuilder builder(File src, Model m) {
		return builder(src, envOf(m))
	}

	static PixiBuilder builder(File src, File env) {
		File c = cache()
		return Appose.pixi().content(new File(src, "pixi.toml").getText("UTF-8")).base(env)
			.env("PIXI_CACHE_DIR", new File(c, "pixi").absolutePath)
			.env("RATTLER_CACHE_DIR", new File(c, "rattler").absolutePath)
			.env("UV_CACHE_DIR", new File(c, "uv").absolutePath)
			.env("NUMBA_CACHE_DIR", new File(c, "numba").absolutePath)
			.env("PIXI_LOCKED", "true")
	}

	static boolean weightReady(Weight w) {
		return weightReady(models(), w)
	}

	static boolean weightReady(File dir, Weight w) {
		File f = new File(dir, w.name)
		File s = new File(dir, w.name + ".sha256")
		if (!f.isFile() || f.length() != w.size || !s.isFile()) return false
		return s.getText("UTF-8").trim() == w.sha
	}

	static boolean weightsReady(Model m) {
		for (Weight w : m.files) if (!weightReady(w)) return false
		return true
	}

	static boolean envReady(String root, Model m) {
		return envReady(envOf(m), sourceOf(root, m))
	}

	static boolean envReady(File env, File src) {
		File mk = new File(env, MARKER)
		if (!mk.isFile()) return false
		return mk.getText("UTF-8").trim() == pinOf(src)
	}

	// ---- the GPU (GPU ROUTES, above) ------------------------------------------

	static final String DEVICE_PROP = "fluoromap.cellpose.device"
	static final String GPU_TEST = "fluoromap-gpu-test.txt"
	// THE TEST's bars and its runs (GPU ROUTES, above)
	static final double GPU_AGREE = 0.98d
	static final double GPU_FASTER = 1.5d
	static final int GPU_TIMED = 3
	static final int CPU_TIMED = 2
	static final int TEST_PX = 384
	// Of the test field's 49 objects, the fewest the CPU's run may find for the test to count
	static final int TEST_OBJECTS = 40
	// The longest the test's GPU half, or a start's GPU load, may take before its worker is killed
	static final long GPU_LIMIT_MS = 300000L
	// Beside the verdict while the test runs: one still there at an install is a test that never finished
	static final String GPU_TESTING = "fluoromap-gpu-testing.txt"
	// The GPU's failed installs for one key before its verdict is cpu, and their count's file
	static final int GPU_TRIES = 3
	static final String GPU_TRIED = "fluoromap-gpu-install.txt"
	// Models whose GPU install failed in this Fiji session, with why, not tried again until Fiji restarts
	static final Map<String, String> GPU_SKIPPED = new java.util.concurrent.ConcurrentHashMap<String, String>()

	/* AMD's PyTorch for Windows, ROCm 7.2.1 (repo.radeon.com), downloaded here
	 * and installed from here (GPU ROUTES, above). Its rocm_sdk_libraries_custom
	 * wheel carries kernels for gfx1100, 1101, 1102, 1150, 1151, 1200 and 1201.
	 */
	static final String ROCM_DIR = "rocm-7.2.1"
	static final String ROCM_URL = "https://repo.radeon.com/rocm/windows/rocm-rel-7.2.1/"
	static List<Weight> rocmFiles() {
		List<Weight> l = []
		l << new Weight(name: "rocm-7.2.1.tar.gz", size: 15940L, url: ROCM_URL + "rocm-7.2.1.tar.gz",
			sha: "9084902eaa69213a00a90784ad89e6e5fe73c702df0cc6cc3a70d777c7a6142b")
		l << new Weight(name: "rocm_sdk_core-7.2.1-py3-none-win_amd64.whl", size: 644793492L,
			url: ROCM_URL + "rocm_sdk_core-7.2.1-py3-none-win_amd64.whl",
			sha: "f68989d48df71cbfc3cb68bf705dc37c0f56e9666feddb59a1a0f5ff7539fe1c")
		l << new Weight(name: "rocm_sdk_libraries_custom-7.2.1-py3-none-win_amd64.whl", size: 489964648L,
			url: ROCM_URL + "rocm_sdk_libraries_custom-7.2.1-py3-none-win_amd64.whl",
			sha: "c7fe0b0731af8896093ff69e11496830d3cb6a4aed73e895c60b7cbdc200be92")
		l << new Weight(name: "torch-2.9.1+rocm7.2.1-cp312-cp312-win_amd64.whl", size: 821065907L,
			url: ROCM_URL + "torch-2.9.1%2Brocm7.2.1-cp312-cp312-win_amd64.whl",
			sha: "e88bf270163b48f7f27f7ea3db5ffb3be4ba107301933022bcb3c6ddedfeeabb")
		l << new Weight(name: "torchvision-0.24.1+rocm7.2.1-cp312-cp312-win_amd64.whl", size: 1863312L,
			url: ROCM_URL + "torchvision-0.24.1%2Brocm7.2.1-cp312-cp312-win_amd64.whl",
			sha: "b5c34d76a2f01fb97e1e0f224bd97fc3a58ec1ee1ef2376af2d72086e9aca34c")
		return l
	}
	// What the first ROCm environment adds to the cache (AMD's torch unpacked, Python, Cellpose); the second about 270 MB
	static final long ROCM_FRESH = 5300L * MB

	/* The PCI device IDs (AMD, vendor 1002) of the cards whose architecture
	 * AMD's wheel carries, from the PCI ID database: Navi 31 (gfx1100), Navi 32
	 * (gfx1101), Navi 33 (gfx1102), Strix (gfx1150), Strix Halo (gfx1151),
	 * Navi 44 (gfx1200) and Navi 48 (gfx1201). Only the RX 7900 XT is proved;
	 * THE TEST decides for each machine. Krackan (gfx1152) and
	 * older cards are not carried.
	 */
	static final Map<String, String> ROCM_WINDOWS = [
		"7448": "gfx1100", "7449": "gfx1100", "744A": "gfx1100", "744B": "gfx1100", "744C": "gfx1100", "745E": "gfx1100",
		"7460": "gfx1101", "7461": "gfx1101", "7470": "gfx1101", "747E": "gfx1101",
		"73F0": "gfx1102", "7480": "gfx1102", "7483": "gfx1102", "7487": "gfx1102", "7489": "gfx1102", "748B": "gfx1102",
		"7499": "gfx1102", "749F": "gfx1102",
		"150E": "gfx1150", "1586": "gfx1151",
		"7590": "gfx1200", "7550": "gfx1201", "7551": "gfx1201"
	] as Map<String, String>

	static class Card {
		String vendor = "", name = "", pci = "", driver = "", arch = ""
	}
	static class Hardware {
		String route = "cpu"
		Card card = null
		String note = ""
		List<Card> cards = []
		// The cards could not be read, so the CPU route is not the machine's answer (note says why)
		boolean unread = false
	}

	static Hardware HW = null
	// When HW was read
	static long HW_AT = 0L
	// How long hardware that could not be read is kept: a run's status and install, and the menu's two cards, share one answer
	static final long UNREAD_KEEP_MS = 60000L

	static synchronized Hardware hardware() {
		if (HW == null) {
			HW = detect()
			HW_AT = System.currentTimeMillis()
		}
		return HW
	}

	/* Hardware that could not be read, and was tried ageMs ago or longer, is
	 * read again when next asked for. Only as a command begins (answer), so
	 * the route never changes part way through one.
	 */
	static synchronized void readAgain(long ageMs) {
		if (HW != null && HW.unread && System.currentTimeMillis() - HW_AT >= ageMs) HW = null
	}

	static Hardware unreadHardware(String why) {
		Hardware hw = new Hardware()
		hw.unread = true
		hw.note = why
		return hw
	}

	/* THE CUDA ROUTE's bars: PyTorch 2.15.0's CUDA 13.2 build needs an NVIDIA
	 * driver of CUDA_DRIVER or later and a card of compute capability CUDA_CC
	 * or more (Turing on). A card short of either is named, with why, and runs
	 * on the CPU, before 2 GB is downloaded for nothing. A driver or capability
	 * that cannot be read is left to THE TEST.
	 */
	static final int CUDA_DRIVER = 580
	static final double CUDA_CC = 7.5d
	// THE MPS ROUTE's bar: torch 2.15's Mac wheels need macOS 14 or later
	static final int MPS_MACOS = 14
	// For a test, a route given in place of the machine's: <route>|<vendor>|<card>|<driver>|<architecture>
	static final String HARDWARE_PROP = "fluoromap.cellpose.hardware"

	static Hardware detect() {
		String given = System.getProperty(HARDWARE_PROP, "").trim()
		if (given != "") return givenHardware(given)
		String os = System.getProperty("os.name", "").toLowerCase()
		String arch = System.getProperty("os.arch", "").toLowerCase()
		List<Card> cards
		try {
			if (windows()) cards = windowsCards()
			else if (os.contains("linux")) cards = linuxCards()
			else if (os.contains("mac")) cards = macCards(arch, System.getProperty("os.version", ""))
			else cards = new ArrayList<Card>()
			nvidiaDetails(cards)
		} catch (TimeoutException ignored) {
			return unreadHardware(LATE)
		} catch (Throwable e) {
			return unreadHardware("this computer's graphics cards could not be read: " + firstLine(e))
		}
		return choose(cards, windows(), os.contains("linux"), arch == "amd64" || arch == "x86_64")
	}

	// The route for these cards on this system: rocm, then cuda, then mps (THE HARDWARE, in GPU ROUTES, above)
	static Hardware choose(List<Card> cards, boolean win, boolean linux, boolean x64) {
		Hardware hw = new Hardware()
		hw.cards = cards
		boolean nvidia = false
		for (Card c : hw.cards) if (c.vendor == "NVIDIA" && x64 && (win || linux) && cudaWhyNot(c) == "") nvidia = true
		// 1. An AMD card AMD's Windows wheel carries. Graphics built into a processor
		// (Strix, Strix Halo) come after an NVIDIA card in the same laptop
		for (Card c : hw.cards) {
			if (win && c.vendor == "AMD" && ROCM_WINDOWS.containsKey(c.pci)
					&& !(nvidia && ROCM_WINDOWS.get(c.pci).startsWith("gfx115"))) {
				c.arch = ROCM_WINDOWS.get(c.pci)
				hw.route = "rocm"
				hw.card = c
				return hw
			}
		}
		// 2. An NVIDIA card PyTorch's CUDA 13.2 runs on, under 64-bit Windows or Linux on x86-64
		Card nv = null
		String nvWhy = ""
		for (Card c : hw.cards) {
			if (c.vendor != "NVIDIA") continue
			String why = x64 && (win || linux) ? cudaWhyNot(c) : "an NVIDIA GPU can be used only on 64-bit Windows and Linux"
			if (why == "") {
				hw.route = "cuda"
				hw.card = c
				return hw
			}
			if (nv == null) {
				nv = c
				nvWhy = why
			}
		}
		// 3. Apple silicon, macOS 14 or later
		for (Card c : hw.cards) {
			if (c.vendor != "Apple") continue
			hw.card = c
			String why = mpsWhyNot(c)
			if (why == "") hw.route = "mps"
			else hw.note = why
			return hw
		}
		if (nv != null) {
			hw.card = nv
			hw.note = nvWhy
			return hw
		}
		for (Card c : hw.cards) {
			if (c.vendor == "AMD" && !win) {
				hw.card = c
				hw.note = "FluoroMAP cannot use an AMD GPU on Linux yet"
				return hw
			}
		}
		hw.note = hw.cards.isEmpty() ? "no graphics card was found" : "this computer's graphics card is not one FluoroMAP can use"
		return hw
	}

	// HARDWARE_PROP's route and card, for a test on a machine without that card
	static Hardware givenHardware(String given) {
		String[] g = given.split("\\|", -1)
		Hardware hw = new Hardware()
		hw.route = g[0].trim()
		hw.card = new Card(vendor: g.length > 1 ? g[1] : "", name: g.length > 2 ? g[2] : "", driver: g.length > 3 ? g[3] : "",
			arch: g.length > 4 ? g[4] : "", pci: "given")
		hw.cards << hw.card
		hw.note = "given by " + HARDWARE_PROP
		return hw
	}

	// Why an NVIDIA card cannot take the CUDA route, or "" when it can (or cannot be told)
	static String cudaWhyNot(Card c) {
		int major = leadingInt(c.driver)
		if (major > 0 && major < CUDA_DRIVER)
			return "its NVIDIA driver (" + c.driver + ") is too old. Update it to " + CUDA_DRIVER + " or later to use the GPU"
		double cc = 0.0d
		try { cc = c.arch == "" ? 0.0d : Double.parseDouble(c.arch) } catch (NumberFormatException ignored) { }
		if (cc > 0.0d && cc < CUDA_CC)
			return "this NVIDIA card is too old for Cellpose to use"
		return ""
	}

	// Why a Mac cannot take the MPS route, or ""
	static String mpsWhyNot(Card c) {
		if (c.arch != "mps") return "Cellpose cannot use the GPU of an Intel Mac"
		int major = leadingInt(c.driver.replace("macOS ", ""))
		if (major > 0 && major < MPS_MACOS) return "using the GPU needs macOS " + MPS_MACOS + " or later, and this Mac has " + c.driver
		return ""
	}

	// The number a text starts with, 0 for none
	static int leadingInt(String s) {
		java.util.regex.Matcher mt = (s ?: "") =~ /^\s*([0-9]+)/
		return mt.find() ? Integer.parseInt(mt.group(1)) : 0
	}

	/* A Mac's one GPU: Apple silicon (os.arch aarch64) by its chip's name
	 * (sysctl), its driver the macOS version, its architecture mps
	 */
	static List<Card> macCards(String arch, String macos) {
		List<Card> out = []
		if (arch == "aarch64" || arch == "arm64") {
			String chip = null
			try {
				chip = runText(["sysctl", "-n", "machdep.cpu.brand_string"])
			} catch (TimeoutException e) {
				throw e
			} catch (Throwable ignored) {
			}
			chip = chip == null || chip.trim() == "" ? "Apple silicon" : chip.trim()
			out << new Card(vendor: "Apple", name: chip, driver: "macOS " + macos, arch: "mps", pci: "-")
		} else {
			out << new Card(vendor: "Apple", name: "Intel Mac", driver: "macOS " + macos, arch: "", pci: "-")
		}
		return out
	}

	/* NVIDIA's cards filled in from nvidia-smi, which its driver installs on
	 * Windows and Linux: the name, the driver as NVIDIA numbers it (581.29) and
	 * the compute capability (8.9). With no nvidia-smi, the driver comes from
	 * Windows' version of it or Linux's /proc, and the capability is unknown.
	 * One that never answers leaves the hardware unread (above).
	 */
	static void nvidiaDetails(List<Card> cards) {
		boolean any = false
		for (Card c : cards) if (c.vendor == "NVIDIA") any = true
		if (!any) return
		String smi = null
		try {
			smi = runText(["nvidia-smi", "--query-gpu=name,driver_version,compute_cap,pci.device_id", "--format=csv,noheader"])
		} catch (TimeoutException e) {
			throw e
		} catch (Throwable ignored) {
		}
		if (smi != null) nvidiaSmiApply(cards, smi)
		for (Card c : cards) {
			if (c.vendor != "NVIDIA") continue
			if (windows() && c.driver ==~ /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/) c.driver = nvidiaFromWindows(c.driver)
			if (!windows() && c.driver == "") c.driver = linuxNvidiaDriver()
		}
	}

	/* nvidia-smi's lines, "NVIDIA GeForce RTX 4070, 581.29, 8.9, 0x278610DE",
	 * onto every card of the same PCI device ID (the ID's first four digits),
	 * or onto the NVIDIA cards in order when none matches. The ID is the
	 * model's, so one line holds for all of its cards: a cluster lists to a job
	 * only the card it was given, while the system lists every card (four
	 * A100s, one listed, on one system tested)
	 */
	static void nvidiaSmiApply(List<Card> cards, String smi) {
		List<Card> nv = []
		for (Card c : cards) if (c.vendor == "NVIDIA") nv << c
		int next = 0
		for (String line : smi.split("\r?\n")) {
			String[] f = line.split(",")
			if (f.length < 4) continue
			String dev = f[3].trim().toUpperCase().replace("0X", "")
			dev = dev.length() >= 4 ? dev.substring(0, 4) : dev
			List<Card> hits = []
			for (Card c : nv) if (c.pci.toUpperCase() == dev) hits << c
			if (hits.isEmpty() && next < nv.size()) hits << nv.get(next)
			next++
			for (Card hit : hits) {
				hit.name = f[0].trim()
				hit.driver = f[1].trim()
				hit.arch = f[2].trim().replace("[N/A]", "")
			}
		}
	}

	// Windows' version of an NVIDIA driver (32.0.15.8129) as NVIDIA numbers it (581.29): the last five digits
	static String nvidiaFromWindows(String v) {
		String[] p = v.split("\\.")
		if (p.length != 4) return v
		String d = p[2] + p[3]
		if (d.length() < 5) return v
		d = d.substring(d.length() - 5)
		return Integer.parseInt(d.substring(0, 3)) + "." + d.substring(3)
	}

	// Linux's NVIDIA driver from its kernel module's version, "" when it is not loaded
	static String linuxNvidiaDriver() {
		File f = new File("/proc/driver/nvidia/version")
		return f.isFile() ? linuxNvidiaDriverOf(f.getText("UTF-8")) : ""
	}

	// "NVRM version: NVIDIA UNIX x86_64 Kernel Module  580.65.06  ..." (or "Open Kernel Module for x86_64") to 580.65.06
	static String linuxNvidiaDriverOf(String text) {
		java.util.regex.Matcher mt = text =~ /Kernel Module(?:\s+for\s+\S+)?\s+([0-9]+\.[0-9.]+)/
		return mt.find() ? mt.group(1) : ""
	}

	static String vendorOf(String ven) {
		String v = ven.toUpperCase()
		if (v == "1002") return "AMD"
		if (v == "10DE") return "NVIDIA"
		if (v == "8086") return "Intel"
		return v
	}

	// The seconds a command that reads the hardware is given, one number a try
	static final List<Long> TRY_S = [15L, 30L, 60L]
	// Why the CPU, when the last try ran out too: the record's words and the menu's
	static final String LATE = "this computer's graphics cards could not be read in time"

	/* A command's whole output, or null when it fails. One that does not end in
	 * time is started again with longer, and past the last try it throws, so a
	 * computer too busy to answer never reads as one with no card.
	 */
	static String runText(List<String> cmd) {
		for (int i = 0; i < TRY_S.size(); i++) {
			if (i > 0) IJ.showStatus("Cellpose: reading the graphics cards again, try " + (i + 1) + " of " + TRY_S.size())
			try {
				String text = runOnce(cmd, TRY_S.get(i).longValue())
				if (i > 0) IJ.showStatus("")
				return text
			} catch (TimeoutException ignored) {
			}
		}
		IJ.showStatus("")
		throw new TimeoutException(LATE)
	}

	// One try: the output, null when the command fails, and TimeoutException past the seconds given
	static String runOnce(List<String> cmd, long seconds) {
		final Process p = new ProcessBuilder(cmd).redirectErrorStream(true).start()
		final AtomicReference<String> text = new AtomicReference<String>(null)
		// Read on a thread of its own, so a command that never ends cannot hold the read past the wait
		Thread r = new Thread(new Runnable() {
			void run() {
				try { text.set(p.inputStream.getText("UTF-8")) } catch (Throwable ignored) { }
			}
		})
		r.setDaemon(true)
		r.start()
		if (!p.waitFor(seconds, TimeUnit.SECONDS)) {
			p.destroyForcibly()
			throw new TimeoutException(LATE)
		}
		r.join(5000L)
		if (p.exitValue() != 0) return null
		// Ended, but its words not all read yet
		if (text.get() == null) throw new TimeoutException(LATE)
		return text.get()
	}

	/* The display adapters Windows lists under its display class, each from
	 * its own key: DriverDesc, MatchingDeviceId (PCI\VEN_1002&DEV_744C&...)
	 * and DriverVersion. A key with no PCI ID (a remote or basic display) is
	 * left out.
	 */
	static final String DISPLAY_CLASS = "HKLM\\SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}"

	static List<Card> windowsCards() {
		List<Card> out = []
		String top = runText(["reg", "query", DISPLAY_CLASS])
		// Windows always has this class, so no answer is not "no cards"
		if (top == null) throw new IllegalStateException("Windows did not list them")
		for (String line : top.split("\r?\n")) {
			String k = line.trim()
			if (!(k ==~ /(?i).*\\[0-9]{4}/)) continue
			String txt = runText(["reg", "query", k])
			if (txt == null) continue
			Map<String, String> v = [:]
			for (String l : txt.split("\r?\n")) {
				java.util.regex.Matcher mt = l =~ /^\s+(\S+)\s+REG_\w+\s+(.*)$/
				if (mt.find()) v.put(mt.group(1), mt.group(2).trim())
			}
			java.util.regex.Matcher id = (v.get("MatchingDeviceId") ?: "") =~ /(?i)PCI\\VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})/
			if (!id.find()) continue
			out << new Card(vendor: vendorOf(id.group(1)), pci: id.group(2).toUpperCase(),
				name: v.get("DriverDesc") ?: "", driver: v.get("DriverVersion") ?: "")
		}
		return out
	}

	static List<Card> linuxCards() {
		List<Card> out = []
		File[] ds = new File("/sys/class/drm").listFiles()
		if (ds == null) return out
		for (File d : ds) {
			if (!(d.name ==~ /card[0-9]+/)) continue
			File ven = new File(d, "device/vendor")
			File dev = new File(d, "device/device")
			if (!ven.isFile() || !dev.isFile()) continue
			String v = ven.getText("UTF-8").trim().replace("0x", "")
			String p = dev.getText("UTF-8").trim().replace("0x", "").toUpperCase()
			out << new Card(vendor: vendorOf(v), pci: p, name: vendorOf(v) + " PCI " + p)
		}
		return out
	}

	static String dash(String s) { return s == null || s.trim() == "" ? "-" : s.replace('|', '/') }

	static String hardwareAnswer(Hardware hw) {
		Card c = hw.card
		return "OK|" + hw.route + "|" + dash(c?.vendor) + "|" + dash(c?.name) + "|" + dash(c?.driver) + "|" +
			dash(c?.arch) + "|" + dash(hw.note)
	}

	// ---- the GPU's environment, by route -------------------------------------------

	// Whether the machine has a GPU route (rocm, cuda or mps)
	static boolean gpuRoute() {
		String r = hardware().route
		return r == "rocm" || r == "cuda" || r == "mps"
	}

	/* The GPU's environment: rocm's and cuda's of their own beside the CPU's
	 * (cellpose-sam-rocm/, cellpose3-cuda/), mps's the CPU's own, its model put
	 * on the Mac's GPU
	 */
	static File gpuEnvOf(Model m) {
		String r = hardware().route
		return r == "mps" ? envOf(m) : new File(home(), m.envDir + "-" + r)
	}

	// Where the test's verdict, marker and count go: the GPU's environment, or for mps a folder of its own
	static File gpuStateOf(Model m) {
		String r = hardware().route
		return r == "mps" ? new File(home(), m.envDir + "-mps") : gpuEnvOf(m)
	}

	static File rocmDir() { return new File(home(), ROCM_DIR) }

	// The GPU environment's pins: `Cellpose environments/<model> ROCm/` or `<model> CUDA/`, for mps the CPU's
	static File gpuSourceOf(String root, Model m) {
		String r = hardware().route
		if (r == "mps") return sourceOf(root, m)
		String name = m.source + (r == "rocm" ? " ROCm" : " CUDA")
		File a = new File(root, "Shared scripts/Cellpose environments/" + name)
		if (new File(a, "pixi.lock").isFile()) return a
		File b = new File(IJ.getDirectory("imagej"), "lib/FluoroMAP/Cellpose environments/" + name)
		if (new File(b, "pixi.lock").isFile()) return b
		throw new IllegalStateException("the files that set up Cellpose for the GPU are missing: " + a)
	}

	// Whether the route's pinned environment is in the repository or the installation (none on an older install)
	static boolean gpuShipped(String root, Model m) {
		if (!gpuRoute()) return false
		try {
			gpuSourceOf(root, m)
			return true
		} catch (Throwable ignored) {
			return false
		}
	}

	static String force() { return System.getProperty(DEVICE_PROP, "").trim().toLowerCase() }

	// The files the route downloads itself: AMD's five for rocm, none for cuda (pixi takes PyTorch's) or mps
	static List<Weight> gpuFiles() {
		return hardware().route == "rocm" ? rocmFiles() : new ArrayList<Weight>()
	}

	static boolean gpuFilesReady() {
		for (Weight w : gpuFiles()) if (!weightReady(rocmDir(), w)) return false
		return true
	}

	static boolean gpuReady(String root, Model m) {
		return gpuFilesReady() && envReady(gpuEnvOf(m), gpuSourceOf(root, m))
	}

	/* What the GPU's environment downloads (MB) and adds to the cache, AMD's
	 * own files apart: the second model's shares its torch with the first's
	 * through the cache, so about 300 MB. mps installs nothing.
	 */
	static long gpuDownloadMb(String root, Model m) {
		String r = hardware().route
		if (r == "cuda") return otherGpuReady(root, m) ? 300L : (windows() ? CUDA_MB_WINDOWS : CUDA_MB_LINUX)
		if (r == "rocm") return 250L
		return 0L
	}

	static long gpuFresh(String root, Model m) {
		String r = hardware().route
		if (r == "mps") return 0L
		if (otherGpuReady(root, m)) return 300L * MB
		if (r == "cuda") return windows() ? CUDA_FRESH_WINDOWS : CUDA_FRESH_LINUX
		return ROCM_FRESH
	}

	/* The CUDA environment: PyTorch's wheel and, on Linux, NVIDIA's libraries
	 * from PyPI. CUDA_MB_* is what the first one downloads, CUDA_FRESH_* what
	 * it adds to the cache (Windows measured on a machine with no
	 * NVIDIA card, by the route given; Linux estimated from the wheels' sizes)
	 */
	static final long CUDA_MB_WINDOWS = 2300L
	static final long CUDA_MB_LINUX = 3300L
	static final long CUDA_FRESH_WINDOWS = 7000L * MB
	static final long CUDA_FRESH_LINUX = 7000L * MB

	// What THE TEST's verdict holds for: the route, the card, its driver, and both pinned environments
	static String testKey(String root, Model m) {
		Card c = hardware().card
		String card = c == null ? "no card" : c.vendor + " " + c.pci + " " + c.name + " " + c.driver
		return hardware().route + " " + card + " " + pinOf(gpuSourceOf(root, m)) + " " + pinOf(sourceOf(root, m))
	}

	// The test's verdict for the key as it is now, or null when there is none
	static Map<String, String> verdictOf(String root, Model m) {
		File f = new File(gpuStateOf(m), GPU_TEST)
		if (!f.isFile()) return null
		Map<String, String> v = [:]
		for (String l : f.getText("UTF-8").split("\r?\n")) {
			int i = l.indexOf('=')
			if (i > 0) v.put(l.substring(0, i), l.substring(i + 1))
		}
		return v.get("key") == testKey(root, m) ? v : null
	}

	static void writeVerdict(String root, Model m, String verdict, String why, double gpuS, double cpuS, double f1) {
		File env = gpuStateOf(m)
		env.mkdirs()
		new File(env, GPU_TEST).setText("key=" + testKey(root, m) + "\nverdict=" + verdict + "\nwhy=" + why.replace('\n', ' ') +
			"\ngpu_s=" + gpuS + "\ncpu_s=" + cpuS + "\nf1=" + f1 + "\n", "UTF-8")
	}

	// Whether the GPU's environment still has to be installed and tested (for mps, tested)
	static boolean gpuPending(String root, Model m) {
		if (force() == "cpu" || !gpuShipped(root, m)) return false
		if (GPU_SKIPPED.containsKey(m.key)) return false
		Map<String, String> v = verdictOf(root, m)
		// A GPU verdict whose files or environment have gone is installed again
		return v == null || (v.get("verdict") == "gpu" && !gpuReady(root, m))
	}

	// Whether this start uses the GPU
	boolean gpuWanted(String root, Model m) {
		if (force() == "cpu" || gpuBroken || !gpuShipped(root, m)) return false
		if (!gpuReady(root, m)) return false
		if (force() == "gpu") return true
		Map<String, String> v = verdictOf(root, m)
		return v != null && v.get("verdict") == "gpu"
	}

	// Why a machine with a GPU route, or whose cards could not be read, runs on the CPU, for the record; "" otherwise
	static String verdictNote(String root, Model m) {
		if (force() == "cpu") return ""
		if (hardware().unread) return hardware().note
		if (!gpuShipped(root, m)) return ""
		String skipped = GPU_SKIPPED.get(m.key)
		if (skipped != null) return "the GPU version of Cellpose was not fully installed: " + skipped
		Map<String, String> v = verdictOf(root, m)
		if (v == null) return "the GPU version of Cellpose is not set up yet"
		if (v.get("verdict") != "gpu") return "the CPU was chosen after a test: " + v.get("why")
		if (!gpuReady(root, m)) return "some files of the GPU version of Cellpose are missing"
		return ""
	}

	// ---- status -------------------------------------------------------------

	static String status(String root, Model m) {
		boolean env = envReady(root, m)
		boolean wts = weightsReady(m)
		long mb = 0
		if (!env) mb += (m.key == "sam" ? 300L : 330L)
		if (!wts) for (Weight w : m.files) if (!weightReady(w)) mb += (long) Math.ceil(w.size / (double) MB)
		// The GPU's: AMD's files not yet here, and the rest of its environment (mps: the test alone, 0)
		boolean gpu = gpuPending(root, m)
		if (gpu) {
			for (Weight w : gpuFiles()) if (!weightReady(rocmDir(), w)) mb += (long) Math.ceil(w.size / (double) MB)
			if (!envReady(gpuEnvOf(m), gpuSourceOf(root, m))) mb += gpuDownloadMb(root, m)
		}
		if (env && wts && !gpu) return "OK|ready"
		return "OK|install|" + mb
	}

	/* What the model's next run is on (runs, above), by the tests install and
	 * start make. Undecided before the GPU's own state: after a GPU that failed
	 * this session (gpuBroken) an install still pending tests it again.
	 */
	String runs(String root, Model m) {
		if (!envReady(root, m) || !weightsReady(m)) return "OK|none|-"
		if (hardware().unread && !gpuBroken && force() != "cpu") return "OK|undecided|" + dash(hardware().note)
		String card = dash(hardware().card?.name)
		if (gpuPending(root, m)) return "OK|undecided|" + card
		if (gpuWanted(root, m)) return "OK|gpu|" + card
		String why = verdictNote(root, m)
		if (gpuBroken) why = deviceNote == "" ? "the GPU failed earlier in this Fiji session" : deviceNote
		if (why == "") why = hardware().note
		return "OK|cpu|" + dash(why)
	}

	// ---- forget and clear (CLEARING, above) -----------------------------------

	// Every route's end to an environment's name, whichever this machine takes: its card may have changed
	static final List<String> ROUTE_ENDS = ["-rocm", "-cuda", "-mps"]
	// What a folder being deleted is called until it is gone
	static final String GONE = "deleting-"
	// The longest a worker is given to end, and a folder just let go to come free
	static final long LET_GO_MS = 10000L

	String forget() {
		endWorker()
		forgetSession()
		for (Model m : [sam(), cyto3()]) {
			for (String end : ROUTE_ENDS) {
				File dir = new File(home(), m.envDir + end)
				for (String name : [GPU_TEST, GPU_TESTING, GPU_TRIED]) {
					File f = new File(dir, name)
					if (f.isFile() && !f.delete()) throw new IllegalStateException("could not delete " + f)
				}
			}
		}
		return gpuRoute() || hardware().unread ? "OK|" + dash(hardware().card?.name) : "CPU|" + dash(hardware().note)
	}

	// What this Fiji session holds of the GPU: its failures, and the hardware as it was read
	void forgetSession() {
		gpuBroken = false
		deviceNote = ""
		GPU_SKIPPED.clear()
		forgetHardware()
	}

	static synchronized void forgetHardware() { HW = null }

	// stop, and its process gone, so Windows lets go of its files
	void endWorker() {
		Service s = service
		stop()
		long t0 = System.currentTimeMillis()
		while (s != null && s.isAlive() && System.currentTimeMillis() - t0 < LET_GO_MS) Thread.sleep(100L)
		if (s != null && s.isAlive()) endAll(s)
	}

	/* A worker ended with everything it started. Appose's kill ends the process
	 * it started, which is pixi, and Python is pixi's child: one that outlives
	 * pixi holds the pipes Appose reads, so the task waiting on it never ends.
	 * Appose keeps the process to itself, hence the field read by its name
	 */
	static void endAll(Service s) {
		try {
			java.lang.reflect.Field f = Service.class.getDeclaredField("process")
			f.setAccessible(true)
			Process p = (Process) f.get(s)
			if (p != null) p.descendants().forEach({ ProcessHandle h -> h.destroyForcibly() } as java.util.function.Consumer<ProcessHandle>)
		} catch (Throwable ignored) {
		}
		s.kill()
	}

	// Cellpose's own folders under home(), those that are there: never Nellie's or cp_measure's
	static List<File> cellposeFolders() {
		List<File> all = [models(), cache()]
		for (Model m : [sam(), cyto3()]) {
			all << envOf(m)
			for (String end : ROUTE_ENDS) all << new File(home(), m.envDir + end)
		}
		File[] here = home().listFiles()
		if (here != null) for (File f : here) if (f.name.startsWith("rocm-")) all << f
		List<File> out = []
		for (File f : all) if (java.nio.file.Files.exists(f.toPath(), java.nio.file.LinkOption.NOFOLLOW_LINKS)) out << f
		return out
	}

	String clear() {
		endWorker()
		forgetSession()
		List<File> all = cellposeFolders()
		String stamp = GONE + System.currentTimeMillis() + "-"
		List<File> moved = []
		for (File f : all) {
			File to = new File(home(), stamp + f.name)
			if (!moveSoon(f, to)) {
				for (File b : moved) moveSoon(b, new File(home(), b.name.substring(stamp.length())))
				return "INUSE|" + f.name
			}
			moved << to
		}
		// What an earlier clear left part deleted goes with them
		File[] here = home().listFiles()
		int left = 0
		if (here != null) for (File f : here) if (f.name.startsWith(GONE)) left += deleteTree(f)
		IJ.showStatus("")
		return left > 0 ? "LEFT|" + left : "OK|" + all.size()
	}

	// A rename tried until it goes through: a worker that has just ended, or a virus scan, can hold a file a moment
	static boolean moveSoon(File from, File to) {
		long t0 = System.currentTimeMillis()
		while (true) {
			try {
				java.nio.file.Files.move(from.toPath(), to.toPath())
				return true
			} catch (IOException e) {
				if (System.currentTimeMillis() - t0 > LET_GO_MS) return false
				Thread.sleep(250L)
			}
		}
	}

	/* A folder and all in it, answering how many files would not go. A link or a
	 * junction in it is removed and never followed: Java reads a junction as a
	 * folder that is also `other`, and deletes it alone.
	 */
	static int deleteTree(File top) {
		final int[] left = new int[1]
		final long[] shown = new long[1]
		final int[] done = new int[1]
		java.nio.file.Files.walkFileTree(top.toPath(), new java.nio.file.SimpleFileVisitor<java.nio.file.Path>() {
			java.nio.file.FileVisitResult preVisitDirectory(java.nio.file.Path d, java.nio.file.attribute.BasicFileAttributes a) {
				if (!a.isOther()) return java.nio.file.FileVisitResult.CONTINUE
				try {
					java.nio.file.Files.delete(d)
					return java.nio.file.FileVisitResult.SKIP_SUBTREE
				} catch (java.nio.file.DirectoryNotEmptyException e) {
					// Not a junction after all, but a folder a cloud drive marks
					return java.nio.file.FileVisitResult.CONTINUE
				} catch (IOException e) {
					left[0]++
					return java.nio.file.FileVisitResult.SKIP_SUBTREE
				}
			}
			java.nio.file.FileVisitResult visitFile(java.nio.file.Path f, java.nio.file.attribute.BasicFileAttributes a) {
				left[0] += deleteOne(f)
				done[0]++
				long now = System.currentTimeMillis()
				if (now - shown[0] > 500L) {
					shown[0] = now
					IJ.showStatus("Cellpose: deleting, " + done[0] + " files from " + top.name.replaceFirst("^" + GONE + "[0-9]+-", ""))
				}
				return java.nio.file.FileVisitResult.CONTINUE
			}
			java.nio.file.FileVisitResult visitFileFailed(java.nio.file.Path f, IOException e) {
				left[0]++
				return java.nio.file.FileVisitResult.CONTINUE
			}
			java.nio.file.FileVisitResult postVisitDirectory(java.nio.file.Path d, IOException e) {
				// A folder left because a file in it was left is not counted again
				int stays = deleteOne(d)
				if (left[0] == 0) left[0] += stays
				return java.nio.file.FileVisitResult.CONTINUE
			}
		})
		return left[0]
	}

	// 0 when it went, 1 when it would not, a read-only file made writable first
	static int deleteOne(java.nio.file.Path p) {
		try {
			java.nio.file.Files.delete(p)
			return 0
		} catch (IOException first) {
			try {
				p.toFile().setWritable(true)
				java.nio.file.Files.delete(p)
				return 0
			} catch (IOException again) {
				return 1
			}
		}
	}

	// ---- install ------------------------------------------------------------

	static void post(int row, String text) {
		if (row >= 0) System.setProperty(STEP_ROW + row, "running|" + text)
		IJ.showStatus("Cellpose: " + text)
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
			// Cut off part way, a server's 5xx or a proxy's refusal (the GPU's download, by URLConnection)
			if (t instanceof java.net.SocketException || t instanceof java.io.EOFException
				|| s.contains("connection reset") || s.contains("premature eof") || s.contains("unable to tunnel")
				|| s.contains("response code: 5") || s.contains("response code: 407")) return true
			t = t.getCause()
		}
		return false
	}

	// A disk that filled part way: the machine's, as a network is, so the GPU's install counts no try
	static boolean isDisk(Throwable e) {
		Throwable t = e
		while (t != null) {
			String s = (t.toString() + " " + t.getMessage()).toLowerCase()
			if (s.contains("not enough space on the disk") || s.contains("no space left") || s.contains("disk full")) return true
			t = t.getCause()
		}
		return false
	}

	/* FIJI'S PROXY TO PIXI, in the environment's own pixi config, which pixi
	 * reads and Appose does not compare (Edit > Options > Proxy Settings sets
	 * Java's http.proxyHost and http.proxyPort; https.* where set win)
	 */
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

	String install(String root, Model m, int row) {
		long t0 = System.currentTimeMillis()
		File src = sourceOf(root, m)
		File h = home()
		h.mkdirs()
		long need = 0L
		if (!envReady(root, m)) need += m.freshCache + 200L * MB
		for (Weight w : m.files) if (!new File(models(), w.name).isFile()) need += w.size
		long free = h.getUsableSpace()
		if (need > 0 && free < need + 500L * MB)
			return "NOSPACE|" + (long) Math.ceil((need + 500L * MB) / (double) MB) + "|" + Math.floorDiv(free, MB)
		try {
			if (!envReady(root, m)) installEnv(src, m, row)
			installWeights(m, row)
		} catch (Throwable e) {
			if (isNetwork(e)) return "NONET|" + firstLine(e)
			throw e
		}
		if (gpuPending(root, m)) installGpu(root, m, row)
		return "OK|installed|" + String.format(Locale.ROOT, "%.1f", (System.currentTimeMillis() - t0) / 1000.0d)
	}

	/* THE GPU'S INSTALL AND TEST (THE GPU'S INSTALL, in GPU ROUTES, above),
	 * after the CPU's, and never failing it: whatever stops it is caught here.
	 * A test that chose is its verdict. One that never finished is found by its
	 * marker and chooses the CPU. An install that failed is counted for the
	 * key and skipped for this session, and the GPU_TRIES-th failure is the
	 * verdict cpu.
	 */
	void installGpu(String root, Model m, int row) {
		File env = gpuEnvOf(m)
		File state = gpuStateOf(m)
		File testing = new File(state, GPU_TESTING)
		String key = testKey(root, m)
		if (testing.isFile() && testing.getText("UTF-8").trim() == key) {
			testing.delete()
			writeVerdict(root, m, "cpu", "the last GPU test did not finish", 0.0d, 0.0d, 0.0d)
			return
		}
		try {
			File src = gpuSourceOf(root, m)
			boolean envOk = envReady(env, src)
			long fresh = gpuFresh(root, m)
			long need = envOk ? 0L : fresh
			for (Weight w : gpuFiles()) if (!weightReady(rocmDir(), w)) need += w.size
			if (need > 0 && home().getUsableSpace() < need + 500L * MB) {
				// Short of disk is the machine's, not the GPU's: no try is counted
				GPU_SKIPPED.put(m.key, "not enough disk space (" + (long) Math.ceil((need + 500L * MB) / (double) MB) + " MB needed)")
				return
			}
			for (Weight w : gpuFiles()) fetch(rocmDir(), w, "Downloading the GPU files", row)
			// mps's environment is the CPU's, installed already: only the test
			if (!envOk) installEnv(src, env, row, fresh, false, "Installing Cellpose for the GPU")
			test(root, m, row)
			new File(state, GPU_TRIED).delete()
		} catch (Throwable e) {
			stop()
			String why = firstLine(e)
			GPU_SKIPPED.put(m.key, why)
			// A network or a disk that failed is not the GPU's either: no try is counted
			if (isNetwork(e) || isDisk(e)) return
			File tried = new File(state, GPU_TRIED)
			int n = 0
			if (tried.isFile()) {
				String[] kv = tried.getText("UTF-8").trim().split("\n")
				if (kv.length == 2 && kv[0] == key && kv[1].isInteger()) n = kv[1].toInteger()
			}
			n++
			if (n >= GPU_TRIES) {
				tried.delete()
				writeVerdict(root, m, "cpu", "it could not be installed after " + n + " tries: " + why, 0.0d, 0.0d, 0.0d)
				return
			}
			state.mkdirs()
			tried.setText(key + "\n" + n + "\n", "UTF-8")
		}
	}

	// Whether the other model's GPU environment is installed, so the route's torch is in the cache already
	static boolean otherGpuReady(String root, Model m) {
		Model o = m.key == "sam" ? cyto3() : sam()
		return gpuShipped(root, o) && envReady(gpuEnvOf(o), gpuSourceOf(root, o))
	}

	static void installEnv(File src, Model m, int row) {
		installEnv(src, envOf(m), row, m.freshCache, true, "Installing Python and Cellpose")
	}

	/* One environment from its pinned files into env, its progress the cache's
	 * growth against fresh, less what the cache already holds when lessCache
	 * (the CPU's: the other model's torch is there). The row says words before
	 * the cache is first measured: on a cluster's network disk the measuring
	 * outlasted the install, and the row stayed blank for two minutes
	 */
	static void installEnv(File src, File env, int row, long fresh, boolean lessCache, final String words) {
		env.mkdirs()
		new File(env, MARKER).delete()
		new File(env, "pixi.lock").bytes = new File(src, "pixi.lock").bytes
		proxyConfig(env)
		File c = cache()
		post(row, words)
		long before = folderBytes(c)
		// What a fresh install adds, less what the cache already holds (the
		// other model's torch): never under 150 MB, so the bar moves
		long expect = Math.max(150L * MB, lessCache ? fresh - before : fresh)
		AtomicReference<String> stage = new AtomicReference<String>(words)
		AtomicLong done = new AtomicLong(0L)
		PixiBuilder b = builder(src, env)
		b.subscribeProgress(new Builder.ProgressConsumer() {
			void accept(String title, long cur, long max) {
				// floorDiv: Groovy's / on two longs makes a BigDecimal, which printed as 8.808457%
				if (max > 0) stage.set("Downloading the installer, " + Math.floorDiv(100L * cur, max) + "%")
			}
		})
		Thread poll = new Thread(new Runnable() {
			void run() {
				while (done.get() == 0L) {
					long grown = folderBytes(c) - before
					String s = stage.get()
					if (grown > 0L) s = words + ", " + Math.min(99L, Math.floorDiv(100L * grown, expect)) + "%"
					// The cache's walk can outlast the build: then nothing is posted over what comes after
					if (done.get() != 0L) return
					post(row, s)
					try { Thread.sleep(1500L) } catch (InterruptedException ignored) { return }
				}
			}
		})
		poll.setDaemon(true)
		poll.start()
		// pixi's own words on a failure, which Appose's BuildException leaves out
		final List<String> said = Collections.synchronizedList(new ArrayList<String>())
		b.subscribeError({ String s ->
			if (s != null && s.trim() != "") said.add(s.trim())
			while (said.size() > 6) said.remove(0)
		} as java.util.function.Consumer<String>)
		try {
			b.build()
		} catch (Throwable e) {
			if (said.isEmpty()) throw e
			throw new IllegalStateException("the installer stopped: " + said.join(" / ").replace('|', '/'), e)
		} finally {
			done.set(1L)
			poll.interrupt()
			// Ended before the install answers, so its last post is never after the caller's
			try { poll.join(30000L) } catch (InterruptedException ignored) { }
		}
		new File(env, MARKER).setText(pinOf(src) + "\n", "UTF-8")
	}

	static void installWeights(Model m, int row) {
		for (Weight w : m.files) fetch(models(), w, "Downloading the " + m.label + " model", row)
	}

	/* One pinned file into dir, unless it is there and checked already: its
	 * SHA-256 taken as it arrives, a .part file until it matches, then a
	 * .sha256 beside it. The step row says "<words>, <MB> of <MB> MB".
	 */
	static void fetch(File dir, Weight w, String words, int row) {
		dir.mkdirs()
		File f = new File(dir, w.name)
		File s = new File(dir, w.name + ".sha256")
		if (weightReady(dir, w)) return
		File part = new File(dir, w.name + ".part")
		MessageDigest md = MessageDigest.getInstance("SHA-256")
		URLConnection conn = new URL(w.url).openConnection()
		conn.setConnectTimeout(20000)
		conn.setReadTimeout(60000)
		conn.setRequestProperty("User-Agent", "FluoroMAP")
		long got = 0L
		long shown = -1L
		InputStream ins = conn.getInputStream()
		OutputStream os = null
		try {
			os = new FileOutputStream(part)
			byte[] buf = new byte[1 << 20]
			int n = ins.read(buf)
			while (n > 0) {
				os.write(buf, 0, n)
				md.update(buf, 0, n)
				got += n
				long mbNow = Math.floorDiv(got, MB)
				if (mbNow != shown && (mbNow % 10L == 0L || got >= w.size)) {
					post(row, words + ", " + mbNow + " of " + Math.floorDiv(w.size, MB) + " MB")
					shown = mbNow
				}
				n = ins.read(buf)
			}
		} finally {
			try { if (os != null) os.close() } finally { ins.close() }
		}
		String sha = hex(md.digest())
		if (got != w.size || sha != w.sha) {
			part.delete()
			throw new IllegalStateException(w.name + " was not downloaded correctly. Run it again to download it again")
		}
		f.delete()
		if (!part.renameTo(f)) throw new IllegalStateException("could not save " + f + ". Another program, such as antivirus, may be using it")
		s.setText(w.sha + "\n", "UTF-8")
	}

	// ---- the worker -----------------------------------------------------------

	// The worker's first lines, before numpy, torch and cellpose are imported
	static String initScript() {
		return initScript(false)
	}

	/* The GPU worker's adds its route's: ROCm's MIOpen and comgr kernel caches,
	 * and CUDA's kernel cache, under the cache (GPU ROUTES, above); on a Mac, the
	 * CPU for the few operations MPS lacks, in place of an error
	 */
	static String initScript(boolean gpu) {
		String mp = pyText(models())
		String r = hardware().route
		String mi = pyText(new File(cache(), "miopen"))
		String cu = pyText(new File(cache(), "cuda"))
		String routeLines = ""
		if (gpu && r == "rocm") routeLines = "os.makedirs(" + mi + ", exist_ok=True)\nos.environ['MIOPEN_USER_DB_PATH'] = " + mi +
			"\nos.environ['MIOPEN_CUSTOM_CACHE_DIR'] = " + mi + "\nos.environ['AMD_COMGR_CACHE_DIR'] = " + mi + "\n"
		if (gpu && r == "cuda") routeLines = "os.makedirs(" + cu + ", exist_ok=True)\nos.environ['CUDA_CACHE_PATH'] = " + cu + "\n"
		if (gpu && r == "mps") routeLines = "os.environ['PYTORCH_ENABLE_MPS_FALLBACK'] = '1'\n"
		return "import os\nos.environ['CELLPOSE_LOCAL_MODELS_PATH'] = " + mp + "\n" + routeLines +
			(windows() ? LONG_CACHE : "") +
			(windows() && home().absolutePath.length() >= LONG_HOME ? LONG_IMPORTS : "") +
			"import numpy\nimport torch\nfrom cellpose import models\n"
	}

	// A path as a Python string, with the apostrophe a folder's name may hold (C:/Users/O'Brien)
	static String pyText(File f) {
		return "'" + f.absolutePath.replace("\\", "/").replace("'", "\\'") + "'"
	}

	static boolean windows() {
		return System.getProperty("os.name", "").toLowerCase().startsWith("windows")
	}

	/* PYTHON'S IMPORTS PAST 260 CHARACTERS, on Windows only, for a folder
	 * (home()) of LONG_HOME characters or more. Every file in cyto3's
	 * environment lies within 174 characters of the folder (its deepest, a
	 * torch licence; Cellpose-SAM's, unmeasured, has the same torch under a
	 * name 3 longer), so under 80 nothing Python opens reaches Windows' 260
	 * and the init script has no import lines. The deepest module Cellpose
	 * imports, scipy's minimize_trustregion_constr, is the folder's length
	 * plus 113, and where long paths are off its import fails on
	 * ModuleNotFoundError from a folder of 147. The worker puts the \\?\
	 * prefix (\\?\UNC\ for a network share) on every absolute entry of
	 * sys.path and of each imported package's __path__, so every module,
	 * extension and DLL after it is opened by its prefixed path, which Windows
	 * reads past 260. It runs before numpy, and Python's imports before it,
	 * Appose's own worker among them, reach the folder's length plus 86 at
	 * most: so the folder works up to 173 characters.
	 * An entry already prefixed, or relative, is left alone. The names
	 * start with _ so the worker does not export them to the tasks.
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

	/* NUMBA'S CACHE PAST 260 CHARACTERS, on Windows only. numba's longest file
	 * in its cache, a temporary one, is the folder's length plus 112 characters
	 * (cyto3's environment), so a home over about 105 characters passes
	 * Windows' 260 where long paths are off, and Python stops on
	 * FileNotFoundError. The worker hands numba the folder with Windows' long-
	 * path prefix, \\?\ (\\?\UNC\ for a network share), under which Windows
	 * reads and writes past 260. It is done here, before
	 * numba is imported, and never in the builder's NUMBA_CACHE_DIR, whose
	 * change would rebuild every installed environment (Appose compares it).
	 * A folder already prefixed is left alone. The names start with _ so the
	 * worker does not export them to the tasks.
	 */
	static final String LONG_CACHE = '''_d = os.environ.get('NUMBA_CACHE_DIR', '')
_b = os.sep
if _d and not _d.startswith(_b + _b + '?' + _b):
    _d = os.path.abspath(_d)
    if _d.startswith(_b + _b):
        _d = _b + _b + '?' + _b + 'UNC' + _d[1:]
    else:
        _d = _b + _b + '?' + _b + _d
    os.environ['NUMBA_CACHE_DIR'] = _d
'''

	/* THE TIMES' WRAPPERS (THE TIMES, above), put before either load: the
	 * model's network and its building of the objects, each timed into the
	 * model's _fm_s by name. The clock is passed in, so the wrapper reads no
	 * name of the task's own.
	 */
	static final String TIMED = '''
import time as _fm_time
def _fm_wrap(owner, name, clock):
    f = getattr(owner, name)
    def timed(*a, **kw):
        t0 = clock()
        try:
            return f(*a, **kw)
        finally:
            owner._fm_s[name] = owner._fm_s.get(name, 0.0) + clock() - t0
    setattr(owner, name, timed)
def _fm_parts(owner):
    owner._fm_s = {}
    _fm_wrap(owner, "_run_net", _fm_time.perf_counter)
    _fm_wrap(owner, "_compute_masks", _fm_time.perf_counter)
'''

	/* The CUDA device (ROCm's or NVIDIA's) that is the card hardware() found:
	 * by AMD's architecture (gfx1100), NVIDIA's compute capability (8.9) or the
	 * card's name, so a processor's own graphics, which torch may number first,
	 * is passed over; the first when none matches. None when there is no CUDA
	 * device: on the CPU, and on a Mac, where Cellpose itself puts the model
	 * on MPS. _fm_name is the device's name for the record.
	 */
	static final String PICK_DEVICE = '''
def _fm_device(use_gpu, arch, card):
    import torch
    if not use_gpu or not torch.cuda.is_available():
        return None
    k = 0
    for i in range(torch.cuda.device_count()):
        p = torch.cuda.get_device_properties(i)
        cc = "%d.%d" % (p.major, p.minor)
        if arch and (str(getattr(p, "gcnArchName", "")).split(":")[0] == arch or cc == arch):
            k = i
            break
        if card and str(p.name).strip().lower() == card.strip().lower():
            k = i
            break
    torch.cuda.set_device(k)
    return torch.device("cuda", k)

def _fm_name(dev, card):
    import torch
    if dev.type == "cuda":
        return "GPU " + torch.cuda.get_device_name(dev)
    if dev.type == "mps":
        return "GPU " + (card or "Apple silicon")
    return "CPU"

def _fm_gpu_why(use_gpu, dev):
    # Why a model asked onto the GPU is on the CPU, in torch's words, for the record
    import torch
    if not use_gpu or dev.type != "cpu":
        return ""
    said = []
    for name in ("cuda", "mps"):
        try:
            torch.zeros(1).to(name)
        except Exception as e:
            words = str(e).strip().splitlines()
            said.append(name + ": " + (words[0] if words else type(e).__name__))
    return " / ".join(said).replace("|", "/")[:300]
'''

	static final String LOAD_SAM = '''
import platform
import numpy as np
import torch
from importlib.metadata import version
from cellpose import models
# Cellpose 4 loads Cellpose-SAM in bfloat16. On a Mac, float32: the Mac's torch
# has no oneDNN, and on an M2 Pro bfloat16 made the
# field 124 s on the CPU against 14 s in float32, and MPS 28% slower, labels F1
# 1.0 either way. Elsewhere bfloat16 stays: on the development machine's Ryzen
# 7 9700X it is the faster, 8.1 s against 22 s
model = models.CellposeModel(gpu=bool(use_gpu), device=_fm_device(use_gpu, arch, card), pretrained_model=weights,
                             use_bfloat16=(platform.system() != "Darwin"))
model.eval(np.random.default_rng(0).random((256, 256), dtype=np.float32))
_fm_parts(model)
task.export(model=model, kind="sam")
task.outputs["cellpose"] = version("cellpose")
task.outputs["torch"] = torch.__version__
task.outputs["python"] = platform.python_version()
task.outputs["threads"] = torch.get_num_threads()
# The device the model is on, not the one asked for: Cellpose puts it on the CPU when the GPU fails its own check
_dev = torch.device(model.device)
task.outputs["device"] = _fm_name(_dev, card)
task.outputs["gpu_why"] = _fm_gpu_why(use_gpu, _dev)
task.outputs["file"] = str(model.pretrained_model)
'''

	static final String LOAD_CYTO3 = '''
import platform
import numpy as np
import torch
from importlib.metadata import version
from cellpose import models
model = models.Cellpose(gpu=bool(use_gpu), device=_fm_device(use_gpu, arch, card), model_type=weights)
model.cp.eval(np.random.default_rng(0).random((224, 224), dtype=np.float32), channels=[0, 0], diameter=30.0)
# On model.cp, which cyto3's size model shares, so its passes are timed too
_fm_parts(model.cp)
task.export(model=model, kind="cyto3")
task.outputs["cellpose"] = version("cellpose")
task.outputs["torch"] = torch.__version__
task.outputs["python"] = platform.python_version()
task.outputs["threads"] = torch.get_num_threads()
# The device the model is on, not the one asked for: Cellpose puts it on the CPU when the GPU fails its own check
_dev = torch.device(model.cp.device)
task.outputs["device"] = _fm_name(_dev, card)
task.outputs["gpu_why"] = _fm_gpu_why(use_gpu, _dev)
task.outputs["file"] = str(model.cp.pretrained_model)
'''

	// Cellpose's defaults, written out so the record shows them: flow
	// threshold 0.4, cell probability 0, minimum size 15 px
	static final String SEGMENT = '''
import time
import numpy as np
x = np.array(img.ndarray())
parts = (model if kind == "sam" else model.cp)._fm_s
parts.clear()
t = time.time()
if kind == "sam":
    d = float(diam) if float(diam) > 0 else None
    if x.ndim == 3:
        masks, _, _ = model.eval(x, channel_axis=0, diameter=d, flow_threshold=0.4, cellprob_threshold=0.0, min_size=15)
    else:
        masks, _, _ = model.eval(x, diameter=d, flow_threshold=0.4, cellprob_threshold=0.0, min_size=15)
    used = d if d is not None else 0.0
else:
    d = float(diam)
    if x.ndim == 3:
        masks, _, _, diams = model.eval(x, channels=[1, 2], channel_axis=0, diameter=d, flow_threshold=0.4, cellprob_threshold=0.0, min_size=15)
    else:
        masks, _, _, diams = model.eval(x, channels=[0, 0], diameter=d, flow_threshold=0.4, cellprob_threshold=0.0, min_size=15)
    used = float(np.asarray(diams).ravel()[0])
m = np.asarray(masks)
out.ndarray()[...] = m
task.outputs["n"] = int(m.max()) if m.size else 0
task.outputs["seconds"] = time.time() - t
task.outputs["diameter"] = used
task.outputs["net"] = parts.get("_run_net", 0.0)
task.outputs["build"] = parts.get("_compute_masks", 0.0)
'''

	static final String SIZE = '''
import time
import numpy as np
x = np.array(img.ndarray())
parts = (model if kind == "sam" else model.cp)._fm_s
parts.clear()
t = time.time()
if kind == "sam":
    # TWO PASSES, each measuring the median object it finds.
    # At a third of the scale, objects up to several times cpsam's training range
    # (about 120 px). Far larger ones it misses, or finds as fragments, so a
    # second pass at an eighth reads those. Its answer is taken when its objects
    # are LARGE_PX across or more and cover more of the picture. The size is what
    # keeps small objects out: at an eighth a clump of them reads as one object
    h, w = x.shape[-2:]
    kw = {"channel_axis": 0} if x.ndim == 3 else {}
    def _fm_typical(d, **more):
        m = np.asarray(model.eval(x, diameter=d, flow_threshold=0.4, cellprob_threshold=0.0, min_size=15, **kw, **more)[0])
        _, a = np.unique(m[m > 0], return_counts=True)
        return (float(np.median(2 * np.sqrt(a / np.pi))) if len(a) else 0.0), int(a.sum())
    typical, covered = _fm_typical(90.0)
    # Cellpose drops an object over 40% of the picture, so a picture where one of
    # LARGE_PX would be dropped has none to find and is spared the second pass.
    # resample=False builds its objects at the eighth: the same sizes, in a
    # fraction of the time
    LARGE_PX = 350.0
    if min(h, w) >= LARGE_PX and 0.4 * h * w >= np.pi * (LARGE_PX / 2) ** 2:
        large, over = _fm_typical(240.0, resample=False)
        if large >= LARGE_PX and over > covered:
            typical = large
    task.outputs["diameter"] = typical
else:
    if x.ndim == 3:
        d, _ = model.sz.eval(x, channels=[1, 2], channel_axis=0)
    else:
        d, _ = model.sz.eval(x, channels=[0, 0])
    d = float(np.asarray(d).ravel()[0])
    # Cellpose 3's size model answers its default, diam_mean (30), when its own
    # pass finds no object: no measurement, so 0, as Cellpose-SAM's pass answers.
    # A real median is never exactly 30: utils.diameters divides the median
    # square-root area by half the square root of pi
    if d != d or d == float(model.sz.diam_mean):
        d = 0.0
    task.outputs["diameter"] = d
task.outputs["seconds"] = time.time() - t
task.outputs["net"] = parts.get("_run_net", 0.0)
task.outputs["build"] = parts.get("_compute_masks", 0.0)
'''

	/* THE OBJECTS FROM KEPT FLOWS, segment3d's and rebuild3d's (Z STACKS,
	 * above): the flows smoothed by a Gaussian of sigma z, y, x voxels (none
	 * when all three are 0), then the model's own _compute_masks, as its eval
	 * calls it in 3D with FluoroMAP's settings. Cellpose 4's eval smooths
	 * gaussian_filter(dP, [0, *sigmas]) and Cellpose 3's (0, s, s, s), the
	 * same call, so one sigma on every axis gives eval's own objects.
	 */
	static final String BUILD3D = '''
from scipy.ndimage import gaussian_filter as _fm3_gauss
def _fm3_build(cm, kept, sm):
    dP = kept["dP"]
    if any(v > 0 for v in sm):
        dP = _fm3_gauss(dP, [0, sm[0], sm[1], sm[2]])
    return cm._compute_masks(kept["dP"].shape[1:], dP, kept["cellprob"], flow_threshold=0.4,
                             cellprob_threshold=0.0, min_size=15, max_size_fraction=0.4,
                             niter=kept["niter"], do_3D=True)
'''

	/* A Z STACK through the network once (do_3D, the three views), its flows
	 * kept as fm3 for rebuild3d, then its objects. The last stack's flows are
	 * let go first, so two never sit in the worker together. normalize is a
	 * dict, so Cellpose merges a copy and never writes its module's
	 * normalize_default. niter is eval's own: Cellpose 4 int(200 / rescale),
	 * Cellpose 3 1 / rescale * 200, rescale 30 / diameter (the model's
	 * diam_mean for cyto3), 200 at Cellpose-SAM's native scale.
	 */
	static final String SEGMENT3D = '''
import gc
import time
import numpy as np
fm3 = None
task.export(fm3=None)
gc.collect()
x = np.array(img.ndarray())
cm = model if kind == "sam" else model.cp
parts = cm._fm_s
parts.clear()
t = time.time()
d = float(diam)
a = float(aniso)
if kind == "sam":
    _, flows, _ = cm.eval(x, z_axis=0, do_3D=True, anisotropy=a, diameter=(d if d > 0 else None),
                          normalize={"norm3D": True}, compute_masks=False)
    niter = int(200 / (30.0 / d)) if d > 0 else 200
else:
    _, flows, _ = cm.eval(x, channels=[0, 0], z_axis=0, do_3D=True, anisotropy=a, diameter=d,
                          normalize={"norm3D": True}, compute_masks=False)
    niter = 1 / (cm.diam_mean / d) * 200
x = None
fm3 = {"dP": flows[1], "cellprob": flows[2], "niter": niter, "key": key, "kind": kind, "diameter": d}
flows = None
task.export(fm3=fm3)
m = np.asarray(_fm3_build(cm, fm3, [float(sz), float(sy), float(sx)]))
out.ndarray()[...] = m
task.outputs["n"] = int(m.max()) if m.size else 0
task.outputs["seconds"] = time.time() - t
task.outputs["diameter"] = d
task.outputs["net"] = parts.get("_run_net", 0.0)
task.outputs["build"] = parts.get("_compute_masks", 0.0)
'''

	// The kept flows' objects again at another smoothing, with no network
	static final String REBUILD3D = '''
import time
import numpy as np
try:
    kept = fm3
except NameError:
    kept = None
if kept is None:
    raise RuntimeError("no flows are kept: segment the stack first")
if kept["key"] != key:
    raise RuntimeError("the flows kept are " + kept["key"] + "'s, not " + key + "'s")
if kept["kind"] != kind:
    raise RuntimeError("the flows kept are another model's")
if tuple(out.ndarray().shape) != tuple(kept["dP"].shape[1:]):
    raise RuntimeError("the labels stack is not the kept stack's size")
cm = model if kind == "sam" else model.cp
parts = cm._fm_s
parts.clear()
t = time.time()
m = np.asarray(_fm3_build(cm, kept, [float(sz), float(sy), float(sx)]))
out.ndarray()[...] = m
task.outputs["n"] = int(m.max()) if m.size else 0
task.outputs["seconds"] = time.time() - t
task.outputs["diameter"] = kept["diameter"]
task.outputs["net"] = 0.0
task.outputs["build"] = parts.get("_compute_masks", 0.0)
'''

	String start(String root, Model m, int row) {
		if (!envReady(root, m) || !weightsReady(m)) return "ERROR|" + m.label + " is not installed yet"
		// The clock over the whole start: the worker's launch and imports, then the model's load
		Thread clock = clockOn(row)
		try {
			Service.Task task = null
			String note = ""
			if (gpuWanted(root, m)) {
				try {
					task = load(root, m, true)
					if (!String.valueOf(task.outputs.get("device")).startsWith("GPU")) {
						// torch's reason is read before the task is let go
						note = "Cellpose could not use the GPU" + torchWhy(task)
						task = null
					}
				} catch (Throwable e) {
					task = null
					note = "the GPU did not start: " + gpuWhy(e)
				}
				if (task == null) {
					stop()
					gpuBroken = true
				}
			} else if (gpuBroken && force() != "cpu") {
				note = deviceNote == "" ? "the GPU failed earlier in this Fiji session" : deviceNote
			} else {
				note = verdictNote(root, m)
			}
			if (task == null) task = load(root, m, false)
			deviceNote = note
			String sha = m.files.get(0).sha
			Map<String, Object> o = task.outputs
			return "OK|" + m.weights + "|" + sha + "|" + o.get("cellpose") + "|" + o.get("torch") + "|" +
				o.get("python") + "|" + serviceDevice + "|" + o.get("threads")
		} finally {
			clockOff(clock)
		}
	}

	/* The worker in the GPU's environment or the CPU's, started if it is not
	 * running there for this model, and the model loaded onto that device
	 */
	Service.Task load(String root, Model m, boolean gpu) {
		if (service != null && (serviceModel != m.key || serviceGpu != gpu || !service.isAlive())) stop()
		if (service == null) {
			Environment env = gpu ? builder(gpuSourceOf(root, m), gpuEnvOf(m)).build() : builder(sourceOf(root, m), m).build()
			service = env.python()
			service.debug({ String s -> keep(s) } as java.util.function.Consumer<String>)
			service.init(initScript(gpu))
			serviceModel = m.key
			serviceGpu = gpu
			serviceRoot = root
		}
		Map<String, Object> inputs = new HashMap<String, Object>()
		inputs.put("weights", m.weights)
		inputs.put("use_gpu", gpu)
		Card c = hardware().card
		inputs.put("arch", c == null || c.arch == null ? "" : c.arch)
		inputs.put("card", c == null || c.name == null ? "" : c.name)
		// A load that fails on the GPU is start's to handle, not run's
		loading = true
		initFailed = false
		loadingGpu = gpu
		Thread dog = gpu ? watchdog(GPU_LIMIT_MS) : null
		Service.Task task
		try {
			task = run(TIMED + PICK_DEVICE + (m.key == "sam" ? LOAD_SAM : LOAD_CYTO3), inputs)
		} finally {
			loading = false
			loadingGpu = false
			if (dog != null) dog.interrupt()
		}
		// No pipe (the answers' separator) and no comma (a settings CSV value holds none) in the card's name
		serviceDevice = String.valueOf(task.outputs.get("device")).replace("|", "/").replace(",", "")
		serviceTorch = String.valueOf(task.outputs.get("torch")).replace("|", "/").replace(",", "")
		return task
	}

	/* A GPU step's limit: past limitMs the worker is ended, so a GPU that
	 * hangs fails as a worker that died, and gpuTimedOut says why. Interrupt
	 * the thread when the step ends. It ends the worker it was started for,
	 * never the CPU's that took over.
	 */
	volatile boolean gpuTimedOut = false
	volatile long gpuGiven = 0L

	Thread watchdog(final long limitMs) {
		gpuTimedOut = false
		gpuGiven = limitMs
		final Service s = service
		Thread t = new Thread(new Runnable() {
			void run() {
				try {
					Thread.sleep(limitMs)
					if (s != null) {
						gpuTimedOut = true
						endAll(s)
					}
				} catch (InterruptedException ignored) {
				}
			}
		})
		t.setDaemon(true)
		t.start()
		return t
	}

	/* How long a GPU may take over one task before it counts as hung: the
	 * load's limit, and a minute for every million pixels Cellpose works on,
	 * taken at the size it scales them to and in the three directions it reads
	 * a stack in. Meant to be far longer than any working GPU needs
	 */
	long gpuLimit() { return GPU_LIMIT_MS + (long) (0.06d * taskPx) }

	static double scaledPx(double px, double diam) {
		double k = diam > 0.0d ? Math.max(1.0d, 30.0d / diam) : 1.0d
		return px * k * k
	}

	// Why a GPU step failed: its limit, or its first line
	String gpuWhy(Throwable e) {
		return gpuTimedOut ? "it gave no answer in " + Math.floorDiv(gpuGiven, 60000L) + " minutes" : firstLine(e)
	}

	// Torch's reason a GPU load ended on the CPU (the loaders' gpu_why), after a colon, or ""
	static String torchWhy(Service.Task t) {
		Object w = t == null ? null : t.outputs.get("gpu_why")
		String s = w == null ? "" : String.valueOf(w).trim()
		return s == "" || s == "None" ? "" : ": " + s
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

	/* A line the worker wrote. One that says its first lines failed ends it:
	 * the worker goes on without numpy, torch and Cellpose, and on Windows
	 * importing them inside a task never returns
	 */
	void keep(String s) {
		workerLines.add(s)
		while (workerLines.size() > 40) workerLines.remove(0)
		if (s != null && s.contains("Init script failed")) {
			initWhy = s.substring(s.indexOf("Init script failed")).trim()
			initFailed = true
			Service w = service
			if (w != null) endAll(w)
		}
	}

	/* A worker that has ended since its last task (out of memory, or closed
	 * from outside) is started again, the same model on the same device, before
	 * a task goes to it: Appose would wait for its answer for ever. A GPU that
	 * does not start again is the CPU's from here. The flows it kept are gone,
	 * which rebuild3d answers and its callers segment again for
	 */
	void awake() {
		if (service == null || service.isAlive()) return
		Model m = model(serviceModel)
		String root = serviceRoot
		boolean gpu = serviceGpu
		stop()
		if (gpu) {
			String note = ""
			try {
				Service.Task t = load(root, m, true)
				if (serviceDevice.startsWith("GPU")) return
				note = "Cellpose could not use the GPU" + torchWhy(t)
			} catch (Throwable e) {
				note = "the GPU did not start: " + gpuWhy(e)
			}
			stop()
			gpuBroken = true
			deviceNote = note
		}
		load(root, m, false)
	}

	Service.Task run(String script, Map<String, Object> inputs) {
		if (!loading && !loadingGpu) awake()
		Thread dog = serviceGpu && !loading && !loadingGpu ? watchdog(gpuLimit()) : null
		try {
			Service.Task done = service.task(script, inputs).waitFor()
			if (dog != null) dog.interrupt()
			return done
		} catch (Throwable e) {
			if (dog != null) dog.interrupt()
			String why = e.getMessage() == null ? e.toString() : e.getMessage()
			String last = lastOf(why)
			if (initFailed) last = "its Python could not start: " + initWhy
			else if (dog != null && gpuTimedOut) last = gpuWhy(e)
			// A task that fails in the GPU's worker, or a GPU worker that dies, goes to the CPU's
			if (serviceGpu && !loadingGpu && (e instanceof TaskException || !service.isAlive()))
				return onCpu(script, inputs, why, last)
			if (!(e instanceof TaskException)) throw e
			throw new IllegalStateException("Cellpose failed: " + last)
		}
	}

	/* A task that failed in the GPU's worker, run again in the CPU's (EVERY
	 * START, in GPU ROUTES, above). The CPU's succeeding makes it the GPU's
	 * failure: the CPU stays this session, or until the next start when the
	 * GPU's memory was too small. The CPU's failing too makes it the task's,
	 * unless the GPU's own words or its death said otherwise.
	 */
	Service.Task onCpu(String script, Map<String, Object> inputs, String why, String last) {
		boolean dead = !service.isAlive()
		boolean memory = !dead && why.toLowerCase().contains("out of memory")
		boolean gpuSide = dead || gpuError(why)
		Model m = model(serviceModel)
		String root = serviceRoot
		stop()
		load(root, m, false)
		if (script.endsWith(REBUILD3D)) {
			// Its flows were the GPU worker's alone
			if (gpuSide && !memory) gpuBroken = true
			deviceNote = "the GPU stopped working, so the rest ran on the CPU: " + last
			throw new IllegalStateException("the GPU stopped (" + last + "), so Cellpose now runs on the CPU. Run this stack again")
		}
		Service.Task t
		try {
			t = run(script, inputs)
		} catch (Throwable e2) {
			if (gpuSide && !memory) {
				gpuBroken = true
				deviceNote = "the GPU stopped working, so the rest ran on the CPU: " + last
			}
			throw e2
		}
		if (memory) deviceNote = "an image was too large for the GPU's memory, so it was run on the CPU"
		else {
			gpuBroken = true
			deviceNote = "the GPU stopped working, so the rest ran on the CPU: " + last
		}
		return t
	}

	// Words a failure on the GPU's side carries (HIP, MIOpen, its memory), as torch and ROCm word them
	static boolean gpuError(String why) {
		String s = why.toLowerCase()
		return s.contains("hip error") || s.contains("hiperror") || s.contains("miopen") || s.contains("cuda error") ||
			s.contains("out of memory") || s.contains("device-side") || s.contains("hsa_status") || s.contains("amdgpu") ||
			s.contains("cudnn") || s.contains("cublas") || s.contains("cufft") || s.contains("nvrtc") || s.contains("cuda driver") ||
			s.contains("mps backend") || s.contains("mpsgraph") || s.contains("metal")
	}

	// A task with the clock on step row row while it runs (-1 for none)
	Service.Task run(String script, Map<String, Object> inputs, int row) {
		Thread clock = clockOn(row)
		try {
			return run(script, inputs)
		} finally {
			clockOff(clock)
		}
	}

	void stop() {
		if (service != null) {
			try { service.close() } catch (Throwable ignored) { }
		}
		service = null
		serviceModel = ""
		serviceGpu = false
		serviceDevice = ""
		serviceTorch = ""
	}

	// ---- the GPU's test (THE TEST, in GPU ROUTES, above) -------------------------

	String gputest(String root, Model m, int row) {
		if (!gpuRoute()) return "ERROR|this machine has no GPU route: " + hardware().note
		if (hardware().card == null) return "ERROR|no GPU was found: " + hardware().note
		if (!gpuShipped(root, m) || !gpuReady(root, m)) return "ERROR|the GPU's Cellpose is not installed"
		if (!envReady(root, m) || !weightsReady(m)) return "ERROR|" + m.label + " is not installed yet"
		// No clock: the test posts its own two stages on the row, which a clock would write over
		return test(root, m, row)
	}

	/* The test field segmented on the GPU, then on the CPU, the verdict written
	 * for the key. The GPU's runs never fall back to the CPU (loadingGpu), so a
	 * failure there is the GPU's. The worker is stopped after, so the next
	 * start loads the device the verdict chose.
	 */
	String test(String root, Model m, int row) {
		stop()
		// The marker, there until a verdict is written: one an install finds is a test that never finished
		File testing = new File(gpuStateOf(m), GPU_TESTING)
		testing.parentFile.mkdirs()
		testing.setText(testKey(root, m) + "\n", "UTF-8")
		NDArray img = testImage()
		NDArray out = new NDArray(NDArray.DType.INT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, TEST_PX, TEST_PX))
		double diam = m.key == "sam" ? 0.0d : 24.0d
		IntBuffer gl = null
		IntBuffer cl = null
		double gs = 0.0d
		double cs = 0.0d
		String why = ""
		int cpuObjects = 0
		try {
			Thread dog = null
			try {
				post(row, "Testing the GPU")
				Service.Task t = load(root, m, true)
				if (!serviceDevice.startsWith("GPU")) throw new IllegalStateException("Cellpose could not use the GPU" + torchWhy(t))
				loadingGpu = true
				dog = watchdog(GPU_LIMIT_MS)
				gs = timeRuns(img, out, diam, GPU_TIMED)
				gl = copyOf(out)
			} catch (Throwable e) {
				why = "the GPU failed: " + gpuWhy(e)
			} finally {
				loadingGpu = false
				if (dog != null) dog.interrupt()
			}
			stop()
			post(row, "Comparing the CPU with the GPU")
			load(root, m, false)
			cs = timeRuns(img, out, diam, CPU_TIMED)
			cl = copyOf(out)
			cpuObjects = objectsIn(cl)
		} catch (Throwable e) {
			// A test that stopped on a failure here finished: only one cut off leaves its marker
			testing.delete()
			throw e
		} finally {
			stop()
			img.close()
			out.close()
		}
		double f1 = gl == null ? 0.0d : agree(gl, cl, TEST_PX * TEST_PX)
		String verdict = "cpu"
		if (gl != null) {
			if (cpuObjects < TEST_OBJECTS) why = "the test could not be used: the CPU found only " + cpuObjects + " of its 49 objects"
			else if (f1 < GPU_AGREE) why = String.format(Locale.ROOT, "its outlines did not match the CPU's (F1 score %.3f, %.2f needed)", f1, GPU_AGREE)
			else if (cs < GPU_FASTER * gs) why = String.format(Locale.ROOT, "it was not enough faster than the CPU (%.2f s on the GPU, %.2f s on the CPU)", gs, cs)
			else {
				verdict = "gpu"
				why = String.format(Locale.ROOT, "%.2f s against the CPU's %.2f s, F1 %.3f", gs, cs, f1)
				gpuBroken = false
			}
		}
		writeVerdict(root, m, verdict, why, gs, cs, f1)
		testing.delete()
		return "OK|" + verdict + "|" + gs + "|" + cs + "|" + f1 + "|" + dash(why)
	}

	// The objects in a label image: its distinct labels above 0
	static int objectsIn(IntBuffer lab) {
		Set<Integer> seen = new HashSet<Integer>()
		for (int i = 0; i < lab.limit(); i++) {
			int v = lab.get(i)
			if (v > 0) seen.add(v)
		}
		return seen.size()
	}

	// The quickest of n runs of the field, after one to warm the device; out holds the last run's labels
	double timeRuns(NDArray img, NDArray out, double diam, int n) {
		Map<String, Object> inputs = new HashMap<String, Object>()
		inputs.put("img", img)
		inputs.put("out", out)
		inputs.put("diam", diam)
		run(SEGMENT, inputs)
		double best = Double.MAX_VALUE
		for (int k = 0; k < n; k++) {
			Service.Task t = run(SEGMENT, inputs)
			best = Math.min(best, ((Number) t.outputs.get("seconds")).doubleValue())
		}
		return best
	}

	static IntBuffer copyOf(NDArray out) {
		IntBuffer src = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
		IntBuffer c = IntBuffer.allocate(src.remaining())
		c.put(src)
		c.flip()
		return c
	}

	/* F1 of two label images at IoU over 0.5, the AMD check's measure: a pair
	 * of objects over half of whose union they share is one match (no object
	 * can be in two such pairs), F1 = 2 x matches / (objects a + objects b)
	 */
	static double agree(IntBuffer a, IntBuffer b, int n) {
		Map<Integer, Integer> na = new HashMap<Integer, Integer>()
		Map<Integer, Integer> nb = new HashMap<Integer, Integer>()
		Map<Long, Integer> both = new HashMap<Long, Integer>()
		for (int i = 0; i < n; i++) {
			int x = a.get(i)
			int y = b.get(i)
			if (x > 0) na.put(x, (na.get(x) ?: 0) + 1)
			if (y > 0) nb.put(y, (nb.get(y) ?: 0) + 1)
			if (x > 0 && y > 0) {
				Long k = (((long) x) << 32) | (long) y
				both.put(k, (both.get(k) ?: 0) + 1)
			}
		}
		int matched = 0
		for (Map.Entry<Long, Integer> e : both.entrySet()) {
			int x = (int) (e.key >>> 32)
			int y = (int) (e.key & 0xffffffffL)
			int inter = e.value
			if (2 * inter > na.get(x) + nb.get(y) - inter) matched++
		}
		int total = na.size() + nb.size()
		return total == 0 ? 1.0d : 2.0d * matched / total
	}

	/* THE TEST FIELD: 49 nucleus-like objects on a jittered 7 x 7 grid in a
	 * TEST_PX square, each an ellipse 9 to 15 px in radius with a soft edge, some
	 * touching, over a background of 100 with noise of 20, all drawn from one
	 * seed by java.util.Random, whose numbers the Java spec fixes, so every
	 * machine tests the same field.
	 */
	static NDArray testImage() {
		int w = TEST_PX
		NDArray nd = new NDArray(NDArray.DType.FLOAT32, new NDArray.Shape(NDArray.Shape.Order.C_ORDER, w, w))
		FloatBuffer f = nd.buffer().order(ByteOrder.nativeOrder()).asFloatBuffer()
		for (int i = 0; i < w * w; i++) f.put(i, 0.0f)
		Random r = new Random(20261206L)
		int g = 7
		double step = w / (double) g
		for (int gy = 0; gy < g; gy++) {
			for (int gx = 0; gx < g; gx++) {
				double cx = (gx + 0.5d) * step + (r.nextDouble() - 0.5d) * 0.4d * step
				double cy = (gy + 0.5d) * step + (r.nextDouble() - 0.5d) * 0.4d * step
				double ra = 9.0d + 6.0d * r.nextDouble()
				double rb = ra * (0.7d + 0.3d * r.nextDouble())
				double th = Math.PI * r.nextDouble()
				double amp = 400.0d + 600.0d * r.nextDouble()
				blob(f, w, cx, cy, ra, rb, th, amp)
			}
		}
		for (int i = 0; i < w * w; i++) f.put(i, (float) (f.get(i) + 100.0d + 20.0d * r.nextGaussian()))
		return nd
	}

	static void blob(FloatBuffer f, int w, double cx, double cy, double ra, double rb, double th, double amp) {
		int x0 = Math.max(0, (int) Math.floor(cx - ra - 3.0d))
		int x1 = Math.min(w - 1, (int) Math.ceil(cx + ra + 3.0d))
		int y0 = Math.max(0, (int) Math.floor(cy - ra - 3.0d))
		int y1 = Math.min(w - 1, (int) Math.ceil(cy + ra + 3.0d))
		double c = Math.cos(th)
		double s = Math.sin(th)
		for (int y = y0; y <= y1; y++) {
			for (int x = x0; x <= x1; x++) {
				double dx = x - cx
				double dy = y - cy
				double u = (dx * c + dy * s) / ra
				double v = (dy * c - dx * s) / rb
				double val = amp / (1.0d + Math.exp((Math.sqrt(u * u + v * v) - 1.0d) / 0.12d))
				int i = y * w + x
				if (val > f.get(i)) f.put(i, (float) val)
			}
		}
	}

	// ---- the clock on the step list's row -------------------------------------

	/* THE CLOCK: without it the step list sits on "Processing images:
	 * starting" for a long time, with nothing to say whether the run is
	 * working or frozen. Cellpose answers nothing until it is done, and one
	 * image can take minutes on the CPU, so while a command given a step row
	 * runs, a thread adds the time spent to the words the macro last posted on
	 * that row, once a second: "3 of 40" reads "3 of 40, 1 min 5 s".
	 *   - Only a row the macro posted running gets it. A row in any other
	 *     state, or no row (-1), is never written.
	 *   - The clock is the words', not the call's: a call that finds the row as
	 *     the clock left it, within CLOCK_GAP_MS of the last call's end, carries
	 *     on from where it stood, so an image's second pass (its nuclei) does
	 *     not set it back to 0. A new post of the macro's starts it from 0.
	 *   - It stops before the command answers, so it never writes over the
	 *     macro's next post.
	 */
	static final long CLOCK_GAP_MS = 10000L
	int clockRow = -1
	String clockBase = ""
	long clockFrom = 0L
	long clockEnded = 0L
	// What the clock last wrote on its row, written by its thread
	AtomicReference<String> clockShown = new AtomicReference<String>("")

	Thread clockOn(int row) {
		if (row == STATUS_ROW) return statusClock()
		if (row < 0) return null
		final String key = STEP_ROW + row
		String v = System.getProperty(key)
		if (v == null || !v.startsWith("running|")) return null
		long now = System.currentTimeMillis()
		boolean same = row == clockRow && now - clockEnded <= CLOCK_GAP_MS &&
			(v == clockShown.get() || v == "running|" + clockBase)
		if (!same) {
			clockRow = row
			clockBase = v.substring("running|".length())
			clockFrom = now
			clockShown.set(v)
		}
		final String words = clockBase == "" ? "running|" : "running|" + clockBase + ", "
		final long from = clockFrom
		final AtomicReference<String> shown = clockShown
		Thread t = new Thread(new Runnable() {
			void run() {
				try {
					while (true) {
						// To the next whole second of the clock, so it never shows one twice
						Thread.sleep(1000L - Math.floorMod(System.currentTimeMillis() - from, 1000L))
						String s = words + spent(System.currentTimeMillis() - from)
						System.setProperty(key, s)
						shown.set(s)
					}
				} catch (InterruptedException ignored) {
				}
			}
		})
		t.setDaemon(true)
		t.start()
		return t
	}

	/* THE STATUS BAR'S CLOCK, step row STATUS_ROW (-2): a program with no step
	 * list (a measurement) still sees that Cellpose is working. Once a second,
	 * ImageJ's status bar reads "Cellpose: working, 1 min 5 s", counted from
	 * this call's start. No row is written.
	 */
	static final int STATUS_ROW = -2

	static Thread statusClock() {
		final long from = System.currentTimeMillis()
		Thread t = new Thread(new Runnable() {
			void run() {
				try {
					while (true) {
						Thread.sleep(1000L - Math.floorMod(System.currentTimeMillis() - from, 1000L))
						IJ.showStatus("Cellpose: working, " + spent(System.currentTimeMillis() - from))
					}
				} catch (InterruptedException ignored) {
				}
			}
		})
		t.setDaemon(true)
		t.start()
		return t
	}

	void clockOff(Thread t) {
		if (t == null) return
		t.interrupt()
		try { t.join(5000L) } catch (InterruptedException ignored) { }
		clockEnded = System.currentTimeMillis()
	}

	// The time spent, as the step list shows it: 45 s, 3 min 5 s, 1 h 12 min
	static String spent(long ms) {
		long s = Math.floorDiv(ms, 1000L)
		if (s < 60L) return Long.toString(s) + " s"
		long m = Math.floorDiv(s, 60L)
		if (m < 60L) return Long.toString(m) + " min " + Long.toString(s - 60L * m) + " s"
		long h = Math.floorDiv(m, 60L)
		return Long.toString(h) + " h " + Long.toString(m - 60L * h) + " min"
	}

	// ---- an image, both ways --------------------------------------------------

	static ImageProcessor plane(ImagePlus imp, int chan) {
		return imp.getStack().getProcessor(imp.getStackIndex(chan, 1, 1))
	}

	static String check(ImagePlus imp, int ref, int chan, int nuc) {
		if (imp == null) return "image " + ref + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return imp.getTitle() + " is an RGB color image, which Cellpose cannot read here"
		if (chan < 1 || chan > imp.getNChannels()) return imp.getTitle() + " has no channel " + chan
		if (nuc != 0 && (nuc < 1 || nuc > imp.getNChannels() || nuc == chan))
			return imp.getTitle() + " has no nucleus channel " + nuc
		return ""
	}

	/* The more channels (MORE CHANNELS, above): none for cyto3, and for
	 * Cellpose-SAM each one the image has, none the channel or the nucleus
	 * channel, none twice, and no more in all than it reads. "" when they are
	 * fine.
	 */
	static String checkMore(ImagePlus imp, int chan, int nuc, int[] more, String key) {
		if (more.length == 0) return ""
		if (key != "sam") return model(key).label + " can use one channel and a nucleus channel, and no others"
		List<Integer> seen = new ArrayList<Integer>()
		seen.add(chan)
		if (nuc != 0) seen.add(nuc)
		for (int c : more) {
			if (c < 1 || c > imp.getNChannels()) return imp.getTitle() + " has no channel " + c + " to give Cellpose"
			if (seen.contains(c)) return "channel " + c + " is given to Cellpose twice"
			seen.add(c)
		}
		int most = mostChannels(key)
		if (seen.size() > most)
			return model(key).label + " can use up to " + most + " channels, and " + seen.size() + " were chosen"
		return ""
	}

	/* The channels, as the image holds them, into shared memory: [channel,
	 * nucleus channel, more channels...] along the first axis, the ones given in
	 * that order, or one plane alone. Native byte order, which numpy reads.
	 */
	static NDArray toArray(ImagePlus imp, int chan, int nuc, int[] more) {
		int w = imp.getWidth()
		int h = imp.getHeight()
		int bd = imp.getBitDepth()
		int n = 1 + (nuc == 0 ? 0 : 1) + more.length
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray.Shape shape = n == 1 ? new NDArray.Shape(NDArray.Shape.Order.C_ORDER, h, w)
			: new NDArray.Shape(NDArray.Shape.Order.C_ORDER, n, h, w)
		NDArray nd = new NDArray(dt, shape)
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		putPlane(buf, plane(imp, chan), bd)
		if (nuc != 0) putPlane(buf, plane(imp, nuc), bd)
		for (int c : more) putPlane(buf, plane(imp, c), bd)
		return nd
	}

	static void putPlane(ByteBuffer buf, ImageProcessor ip, int bd) {
		Object px = ip.getPixels()
		int n = ip.getWidth() * ip.getHeight()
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

	String segment(int id, int chan, int nuc, int[] more, double diam, int maskId, int labelsId, int row) {
		if (service == null) return "ERROR|Cellpose is not started"
		ImagePlus imp = WindowManager.getImage(id)
		String why = check(imp, id, chan, nuc)
		if (why == "") why = checkMore(imp, chan, nuc, more, serviceModel)
		if (why != "") return "ERROR|" + why
		ImagePlus mask = maskId == 0 ? null : WindowManager.getImage(maskId)
		if (maskId != 0 && (mask == null || mask.getBitDepth() != 8 || mask.getWidth() != imp.getWidth() || mask.getHeight() != imp.getHeight()))
			return "ERROR|the mask (image " + maskId + ") is not an 8-bit image of " + imp.getTitle() + "'s size"
		ImagePlus labels = labelsId == 0 ? null : WindowManager.getImage(labelsId)
		if (labelsId != 0 && (labels == null || labels.getBitDepth() != 16 || labels.getWidth() != imp.getWidth()
				|| labels.getHeight() != imp.getHeight()))
			return "ERROR|the labels image (image " + labelsId + ") is not a 16-bit image of " + imp.getTitle() + "'s size"
		NDArray img = toArray(imp, chan, nuc, more)
		NDArray out = new NDArray(NDArray.DType.INT32,
			new NDArray.Shape(NDArray.Shape.Order.C_ORDER, imp.getHeight(), imp.getWidth()))
		try {
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("out", out)
			inputs.put("diam", diam)
			taskPx = scaledPx((double) imp.getWidth() * imp.getHeight(), diam)
			Service.Task task = run(SEGMENT, inputs, row)
			int objects = ((Number) task.outputs.get("n")).intValue()
			IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
			if (mask != null) render(lab, mask.getProcessor(), imp.getWidth(), imp.getHeight())
			if (labels != null) {
				if (objects > 65535) return "ERROR|" + objects + " objects do not fit a 16-bit labels image"
				labelsOut(lab, labels.getProcessor(), imp.getWidth() * imp.getHeight())
			}
			return "OK|" + objects + "|" + ((Number) task.outputs.get("seconds")).doubleValue() + "|" +
				((Number) task.outputs.get("diameter")).doubleValue() + times(task)
		} finally {
			img.close()
			out.close()
		}
	}

	String size(int id, int chan, int nuc, int[] more, int row) {
		if (service == null) return "ERROR|Cellpose is not started"
		ImagePlus imp = WindowManager.getImage(id)
		String why = check(imp, id, chan, nuc)
		if (why == "") why = checkMore(imp, chan, nuc, more, serviceModel)
		if (why != "") return "ERROR|" + why
		NDArray img = toArray(imp, chan, nuc, more)
		try {
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			taskPx = (double) imp.getWidth() * imp.getHeight()
			Service.Task task = run(SIZE, inputs, row)
			return "OK|" + ((Number) task.outputs.get("diameter")).doubleValue() + "|" +
				((Number) task.outputs.get("seconds")).doubleValue() + times(task)
		} finally {
			img.close()
		}
	}

	// ---- z stacks (Z STACKS, above) ------------------------------------------

	String segment3d(int id, int labelsId, double diam, double aniso, double[] sm, String key, int row) {
		if (service == null) return "ERROR|Cellpose is not started"
		ImagePlus imp = WindowManager.getImage(id)
		String why = checkStack(imp, id)
		if (why != "") return "ERROR|" + why
		ImagePlus labels = labelsId == 0 ? null : WindowManager.getImage(labelsId)
		why = checkLabels(labels, labelsId, imp.getWidth(), imp.getHeight(), imp.getStackSize())
		if (why != "") return "ERROR|" + why
		if (!(diam >= 0.0d) || Double.isInfinite(diam)) return "ERROR|the diameter is 0 or more px"
		if (serviceModel == "cyto3" && diam <= 0.0d)
			return "ERROR|cyto3 needs a diameter for a z stack: its size model reads one plane"
		if (!(aniso > 0.0d) || Double.isInfinite(aniso)) return "ERROR|the anisotropy is a number over 0"
		if (key.trim() == "") return "ERROR|the stack needs a key, for rebuild3d"
		NDArray img = toStack(imp)
		NDArray out = new NDArray(NDArray.DType.INT32,
			new NDArray.Shape(NDArray.Shape.Order.C_ORDER, imp.getStackSize(), imp.getHeight(), imp.getWidth()))
		try {
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("img", img)
			inputs.put("out", out)
			inputs.put("diam", diam)
			inputs.put("aniso", aniso)
			putSmooth(inputs, sm)
			inputs.put("key", key)
			taskPx = 3.0d * Math.max(1.0d, aniso) * scaledPx((double) imp.getWidth() * imp.getHeight() * imp.getStackSize(), diam)
			return stackAnswer(run(BUILD3D + SEGMENT3D, inputs, row), out, labels)
		} finally {
			img.close()
			out.close()
		}
	}

	String rebuild3d(int labelsId, double[] sm, String key, int row) {
		if (service == null) return "ERROR|Cellpose is not started"
		ImagePlus labels = labelsId == 0 ? null : WindowManager.getImage(labelsId)
		String why = labels == null ? "the labels stack (image " + labelsId + ") is not open"
			: checkLabels(labels, labelsId, labels.getWidth(), labels.getHeight(), labels.getStackSize())
		if (why != "") return "ERROR|" + why
		NDArray out = new NDArray(NDArray.DType.INT32,
			new NDArray.Shape(NDArray.Shape.Order.C_ORDER, labels.getStackSize(), labels.getHeight(), labels.getWidth()))
		try {
			Map<String, Object> inputs = new HashMap<String, Object>()
			inputs.put("out", out)
			putSmooth(inputs, sm)
			inputs.put("key", key)
			taskPx = 3.0d * labels.getWidth() * labels.getHeight() * labels.getStackSize()
			return stackAnswer(run(BUILD3D + REBUILD3D, inputs, row), out, labels)
		} finally {
			out.close()
		}
	}

	static void putSmooth(Map<String, Object> inputs, double[] sm) {
		inputs.put("sz", sm[0])
		inputs.put("sy", sm[1])
		inputs.put("sx", sm[2])
	}

	// segment3d's and rebuild3d's answer, segment's form, the labels written into the stack
	static String stackAnswer(Service.Task task, NDArray out, ImagePlus labels) {
		int objects = ((Number) task.outputs.get("n")).intValue()
		if (objects > 65535) return "ERROR|" + objects + " objects do not fit a 16-bit labels stack"
		IntBuffer lab = out.buffer().order(ByteOrder.nativeOrder()).asIntBuffer()
		int n = labels.getWidth() * labels.getHeight()
		ImageStack st = labels.getStack()
		for (int z = 0; z < labels.getStackSize(); z++) labelsAt(lab, st.getProcessor(z + 1), z * n, n)
		return "OK|" + objects + "|" + ((Number) task.outputs.get("seconds")).doubleValue() + "|" +
			((Number) task.outputs.get("diameter")).doubleValue() + times(task)
	}

	// One plane of a labels stack from the labels at from
	static void labelsAt(IntBuffer lab, ImageProcessor ip, int from, int n) {
		for (int i = 0; i < n; i++) ip.set(i, lab.get(from + i))
	}

	// A z stack Cellpose can take: one channel, one frame, two planes or more, 8, 16 or 32-bit
	static String checkStack(ImagePlus imp, int ref) {
		if (imp == null) return "image " + ref + " is not open"
		int bd = imp.getBitDepth()
		if (bd != 8 && bd != 16 && bd != 32) return imp.getTitle() + " is an RGB color image, which Cellpose cannot read here"
		if (imp.getNChannels() != 1 || imp.getNFrames() != 1)
			return imp.getTitle() + " is not one channel's z stack: it has channels or frames"
		if (imp.getStackSize() < 2) return imp.getTitle() + " has one plane: segment it with segment"
		return ""
	}

	static String checkLabels(ImagePlus labels, int ref, int w, int h, int z) {
		if (labels == null) return "the labels stack (image " + ref + ") is not open"
		if (labels.getBitDepth() != 16 || labels.getWidth() != w || labels.getHeight() != h || labels.getStackSize() != z
				|| labels.getNChannels() != 1 || labels.getNFrames() != 1)
			return "the labels stack (image " + ref + ") is not a 16-bit stack of " + w + " x " + h + " x " + z
		return ""
	}

	// The stack's planes, as it holds them, into shared memory: z, y, x
	static NDArray toStack(ImagePlus imp) {
		int bd = imp.getBitDepth()
		NDArray.DType dt = bd == 8 ? NDArray.DType.UINT8 : (bd == 16 ? NDArray.DType.UINT16 : NDArray.DType.FLOAT32)
		NDArray nd = new NDArray(dt,
			new NDArray.Shape(NDArray.Shape.Order.C_ORDER, imp.getStackSize(), imp.getHeight(), imp.getWidth()))
		ByteBuffer buf = nd.buffer().order(ByteOrder.nativeOrder())
		ImageStack st = imp.getStack()
		for (int z = 1; z <= imp.getStackSize(); z++) putPlane(buf, st.getProcessor(z), bd)
		return nd
	}

	// The network's and the building's seconds (THE TIMES), as an answer's last two fields
	static String times(Service.Task task) {
		return "|" + ((Number) task.outputs.get("net")).doubleValue() + "|" +
			((Number) task.outputs.get("build")).doubleValue()
	}

	/* THE OUTLINE MASK, by Seeded split's rule: 255 on every labelled pixel,
	 * except a pixel of label a with an 8-neighbour of a higher label, which is
	 * background, so touching objects are parted by a one-pixel line on the
	 * lower label's side and no two are 8-connected.
	 */
	static void render(IntBuffer lab, ImageProcessor ip, int w, int h) {
		for (int y = 0; y < h; y++) {
			for (int x = 0; x < w; x++) {
				int i = y * w + x
				int a = lab.get(i)
				ip.set(i, (a != 0 && !higherNear(lab, x, y, w, h, a)) ? 255 : 0)
			}
		}
	}

	static boolean higherNear(IntBuffer lab, int x, int y, int w, int h, int a) {
		for (int dy = -1; dy <= 1; dy++) {
			int yy = y + dy
			if (yy < 0 || yy >= h) continue
			for (int dx = -1; dx <= 1; dx++) {
				int xx = x + dx
				if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue
				if (lab.get(yy * w + xx) > a) return true
			}
		}
		return false
	}

	static void labelsOut(IntBuffer lab, ImageProcessor ip, int n) {
		for (int i = 0; i < n; i++) ip.set(i, lab.get(i))
	}
}
