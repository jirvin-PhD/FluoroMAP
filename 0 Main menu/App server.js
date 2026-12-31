//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - APP SERVER
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Serves the two analysis apps (Measurement processing, Multi-replicate
// analysis) to a browser on this machine. For Measurement processing it also
// hands over the experiment's measurement results files when the operator
// presses Load from folder, and takes the export back into the experiment
// folder when they press Save to experiment folder. The launcher evaluates this file when
// an app link is clicked and opens the address ensure() returns, with a token
// from grant() on it for Measurement processing.
//
// WHY A SERVER AT ALL. The apps are a shinylive export: static files, with R
// itself running in the browser as WebAssembly. Nothing here runs R. But a
// shinylive page needs a service worker, and a browser refuses to register
// one from a file:// address, so double-clicking index.html does not work.
// http://127.0.0.1 is allowed. Java has carried an HTTP server since Java 6
// (com.sun.net.httpserver, in rt.jar on Fiji's Java 8; its own module,
// jdk.httpserver, from Java 9), so this needs nothing installed.
//
// WHAT IT MUST GET RIGHT, each of which fails silently if it does not:
//
//   - NOTHING IS EVER COMPRESSED. webR sizes each file it copies into its
//     virtual filesystem from Content-Length. A compressed body carries the
//     compressed length, so every file lands truncated: the fonts did on
//     Netlify, and every plot rendered with no text at all and no error (Shiny
//     rulebook, "The deployment is a different program from the app"). Every
//     response here sends the file's exact byte count and no Content-Encoding.
//   - .js IS SERVED AS JAVASCRIPT. A browser refuses to register a service
//     worker served under any other type, and shinylive cannot start without it.
//   - .wasm IS SERVED AS application/wasm, which streaming compilation requires.
//   - THE BROWSER CHECKS EVERY FILE ON EVERY LOAD (no-cache plus an ETag). After
//     a FluoroMAP update it must never run yesterday's app out of its cache; an
//     unchanged file costs a 304 and no body.
//   - NOTHING OUTSIDE THE BUNDLE FOLDER CAN BE REQUESTED. See Resolve().
//   - IT LISTENS ON 127.0.0.1 ONLY, so nothing else on the network can reach it
//     and Windows has no reason to raise a firewall prompt.
//
// THE DOORS WRITE TO DISK AND READ FROM IT, AND ANY WEB PAGE CAN REACH THEM.
// Every page open in the operator's browser, on any site, can send a POST to
// 127.0.0.1 with a body, and the browser asks nobody first: a fetch with mode
// "no-cors", a sendBeacon and a hidden form each delivered their body to this
// server from another site. Every other Windows account on
// the machine can reach 127.0.0.1 too. A page that could read an answer from
// here could carry the experiment's measurements off to its own site. So
// nothing is written or read unless EVERY check in Doors() passes, in this
// order, before anything of the request is read:
//
//   1. Host is exactly 127.0.0.1:<port>. A page whose own name was pointed at
//      this machine (DNS rebinding) sends its own name here, and would
//      otherwise read every answer as its own.
//   2. POST, and nothing else. A GET never writes or reads, and an OPTIONS (a
//      browser asking whether another site may send) is refused, so the
//      browser never sends that site's real request. No response carries an
//      Access-Control-* header, ever, so no other site is let read an answer.
//   3. Origin is exactly http://127.0.0.1:<port>: the app's own page.
//   4. Sec-Fetch-Site, when the browser sends it, is same-origin.
//   5. X-FluoroMAP-Token carries a token this server made. A custom header
//      also makes another site's browser ask first, which step 2 refuses, and
//      a no-cors request cannot carry one at all.
//
// TWO TOKENS, AND THE ONE IN THE ADDRESS CANNOT WRITE OR READ. grant() makes
// a LINK token, which the launcher puts on the app's address (?save=<link>).
// An address is not a secret: it passes through a command line on the way to
// the browser (rundll32, and the browser's own if it was not running), where a
// process of the same user or an administrator can read it; it can sit in a
// dialog (OpenLink's fallback) and in the page's own navigation record. So a
// link token does one thing, once: /fluoromap/check trades it for a SESSION
// token, which only the page then holds (in a script variable, never in an
// address), and the link token is gone. A link token not traded within
// LIMITS.linkMs expires. Only a session token can save, list or load. A link
// read off a command line after the page has opened is worth nothing; one
// read before is worth what the page would have had, and the page, refused its
// own check, shows no Save or Load button rather than a working one. (Another
// standard Windows account cannot read this user's command lines at all; a
// process of the same user or an administrator can already read and write
// these files directly.)
//
// Then the token, not the request, says where: each grant is bound to the
// experiment the menu had open when it opened the app, and a request never
// names a path. SaveExport() writes only a new folder under that experiment's
// _FluoroMAP Results/_RESULTS - Measurement processing/, only the export's own file names
// (EXPORT_NAMES), within the size limits, and never overwrites, ONE SAVE AT A
// TIME (saveLock; a save that cannot have it within LIMITS.lockMs is told to
// try again). Anything else is refused and leaves nothing behind. A load
// reads only the measurement routines' results files, by name and place in
// that experiment's _FluoroMAP Results: one of MEASUREMENT_NAMES at its top,
// or the results file a measurement's own folder there is named for (A
// MEASUREMENT'S OWN FOLDER, below), and only those whose first line is one
// FluoroMAP writes (MeasurementFile()): the most a stolen session token reads
// is what the page it was stolen from could.
//
// WHAT NONE OF THESE CHECKS STOPS: A SERVICE WORKER LEFT AT THE APPS' ADDRESS.
// Any program on the machine, another Windows account's included, may listen
// on a port while no FluoroMAP server does. A page it serves there, to a
// browser sent there or restoring an app tab, can register a service worker
// for that address, which the browser keeps; were the menu to open the app at
// that address later, the worker would see the address with its link token,
// and every request the page makes, before the page does, and could list,
// read and save as the page would (shown with headless Chrome on a fixed
// port). A website
// alone cannot do it. So the address is a new one each Fiji session (A PORT
// DRAWN AT RANDOM, below): a worker left at an earlier session's address, or
// any other, is at one this session never uses, and none can be left at this
// session's before it exists. What is left: a program that takes a port
// after its session ends can serve a false app to a tab still open at that
// address, and take whatever is then uploaded into that tab; nothing it does
// reaches a later session, whose address it does not know.
//
// NOTHING HOLDS THE SERVER FOREVER, WHERE THE JDK LETS US SAY SO. The JDK's
// server takes two limits from system properties - a request must arrive whole
// within MAX_REQ_SECONDS, a response go within MAX_RSP_SECONDS - and reads them
// ONCE PER JVM, into static finals, when its first server is made. So Start()
// sets them, where nobody has, only when this is the first server in the JVM
// that FluoroMAP knows of, and says so in LIMITS_PROPERTY ("armed"). Then, and
// only then, the pool is capped at POOL_THREADS, a queue behind it: a client
// that opens connections and never finishes them (slowloris) is cut off, and a
// flood of them cannot grow threads in Fiji's JVM without bound. In a JVM where
// a server ran first without them (an older copy of this file, replaced by
// Ensure() after an update), the limits cannot take effect until Fiji
// restarts, and a capped pool with no timer would starve for good: the pool is
// then uncapped, as it always was. Another plugin making a JDK server earlier
// in the JVM would also disarm them, unseen; nothing in Fiji does today.
//
// The timer starts at a request's first byte, before it waits for a thread,
// and runs until its whole body is read: queue time counts. Measured
// with 32 threads, 32 clients that asked for
// a large file and never read it had every later request dropped as it
// queued. So POOL_THREADS is large, and MAX_RSP_SECONDS short (a static file
// leaves over the loopback in milliseconds, a results file of LIMITS.read in
// seconds; a save's answer is sent after its body is read, so it never meets
// it). A co-resident account can still slow a
// localhost service; it now takes hundreds of sockets, not tens.
//
// NOT jdk.httpserver.maxConnections, the JDK's own cap on open connections.
// Measured (Java 21): once ninety stalled clients reached a cap of
// 64, the server refused every new connection for good, the flood long gone;
// without the cap it answered throughout.
//
// The limits are JVM-wide: any later JDK server in Fiji's JVM gets them too.
//
// ONE SERVER PER FIJI SESSION. It is kept in the Java system properties, so a
// second click, or a reopened main menu, reuses it rather than starting another
// on another port. It is replaced only when the folder it serves or this file
// changes, and a replacement drops every grant: an app opened before it can no
// longer save until it is opened again from the menu. It runs on daemon
// threads and ends when Fiji does; an app already open in a browser keeps
// whatever it has loaded.
//
// A PORT DRAWN AT RANDOM, FOR EACH SERVER. Ensure() takes the first free one of
// PORT_TRIES drawn by SecureRandom from PORT_FIRST to PORT_LAST, about 40,000
// addresses, so no program can have prepared it (WHAT NONE OF THESE CHECKS
// STOPS, above), and one that tried every port would need the browser to open
// each. The browser keeps a cache for each address, so each session's first
// open is a first visit; measured (headless
// Chrome on the desktop), it took as long as an open at the address of the
// session before, about 9 s either way, within the spread between runs: the
// start is webR's own work, not fetching. An address from an earlier session
// leads nowhere; the apps open from the menu.
//
// WRITTEN TO THE INTERSECTION OF RHINO AND NASHORN, like the launcher. The file
// is one expression; eval() of it returns the object at the bottom, so it
// defines no globals in the evaluating scope. Every Java string is turned into
// a script string ("" + x) before it is compared: Rhino hands back
// java.lang.String objects, which are never === a script string.
//
// Java longs are wrapped in Number() before use. Nashorn on Java 8 can hand a
// long back as a java.lang.Long object, which compares false with === against
// a JavaScript number.
//////////////////////////////////////////////////////////////////////////////

(function () {

var JFile         = Packages.java.io.File;
var JString       = Packages.java.lang.String;
var JSystem       = Packages.java.lang.System;
var JThread       = Packages.java.lang.Thread;
var JHashMap      = Packages.java.util.HashMap;
var ConcurrentMap = Packages.java.util.concurrent.ConcurrentHashMap;
var Files         = Packages.java.nio.file.Files;
var Executors     = Packages.java.util.concurrent.Executors;
var ThreadFactory = Packages.java.util.concurrent.ThreadFactory;
var PoolExecutor  = Packages.java.util.concurrent.ThreadPoolExecutor;
var BlockingQueue = Packages.java.util.concurrent.LinkedBlockingQueue;
var TimeUnit      = Packages.java.util.concurrent.TimeUnit;
var InetAddress   = Packages.java.net.InetAddress;
var SocketAddress = Packages.java.net.InetSocketAddress;
var URLDecoder    = Packages.java.net.URLDecoder;
var SecureRandom  = Packages.java.security.SecureRandom;
var MessageDigest = Packages.java.security.MessageDigest;
var ZipInput      = Packages.java.util.zip.ZipInputStream;
var FileOut       = Packages.java.io.FileOutputStream;
var FileIn        = Packages.java.io.FileInputStream;
var JArray        = Packages.java.lang.reflect.Array;
var JByte         = Packages.java.lang.Byte;
var ReentrantLock = Packages.java.util.concurrent.locks.ReentrantLock;
var HttpServer    = Packages.com.sun.net.httpserver.HttpServer;
var HttpHandler   = Packages.com.sun.net.httpserver.HttpHandler;

var HOST     = "127.0.0.1";
// Above the ports development servers and common services use (3000, 5000,
// 8000, 8080 and the like), most of the range Windows hands out for outgoing
// connections included: a port taken there is passed over like any other.
var PORT_FIRST = 20000;
var PORT_LAST  = 59999;
var PORT_TRIES = 20;
var PROPERTY = "fluoromap.appserver";

// `n` different ports from PORT_FIRST to PORT_LAST, drawn by SecureRandom: the
// list Ensure() hands to Start(), which takes the first that is free.
function RandomPorts(n) {
	var rnd = new SecureRandom(), out = [];
	while (out.length < n) {
		var port = PORT_FIRST + Number(rnd.nextInt(PORT_LAST - PORT_FIRST + 1));
		if (out.indexOf(port) < 0) out.push(port);
	}
	return out;
}

// The doors. Their paths and header are restated in the page's script in
// "FluoroMAP Measurement processing.R" (the EXPERIMENT FOLDER block): move one,
// move the other.
var DOOR_PREFIX  = "/fluoromap/";
var CHECK_PATH   = "/fluoromap/check";
var SAVE_PATH    = "/fluoromap/save";
var LIST_PATH    = "/fluoromap/list";
var READ_PATH    = "/fluoromap/read";
var TOKEN_HEADER = "X-FluoroMAP-Token";

// Where a save lands. The results folder's name is ResultsFolderName() below, a
// copy of the launcher's and of the blocks' (a test runs this copy against
// their table), and a results folder is known by its name (IsResultsFolder),
// as the launcher and the blocks know it: change one, change the others.
var SAVE_DIR = "_RESULTS - Measurement processing";

/* WHAT A LOAD MAY READ, IN TWO PLACES, and nothing whose first line FluoroMAP
 * did not write (MEASUREMENT_HEADERS), so a file another tool left under one
 * of these names is not read either.
 *
 * AT THE TOP OF THE RESULTS FOLDER, these names exactly: the one results file
 * per routine an older experiment holds there. No routine writes these; the
 * list is frozen at these thirteen (verify.sh's probe05_save_door holds it to
 * them), so an older experiment still loads. Nothing else at the top is read.
 *
 * IN A MEASUREMENT'S OWN FOLDER, one level down (A MEASUREMENT'S OWN FOLDER,
 * below): only the results files its name says it holds. Nothing else in it
 * (its settings, Diagnostics/, Masks/), and nothing in any other folder
 * (_RESULTS - Measurement processing/ and whatever an operator unpacked there,
 * a condition, a folder below a measurement's own).
 */
var MEASUREMENT_NAMES = [
	"_CellMorphologyResults.csv",
	"_ColocalizationResults.csv",
	"_CompartmentResults.csv",
	"_DispersionResults.csv",
	"_FRAPResults.csv",
	"_IntensityResults.csv",
	"_MitoMorphology3DResults.csv",
	"_MitoMorphologyResults.csv",
	"_NuclearMorphologyResults.csv",
	"_PunctaCount3DResults.csv",
	"_PunctaCountResults.csv",
	"_TimecourseMergedResults.csv",
	"_TimecourseResults.csv"
];

/* A MEASUREMENT'S OWN FOLDER: "_Measurement - <Name>", directly in the results
 * folder, where <Name> is the program's name (each routine's MeasureName),
 * then "-" and the mask's name when a mask was used:
 * "_Measurement - Intensity-Mitochondrial_Mask". Its results file is
 * "_<Name> Results.csv", Timecourse's merged series also
 * "_<Name> Merged Results.csv", and a row per nucleus (Many nuclei, Many
 * nuclei 3D, Puncta count 3D in their Many_Nuclei_Mask) also
 * "_<Name> Nucleus Results.csv"; nothing else in the folder is a results
 * file.
 *
 * THE RULE FOR <Name> (MEASURE_NAME, IsMeasureName): letters, digits, space,
 * _ and -, starting with a letter or digit, not ending in a space, at most
 * MEASURE_NAME_MAX characters. So no path separator, dot, colon or wildcard
 * can be in one, and a folder of any other name, "_Measurement - " in other
 * capitals included, is not a measurement's. verify.sh's probe05_save_door
 * holds every routine's MeasureName to it.
 *
 * ON THE WIRE a file in one is "<folder>/<file>", one forward slash:
 * "_Measurement - Intensity/_Intensity Results.csv". A list names them so,
 * and a read takes exactly that form, its file one its folder is named for.
 */
var MEASURE_PREFIX = "_Measurement - ";
var MEASURE_NAME = /^[A-Za-z0-9][A-Za-z0-9 _-]*$/;
var MEASURE_NAME_MAX = 100;

// True when `name` is a <Name> a measurement's folder may carry.
function IsMeasureName(name) {
	var s = "" + name;
	return s.length <= MEASURE_NAME_MAX && MEASURE_NAME.test(s) && s.charAt(s.length - 1) !== " ";
}

// The <Name> a folder's own name carries, or null when it is not a
// measurement's folder by its name.
function MeasureNameOf(folder) {
	var s = "" + folder;
	if (s.indexOf(MEASURE_PREFIX) !== 0) return null;
	var name = s.substring(MEASURE_PREFIX.length);
	return IsMeasureName(name) ? name : null;
}

// The results files a measurement's folder named for `name` may hold, in the
// order a list names them.
function MeasureFiles(name) {
	return ["_" + name + " Results.csv", "_" + name + " Merged Results.csv", "_" + name + " Nucleus Results.csv"];
}

/* THE FIRST LINE FLUOROMAP WRITES IN ONE: its identifier columns, first and in
 * this order (the measurement block's TidyResultsCSV, which rewrites every
 * file it can), or, in a file TidyResultsCSV could not rewrite, the Label
 * column of ImageJ's saveAs, after its row-number column or without one.
 * Measurement processing reads both. Tested on the file's first
 * HEADER_BYTES, which hold the start of any such line.
 */
var MEASUREMENT_HEADERS = [
	/^Condition,Image,Selection,Channel,Measurement,Object(,|\r|\n)/,
	/^ ,Label(,|\r|\n)/,
	/^Label(,|\r|\n)/
];
var HEADER_BYTES = 4096;

/* THE NAME OF AN EXPERIMENT'S RESULTS FOLDER: "_FluoroMAP Results - " and the
 * experiment folder's own name, without the characters no folder name holds,
 * or plain "_FluoroMAP Results" when none is left (a drive root). A copy of
 * ResultsFolderName in the launcher and the two macro blocks, kept byte for
 * byte; verify.sh runs it against their table.
 */
function ResultsFolderName(root) {
	var name = "" + root;
	if (name.charAt(name.length - 1) === "/") name = name.substring(0, name.length - 1);
	if (name.charAt(name.length - 1) === "\\") name = name.substring(0, name.length - 1);
	name = name.substring(Math.max(name.lastIndexOf("/"), name.lastIndexOf("\\")) + 1);
	name = name.replace(/[\/\\:*?"<>|]/g, "");
	return name === "" ? "_FluoroMAP Results" : "_FluoroMAP Results - " + name;
}

/* TRUE WHEN A FOLDER IS A RESULTS FOLDER BY ITS NAME: its own name, less any
 * trailing separator, starts "_FluoroMAP Results" in any case, as every name
 * ResultsFolderName gives does, or the same without the underscore, as an
 * earlier version named it. Nothing inside the folder says what it is. The
 * launcher's IsResultsFolder, and the blocks' IsResultsFolder and
 * IsReservedFolder, test the same prefix.
 */
function IsResultsFolder(path) {
	var name = ("" + path).replace(/[\\\/]+$/, "");
	name = name.substring(Math.max(name.lastIndexOf("/"), name.lastIndexOf("\\")) + 1);
	return /^_?fluoromap results/i.test(name);
}

/* WHAT A SAVE MAY WRITE: the files Measurement processing's Download puts in its
 * zip, by their exact names (the EXPORT block of the app), and nothing else.
 * A Plot is one of four formats, named for the tool that drew it; the
 * Replicate Data file carries the experiment date as typed, its slashes made
 * hyphens. Every pattern is anchored and none admits a path separator, so an
 * entry that passes is one file name in one folder.
 */
var EXPORT_NAMES = [
	/^Summary\.csv$/,
	/^Settings\.json$/,
	/^Source data\.csv$/,
	/^Outliers\.csv$/,
	/^Replicate Data \([0-9]{1,4}-[0-9]{1,2}-[0-9]{1,4}\)\.csv$/,
	/^Plot( - Distribution| - Scatter)?\.(png|tiff|pdf|svg)$/
];
var REQUIRED_NAMES = ["Settings.json", "Summary.csv"];

/* THE LIMITS. Generous for any real export (a Source data file of 100,000
 * selections and 300 measurements is about 0.5 GB), and there so a fault in the
 * page, or a zip that unpacks to far more than it weighs, cannot fill the disk.
 * A load sends one results file at a time, of at most `read` bytes: more than
 * Measurement processing can parse in a browser, so no real file meets it.
 * A test passes smaller ones to Start().
 */
var LIMITS = {
	body:     2147483648,   // the request, bytes: 2 GiB
	unpacked: 4294967296,   // every entry together once unpacked: 4 GiB
	entries:  6,            // Plot, Summary, Replicate Data, Settings, Source data, Outliers
	grants:   32,           // tokens kept at once; expired links go first, then links, then sessions
	linkMs:   900000,       // a link token not traded for a session token in 15 min expires
	lockMs:   10000,        // how long a save waits for the one before it to finish
	read:     1073741824    // one results file a load reads, bytes: 1 GiB
};

// The JDK server's own limits (see NOTHING HOLDS THE SERVER FOREVER above).
// The request limit covers a whole save, body, unpacking and writing
// included: 300 s takes the 4 GiB limit to a disk writing 15 MB/s (a 1 GiB
// export saved in 5 s to the desktop's SSD, measured).
var MAX_REQ_SECONDS = "300";
var MAX_RSP_SECONDS = "60";
// A blocked thread costs little; a browser opens six connections to a server.
var POOL_THREADS = 256;
// Set by the first Start() in a JVM, before its server is made: "armed" when
// the JDK limits are this file's (NOTHING HOLDS THE SERVER FOREVER).
var LIMITS_PROPERTY = "fluoromap.appserver.jdklimits";

// Anything not named here goes out as application/octet-stream, which is what
// webR expects for the fonts, archives and data files it fetches.
var TYPES = {
	html:  "text/html; charset=utf-8",
	js:    "text/javascript; charset=utf-8",
	mjs:   "text/javascript; charset=utf-8",
	cjs:   "text/javascript; charset=utf-8",
	css:   "text/css; charset=utf-8",
	json:  "application/json",
	wasm:  "application/wasm",
	svg:   "image/svg+xml",
	png:   "image/png",
	woff2: "font/woff2",
	txt:   "text/plain; charset=utf-8"
};

function TypeOf(name) {
	var dot = name.lastIndexOf(".");
	var ext = dot < 0 ? "" : name.substring(dot + 1).toLowerCase();
	return TYPES.hasOwnProperty(ext) ? TYPES[ext] : "application/octet-stream";
}

/* THE FILE A REQUEST PATH NAMES, OR null. The path arrives percent-decoded, so
 * %2e%2e is already "..". Refused outright: any ".." segment, a backslash, a
 * colon (a drive letter, or an NTFS stream such as "app.json::$DATA"), a NUL,
 * and a Windows device name (CON, NUL, COM1 ...) in any segment. Then the
 * canonical path must still sit inside the bundle, which catches a link out of
 * the folder.
 *
 * THE DEVICE NAMES ARE CHECKED BY NAME BECAUSE CONTAINMENT CANNOT SEE THEM.
 * Java canonicalises "<bundle>/CON" to a path inside the bundle, so that test
 * passes it. What refuses it today is exists(), which reports false for CON,
 * nul, con.txt, COM1 and LPT1.js [measured, Java 8 on Windows 11]; that is the
 * filesystem's answer on one Windows version, so the name check stays as well.
 */
var DEVICE = /^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\..*)?$/i;

function Resolve(root, rootCanon, path) {
	if (path.charAt(0) !== "/") return null;
	if (/[\\:\u0000]/.test(path)) return null;
	var parts = path.split("/");
	for (var i = 0; i < parts.length; i++) {
		if (parts[i] === ".." || DEVICE.test(parts[i])) return null;
	}
	var file = new JFile(root, path.substring(1));
	var canon;
	try {
		canon = "" + file.getCanonicalPath();
	} catch (e) {
		return null;    // a name Windows cannot form at all, such as one ending in a space
	}
	if (canon !== rootCanon && canon.indexOf(rootCanon + JFile.separator) !== 0) return null;
	return file.exists() ? file : null;
}

function Handle(ex, root, rootCanon, log) {
	var method = "", path = "", status = 500, bytes = 0, sent = false, failure = "";
	try {
		method = "" + ex.getRequestMethod();
		path = "" + ex.getRequestURI().getPath();
		var out = ex.getResponseHeaders();

		if (method !== "GET" && method !== "HEAD") {
			status = 405;
			out.set("Allow", "GET, HEAD");
			ex.sendResponseHeaders(status, -1);
			sent = true;
			return;
		}

		var file = Resolve(root, rootCanon, path);
		if (file !== null && file.isDirectory()) {
			// Without the slash, the page's relative paths (../shinylive/) would
			// resolve one level too high.
			if (path.charAt(path.length - 1) !== "/") {
				status = 301;
				out.set("Location", "" + ex.getRequestURI().getRawPath() + "/");
				ex.sendResponseHeaders(status, -1);
				sent = true;
				return;
			}
			file = new JFile(file, "index.html");
			if (!file.isFile()) file = null;
		}
		if (file === null) {
			status = 404;
			ex.sendResponseHeaders(status, -1);
			sent = true;
			return;
		}

		var length = Number(file.length());
		var etag = "\"" + length + "-" + Number(file.lastModified()) + "\"";
		out.set("Content-Type", TypeOf("" + file.getName()));
		out.set("Cache-Control", "no-cache");
		out.set("ETag", etag);

		var asked = ex.getRequestHeaders().getFirst("If-None-Match");
		if (asked !== null && ("" + asked) === etag) {
			status = 304;
			ex.sendResponseHeaders(status, -1);
			sent = true;
			return;
		}

		status = 200;
		if (method === "HEAD" || length === 0) {
			// -1 is "no body". 0 would mean "chunked", which sends no length at all.
			out.set("Content-Length", "" + length);
			ex.sendResponseHeaders(status, -1);
			sent = true;
			return;
		}
		ex.sendResponseHeaders(status, length);
		sent = true;
		Files.copy(file.toPath(), ex.getResponseBody());
		bytes = length;
	} catch (e) {
		status = 500;
		failure = "" + e;
		if (!sent) {
			try { ex.sendResponseHeaders(status, -1); } catch (ignored) { }
		}
	} finally {
		ex.close();
		if (log) {
			try { log(method, path, status, bytes, failure); } catch (ignored) { }
		}
	}
}

// ===========================================================================
// the save door
// ===========================================================================

/* A refusal the door explains to the page that asked. Thrown, and told apart
 * from a Java exception by its `refusal` flag. Only a request that passed every
 * check in Doors() is ever told why: before that, a refusal carries no body.
 */
function Refusal(status, words) {
	return { refusal: true, status: status, words: words };
}

/* ONE value of a request header, or null when it is missing or sent more than
 * once. Two Host or Origin headers are not two chances to match. */
function OneHeader(headers, name) {
	var all = headers.get(name);
	if (all === null || Number(all.size()) !== 1) return null;
	return "" + all.get(0);
}

function Hex(bytes) {
	var s = "";
	for (var i = 0; i < bytes.length; i++) {
		var b = (bytes[i] & 0xff).toString(16);
		s += (b.length < 2 ? "0" : "") + b;
	}
	return s;
}

function NewBytes(n) {
	return JArray.newInstance(JByte.TYPE, n);
}

// 128 random bits from the platform's secure source, as 32 hex digits.
function NewToken() {
	var b = NewBytes(16);
	new SecureRandom().nextBytes(b);
	return Hex(b);
}

/* THE REAL PATH OF A FOLDER, links and junctions followed, or null. Compared
 * rather than the canonical path because on Windows getCanonicalPath() does not
 * follow a junction, and a Measurement processing junction pointing elsewhere
 * would pass it. */
function RealPath(file) {
	try {
		return "" + file.toPath().toRealPath();
	} catch (e) {
		return null;
	}
}

/* THE FOLDER A SAVE GOES UNDER, AND THE ONE A LOAD READS: the experiment's own
 * results folder, <experiment>/<ResultsFolderName(experiment)>, or the folder
 * chosen when its own name is a results folder's (IsResultsFolder: a results
 * folder chosen directly, which the menu reads at that level). null
 * otherwise, and so no Save and no Load:
 *   - an experiment with no results has nowhere for a save to go, and the
 *     experiment folder itself is never written to, since Setup reads every
 *     folder in it as a condition;
 *   - an experiment whose own results folder is missing while another of its
 *     folders is named as one (saved by an earlier version, or the experiment
 *     folder renamed since) is one every macro
 *     refuses (RefuseMisnamedResults) and the menu shows no marks for, so a
 *     save never lands in that other folder either. Only the own name is
 *     looked for;
 *   - a results folder copied out and renamed to anything else is not known
 *     for one, since nothing inside it says what it is.
 */
function ResultsFolderOf(experimentPath) {
	var exp = new JFile("" + experimentPath);
	var own = new JFile(exp, ResultsFolderName(experimentPath));
	if (own.isDirectory()) return RealPath(own);
	if (exp.isDirectory() && IsResultsFolder("" + exp.getName())) return RealPath(exp);
	return null;
}

/* Puts one grant in the table and returns its new token: `kind` "link" or
 * "session", bound to `results` (a real path) and named for `experiment`.
 * Room is made in this order: every expired link goes; then, at
 * `limits.grants`, the oldest link, and only when there is no link, the oldest
 * session. Only the menu makes links (grant()), so this cannot be driven from
 * outside; it keeps a long-open page's session alive while the menu opens the
 * app again and again. */
function AddGrant(grants, results, experiment, kind, limits) {
	var now = Now();
	var keys = grants.keySet().toArray();
	for (var e = 0; e < keys.length; e++) {
		var old = grants.get(keys[e]);
		if (old !== null && ("" + old.get("kind")) === "link"
		        && now - Number("" + old.get("made")) > limits.linkMs) {
			grants.remove(keys[e], old);
		}
	}
	keys = grants.keySet().toArray();
	if (keys.length >= limits.grants) {
		var oldest = null, oldestAt = 0, oldestLink = false;
		for (var i = 0; i < keys.length; i++) {
			var held = grants.get(keys[i]);
			if (held === null) continue;
			var isLink = ("" + held.get("kind")) === "link";
			var at = Number("" + held.get("made"));
			if (oldest === null || (isLink && !oldestLink) || (isLink === oldestLink && at < oldestAt)) {
				oldest = keys[i]; oldestAt = at; oldestLink = isLink;
			}
		}
		if (oldest !== null) grants.remove(oldest);
	}
	var g = new JHashMap();
	g.put("results", "" + results);
	g.put("experiment", "" + experiment);
	g.put("kind", kind);
	g.put("made", "" + now);
	var token = NewToken();
	grants.put(token, g);
	return token;
}

// Milliseconds on the JVM's monotonic clock: a change to the wall clock moves
// no link's expiry.
function Now() {
	return Number(TimeUnit.NANOSECONDS.toMillis(JSystem.nanoTime()));
}

// `limits` as given, each missing entry from LIMITS: a test's partial set
// never switches a check off.
function WithDefaults(limits) {
	var out = {};
	for (var k in LIMITS) {
		if (LIMITS.hasOwnProperty(k)) out[k] = (limits && typeof limits[k] === "number") ? limits[k] : LIMITS[k];
	}
	return out;
}

/* A LINK TOKEN FOR ONE EXPERIMENT, or null when it has no _FluoroMAP Results to
 * save into. `grants` defaults to this session's server's (ensure() must have
 * run); a test passes its own, and its limits. A link token can only be
 * traded, once, for a session token (TWO TOKENS, in the header).
 */
function Grant(experimentPath, grants, limits) {
	if (!grants) {
		var record = JSystem.getProperties().get(PROPERTY);
		if (record === null || record === undefined) return null;
		grants = record.get("grants");
		if (grants === null || grants === undefined) return null;
	}
	if (experimentPath === null || experimentPath === undefined || ("" + experimentPath) === "") return null;
	var results = ResultsFolderOf(experimentPath);
	if (results === null) return null;
	return AddGrant(grants, results, "" + new JFile("" + experimentPath).getName(), "link", WithDefaults(limits));
}

/* The grant a token names, as { token, grant }, or null. Compared in constant
 * time against every grant, so how long a refusal takes says nothing about how
 * near a guess was. */
function FindGrant(grants, token) {
	if (token === null || !/^[0-9a-f]{32}$/.test(token)) return null;
	var want = new JString(token).getBytes("UTF-8");
	var keys = grants.keySet().toArray();
	var found = null;
	for (var i = 0; i < keys.length; i++) {
		if (MessageDigest.isEqual(new JString("" + keys[i]).getBytes("UTF-8"), want)) {
			var g = grants.get(keys[i]);
			if (g !== null) found = { token: keys[i], grant: g };
		}
	}
	return found;
}

/* THE FOLDER NAME A SAVE ASKS FOR, made safe: one path component, never a
 * path. Only letters, digits, space and _ . , ( ) + - survive; anything else
 * becomes _, so no separator, colon, wildcard or control character is left.
 * No dot or space at either end (Windows drops a trailing one, and a leading
 * dot is the door's own unfinished-save prefix), at most 120 characters, and a
 * Windows device name gets a leading _. Empty becomes "FluoroMAP", the app's
 * own fallback for an export with no title.
 *
 * NOR THE NAME OF A SELECTION FOLDER. _RESULTS - Measurement processing/ sits beside the
 * condition folders, and the measurement routines (ResolveResultsPath,
 * BuildFileList) and the menu (MeasuredRoot, ResultExists) take any folder
 * there holding one of these as a condition that was segmented or exported.
 * The folders here hold no such folder, so they are passed over; a save named
 * as one of these would be read as one. They get a leading _ too.
 */
var SELECTION_LIKE = /^(individual selections|individual cells|3d selections|timecourse selections|timecourse 3d selections|frap series|cellprofiler images|3d colocalization images|timecourse colocalization images|timecourse 3d colocalization images|merged|rejected images)$/i;

function FolderName(asked) {
	var s = (asked === null || asked === undefined) ? "" : "" + asked;
	s = s.replace(/[^A-Za-z0-9 _.,()+\-]/g, "_");
	s = s.replace(/^[ .]+/, "").replace(/[ .]+$/, "");
	if (s.length > 120) s = s.substring(0, 120).replace(/[ .]+$/, "");
	if (s === "") s = "FluoroMAP";
	if (DEVICE.test(s) || DEVICE.test(s.split(".")[0]) || SELECTION_LIKE.test(s)) s = "_" + s;
	return s;
}

// True when `name` is one of the export's files.
function ExportName(name) {
	for (var i = 0; i < EXPORT_NAMES.length; i++) {
		if (EXPORT_NAMES[i].test(name)) return true;
	}
	return false;
}

function QueryValue(rawQuery, key) {
	if (rawQuery === null) return null;
	var pairs = ("" + rawQuery).split("&");
	for (var i = 0; i < pairs.length; i++) {
		var cut = pairs[i].indexOf("=");
		if (cut > 0 && pairs[i].substring(0, cut) === key) {
			try {
				return "" + URLDecoder.decode(pairs[i].substring(cut + 1), "UTF-8");
			} catch (e) {
				throw Refusal(400, "The request's " + key + " could not be read.");
			}
		}
	}
	return null;
}

/* The grant's _FluoroMAP Results folder, if it is still the folder it was:
 * still a folder, and still at the same real path. Renamed, moved, or replaced
 * by a link or junction, it is not. */
function GrantedResults(grant) {
	var results = "" + grant.get("results");
	var dir = new JFile(results);
	if (!dir.isDirectory() || RealPath(dir) !== results) {
		throw Refusal(409, "The experiment's _FluoroMAP Results folder is no longer where it was when "
		              + "Measurement processing was opened. Open it again from the FluoroMAP menu.");
	}
	return dir;
}

function RemoveTree(dir) {
	if (dir === null || !dir.exists()) return;
	var kids = dir.listFiles();
	if (kids !== null) {
		for (var i = 0; i < kids.length; i++) kids[i]["delete"]();
	}
	dir["delete"]();
}

/* WRITES ONE EXPORT, streamed from the request into a fresh folder, and returns
 * the folder's name. Nothing is read until Doors() has passed the request.
 *
 * The entries go into a folder of the door's own (".saving-<random>", under
 * _RESULTS - Measurement processing/), each created new; only when every entry is
 * written, and the set is a whole export, is that folder renamed to its name.
 * A rename never replaces: an existing folder of that name moves the save to
 * "<name> (2)" and on. Any refusal or fault removes what this request made, the
 * Measurement processing folder included when this request created it and it
 * is still empty.
 */
function SaveExport(ex, grant, limits) {
	var h = ex.getRequestHeaders();
	if (h.getFirst("Transfer-Encoding") !== null) throw Refusal(411, "FluoroMAP could not tell the size of the export, so nothing was saved. Save it again.");
	var type = OneHeader(h, "Content-Type");
	if (type === null || type.toLowerCase() !== "application/zip") throw Refusal(415, "Only an export zip can be saved.");
	var lengthText = OneHeader(h, "Content-Length");
	if (lengthText === null || !/^[0-9]{1,12}$/.test(lengthText)) throw Refusal(411, "FluoroMAP could not tell the size of the export, so nothing was saved. Save it again.");
	var length = Number(lengthText);
	if (length <= 0) throw Refusal(400, "The export was empty.");
	if (length > limits.body) throw Refusal(413, "The export is too large to save.");
	var name = FolderName(QueryValue(ex.getRequestURI().getRawQuery(), "name"));

	var results = GrantedResults(grant);
	var resultsReal = "" + grant.get("results");
	var mp = new JFile(results, SAVE_DIR);
	var madeMp = false;
	if (mp.exists() && !mp.isDirectory()) {
		throw Refusal(409, "_FluoroMAP Results holds a file named " + SAVE_DIR + ", so nothing can be saved there.");
	}
	if (!mp.exists()) {
		if (!mp.mkdir()) throw Refusal(500, "The " + SAVE_DIR + " folder could not be made.");
		madeMp = true;
	}

	var tmp = null, finished = false;
	try {
		if (RealPath(mp) !== resultsReal + JFile.separator + SAVE_DIR) {
			throw Refusal(409, "The " + SAVE_DIR + " folder is a link to somewhere outside _FluoroMAP Results, so nothing was saved.");
		}
		for (var t = 0; t < 5 && tmp === null; t++) {
			var candidate = new JFile(mp, ".saving-" + NewToken().substring(0, 12));
			if (candidate.mkdir()) tmp = candidate;
		}
		if (tmp === null) throw Refusal(500, "A folder for the save could not be made.");
		var tmpReal = RealPath(tmp);
		if (tmpReal !== resultsReal + JFile.separator + SAVE_DIR + JFile.separator + tmp.getName()) {
			throw Refusal(409, "The folder made for this save was moved, so nothing was saved.");
		}

		var zin = new ZipInput(ex.getRequestBody());
		var seen = {}, count = 0, total = 0;
		var buf = NewBytes(65536);
		var entry;
		try {
			while ((entry = zin.getNextEntry()) !== null) {
				var entryName = "" + entry.getName();
				if (entry.isDirectory() || !ExportName(entryName)) {
					throw Refusal(400, "The export includes a file that does not belong in it: " + FolderName(entryName));
				}
				var key = entryName.toLowerCase();
				if (seen.hasOwnProperty(key)) throw Refusal(400, "The export holds " + entryName + " twice.");
				seen[key] = true;
				count++;
				if (count > limits.entries) throw Refusal(400, "The export has too many files.");

				var target = new JFile(tmp, entryName);
				if (("" + target.getParentFile().getPath()) !== ("" + tmp.getPath()) || !target.createNewFile()) {
					throw Refusal(400, "The export's file " + entryName + " could not be saved.");
				}
				var out = new FileOut(target);
				try {
					var n;
					while ((n = zin.read(buf, 0, buf.length)) > 0) {
						total += n;
						if (total > limits.unpacked) throw Refusal(413, "The export is too large to save once it is unzipped.");
						// A full disk is not a bad zip, and is told apart from one
						try {
							out.write(buf, 0, n);
						} catch (w) {
							throw Refusal(500, "The export could not be written. The disk may be full.");
						}
					}
				} finally {
					out.close();
				}
			}
		} catch (e) {
			if (e && e.refusal === true) throw e;
			throw Refusal(400, "The export could not be read as a zip.");
		}
		for (var r = 0; r < REQUIRED_NAMES.length; r++) {
			if (!seen.hasOwnProperty(REQUIRED_NAMES[r].toLowerCase())) {
				throw Refusal(400, "The export has no " + REQUIRED_NAMES[r] + ".");
			}
		}

		for (var k = 1; k <= 99; k++) {
			var folder = k === 1 ? name : name + " (" + k + ")";
			var dest = new JFile(mp, folder);
			if (dest.exists()) continue;
			/* Windows refuses the move while anything reads a file in the folder,
			 * as OneDrive and virus scanners do just after a write, so it is
			 * tried again for two seconds
			 */
			for (var tries = 0; tries < 10 && !dest.exists(); tries++) {
				if (tries > 0) Packages.java.lang.Thread.sleep(200);
				if (tmp.renameTo(dest)) {
					finished = true;
					return folder;
				}
			}
			if (!dest.exists()) throw Refusal(500, "The saved files could not be put in their folder.");
		}
		throw Refusal(409, "There are already 99 saves of " + name + ". Rename one and save again.");
	} finally {
		if (!finished) {
			RemoveTree(tmp);
			if (madeMp) {
				var left = mp.listFiles();
				if (left !== null && left.length === 0) mp["delete"]();
			}
		}
	}
}

function SendJson(ex, status, obj) {
	var out = ex.getResponseHeaders();
	out.set("Cache-Control", "no-store");
	out.set("X-Content-Type-Options", "nosniff");
	if (obj === null) {
		ex.sendResponseHeaders(status, -1);
		return;
	}
	var body = new JString(JSON.stringify(obj)).getBytes("UTF-8");
	out.set("Content-Type", "application/json; charset=utf-8");
	ex.sendResponseHeaders(status, body.length);
	ex.getResponseBody().write(body);
}

/* True when the file's first HEADER_BYTES open with a line FluoroMAP writes
 * (MEASUREMENT_HEADERS). */
function FluoroMAPHeader(file) {
	var buf = NewBytes(HEADER_BYTES);
	var n = 0, got = 0;
	var input = new FileIn(file);
	try {
		while (n < buf.length && (got = input.read(buf, n, buf.length - n)) > 0) n += got;
	} finally {
		input.close();
	}
	var text = "" + new JString(buf, 0, n, "UTF-8");
	for (var i = 0; i < MEASUREMENT_HEADERS.length; i++) {
		if (MEASUREMENT_HEADERS[i].test(text)) return true;
	}
	return false;
}

/* ONE FILE A LOAD MAY READ, at `file`, which must be at the real path `real`:
 * { file, bytes } when it may; { why } when something stands there but is not
 * read, in words for the operator; null when nothing stands there. Read only
 * when the file is a regular one, not a link, whose real path is `real`
 * exactly (so neither a link nor a junction above it, nor a name in other
 * capitals, leads anywhere else); more than nothing and no more than
 * limits.read; and its first line one FluoroMAP writes. A file that cannot be
 * opened (one a routine is still writing, or another program holds) is passed
 * over like any other, so it never costs the rest of the list.
 *
 * A HARD LINK IS READ AS THE FILE IT IS. It has no path of its own to tell it
 * apart, and Java on Windows does not give a file's link count. Making one
 * here takes write access to the results folder, and its file must still open
 * with FluoroMAP's first line; what it reads goes to the operator's own page.
 */
function ReadableFile(file, real, limits) {
	var path = file.toPath();
	if (!file.exists() && !Files.isSymbolicLink(path)) return null;
	var notPlain = { why: "it is not a regular file in that folder" };
	if (!file.isFile() || Files.isSymbolicLink(path)) return notPlain;
	if (RealPath(file) !== real) return notPlain;
	var bytes = Number(file.length());
	if (!(bytes > 0)) return { why: "it is empty" };
	if (bytes > limits.read) return { why: "it is too large for Load from folder" };
	var headed = false;
	try {
		headed = FluoroMAPHeader(file);
	} catch (e) {
		return { why: "it could not be read, and may still be saving. Try again in a moment" };
	}
	if (!headed) return { why: "its first line is not the one FluoroMAP writes" };
	return { file: file, bytes: bytes };
}

/* A MEASUREMENT'S OWN FOLDER, `folder` by its name in the grant's results
 * folder: { dir } when its files may be read; { why } when something stands
 * under that name but is not a folder whose files are read; null when the
 * name is not a measurement's folder's (MeasureNameOf) or nothing stands
 * under it. Its files are read only when it is a real folder, not a link, and
 * its real path the results folder's real path and its name exactly, so
 * neither a link nor a junction, nor the name in other capitals, leads
 * anywhere else. `results` is GrantedResults(grant).
 */
function MeasureFolder(results, grant, folder) {
	if (MeasureNameOf(folder) === null) return null;
	var dir = new JFile(results, folder);
	var path = dir.toPath();
	if (!dir.exists() && !Files.isSymbolicLink(path)) return null;
	if (!dir.isDirectory() || Files.isSymbolicLink(path)
	        || RealPath(dir) !== ("" + grant.get("results")) + JFile.separator + folder) {
		return { why: "it is not a regular folder in the results folder" };
	}
	return { dir: dir };
}

/* ONE RESULTS FILE A LOAD MAY READ, BY ITS NAME ON THE WIRE: ReadableFile()'s
 * answer, or null when `name` is not one a load reads. That is exactly one of
 * MEASUREMENT_NAMES, at the top of the results folder, or exactly
 * "<folder>/<file>": two parts, `folder` a measurement's folder by its name
 * that MeasureFolder() takes, and `file` one of the results files that name
 * says it holds (MeasureFiles), real path checked like any other. Anything
 * else is null: a path of more parts or of other separators, a ".." (no
 * <Name> holds a dot), another file in the folder, a file named for another
 * folder. `results` is GrantedResults(grant).
 */
function MeasurementFile(results, grant, name, limits) {
	var real = "" + grant.get("results");
	if (MEASUREMENT_NAMES.indexOf(name) >= 0) {
		return ReadableFile(new JFile(results, name), real + JFile.separator + name, limits);
	}
	var parts = ("" + name).split("/");
	if (parts.length !== 2) return null;
	var measure = MeasureNameOf(parts[0]);
	if (measure === null || MeasureFiles(measure).indexOf(parts[1]) < 0) return null;
	var folder = MeasureFolder(results, grant, parts[0]);
	if (folder === null || folder.why) return folder;
	return ReadableFile(new JFile(folder.dir, parts[1]),
	                    real + JFile.separator + parts[0] + JFile.separator + parts[1], limits);
}

/* WHAT A LOAD WOULD READ, AND WHAT IT PASSES OVER: { files: [{ name, bytes }],
 * passedOver: [{ name, why }] }, each by its name on the wire, so the page can
 * say why a results file it found was not loaded. First MEASUREMENT_NAMES, in
 * their order; then each measurement's folder directly in the results folder,
 * by name, letters in any case first, and in each its results file, then its
 * merged one. A folder whose files are not read is passed over by its own
 * name, and nothing in it is looked at. No folder deeper is looked into. */
function Measurements(grant, limits) {
	var results = GrantedResults(grant);
	var real = "" + grant.get("results");
	var files = [], passedOver = [];
	function Take(name, m) {
		if (m === null) return;
		if (m.why) passedOver.push({ name: name, why: m.why });
		else files.push({ name: name, bytes: m.bytes });
	}
	for (var i = 0; i < MEASUREMENT_NAMES.length; i++) {
		Take(MEASUREMENT_NAMES[i], MeasurementFile(results, grant, MEASUREMENT_NAMES[i], limits));
	}
	var kids = results.listFiles(), folders = [];
	if (kids !== null) {
		for (var k = 0; k < kids.length; k++) {
			var kid = "" + kids[k].getName();
			if (MeasureNameOf(kid) !== null) folders.push(kid);
		}
	}
	folders.sort(function (a, b) {
		var x = a.toLowerCase(), y = b.toLowerCase();
		return x < y ? -1 : x > y ? 1 : a < b ? -1 : a > b ? 1 : 0;
	});
	for (var f = 0; f < folders.length; f++) {
		var folder = MeasureFolder(results, grant, folders[f]);
		if (folder === null) continue;
		if (folder.why) { passedOver.push({ name: folders[f], why: folder.why }); continue; }
		var inside = MeasureFiles(MeasureNameOf(folders[f]));
		for (var n = 0; n < inside.length; n++) {
			Take(folders[f] + "/" + inside[n], ReadableFile(new JFile(folder.dir, inside[n]),
			     real + JFile.separator + folders[f] + JFile.separator + inside[n], limits));
		}
	}
	return { files: files, passedOver: passedOver };
}

/* SENDS ONE RESULTS FILE, the name on the wire the request asks for (?name=)
 * if MeasurementFile() takes it: exactly its length as it was measured, never
 * more, as text/csv that no browser is let reinterpret, and stored by none.
 * A file that shrank while it was read ends the answer short, which the page
 * sees as a failed read.
 */
function SendMeasurement(ex, grant, limits) {
	var name = QueryValue(ex.getRequestURI().getRawQuery(), "name");
	var m = name === null ? null : MeasurementFile(GrantedResults(grant), grant, name, limits);
	if (m === null || m.why) throw Refusal(404, "Load from folder cannot read that file.");
	var input = new FileIn(m.file);
	try {
		var out = ex.getResponseHeaders();
		out.set("Cache-Control", "no-store");
		out.set("X-Content-Type-Options", "nosniff");
		out.set("Content-Type", "text/csv; charset=utf-8");
		ex.sendResponseHeaders(200, m.bytes);
		var body = ex.getResponseBody();
		var buf = NewBytes(65536);
		var left = m.bytes, n;
		while (left > 0 && (n = input.read(buf, 0, Math.min(buf.length, left))) > 0) {
			body.write(buf, 0, n);
			left -= n;
		}
	} finally {
		input.close();
	}
}

/* Reads what is left of a refused save's file, once its answer is sent, so the
 * answer arrives. A connection closed with bytes unread is reset, and the reset
 * takes the answer with it: every refusal of a 1 MB export was lost, and the
 * page said Fiji did not answer. Up to twice the largest save, and
 * the request's own time limit stands.
 */
function ReadRest(ex, most) {
	try {
		ex.getResponseBody().flush();
		var input = ex.getRequestBody();
		var buf = NewBytes(65536);
		var got = 0, n;
		while (got < most && (n = input.read(buf, 0, buf.length)) > 0) got += n;
	} catch (ignored) { }
}

/* EVERY REQUEST UNDER /fluoromap/. The five checks in the header, in order, and
 * nothing of the request read until they pass; a request that fails one is told
 * nothing but its status. A link token past LIMITS.linkMs fails the fifth, and
 * goes. Then the doors:
 *
 *   /fluoromap/check  with a link token: trades it, once, for a session token
 *                     (ConcurrentHashMap.remove(key, value), so of two
 *                     requests holding one link only one wins), answered with
 *                     the experiment's name for the Save and Load buttons.
 *                     With a session token: the name alone.
 *   /fluoromap/save   with a session token only: the export, written by
 *                     SaveExport() under saveLock, one save at a time.
 *   /fluoromap/list   with a session token only: the results files a load
 *                     would read (Measurements()), by name on the wire and
 *                     size, and those it passes over, by name and why.
 *   /fluoromap/read   with a session token only: one of them, ?name=<name>,
 *                     a name as the list gives it (SendMeasurement()).
 */
function Doors(ex, port, grants, limits, saveLock, log) {
	var method = "", path = "", status = 500, failure = "", saving = false;
	try {
		method = "" + ex.getRequestMethod();
		path = "" + ex.getRequestURI().getPath();
		var h = ex.getRequestHeaders();
		var own = HOST + ":" + port;

		if (OneHeader(h, "Host") !== own) { status = 403; SendJson(ex, status, null); return; }
		if (method !== "POST") {
			status = 405;
			ex.getResponseHeaders().set("Allow", "POST");
			SendJson(ex, status, null);
			return;
		}
		if (OneHeader(h, "Origin") !== "http://" + own) { status = 403; SendJson(ex, status, null); return; }
		var site = h.get("Sec-Fetch-Site");
		if (site !== null && OneHeader(h, "Sec-Fetch-Site") !== "same-origin") {
			status = 403; SendJson(ex, status, null); return;
		}
		var found = FindGrant(grants, OneHeader(h, TOKEN_HEADER));
		if (found === null) { status = 403; SendJson(ex, status, null); return; }
		var grant = found.grant;
		var kind = "" + grant.get("kind");
		if (kind === "link" && Now() - Number("" + grant.get("made")) > limits.linkMs) {
			grants.remove(found.token, grant);
			status = 403; SendJson(ex, status, null); return;
		}

		if (path === CHECK_PATH) {
			var results = GrantedResults(grant);
			var answer = {
				experiment: "" + grant.get("experiment"),
				within: "" + results.getName() + "/" + SAVE_DIR
			};
			if (kind === "link") {
				if (!grants.remove(found.token, grant)) { status = 403; SendJson(ex, status, null); return; }
				answer.token = AddGrant(grants, "" + grant.get("results"), "" + grant.get("experiment"), "session", limits);
			}
			status = 200;
			SendJson(ex, status, answer);
			return;
		}
		if (path === SAVE_PATH) {
			if (kind !== "session") { status = 403; SendJson(ex, status, null); return; }
			saving = true;
			// A bounded wait: the request's timer is already running, and a wait
			// without end would hold a thread for as long as the save before it.
			if (!saveLock.tryLock(limits.lockMs, TimeUnit.MILLISECONDS)) {
				throw Refusal(409, "Another save is still running. Try again in a moment.");
			}
			var folder;
			try {
				folder = SaveExport(ex, grant, limits);
			} finally {
				saveLock.unlock();
			}
			status = 200;
			SendJson(ex, status, {
				experiment: "" + grant.get("experiment"),
				within: "" + GrantedResults(grant).getName() + "/" + SAVE_DIR,
				folder: folder
			});
			return;
		}
		if (path === LIST_PATH) {
			if (kind !== "session") { status = 403; SendJson(ex, status, null); return; }
			var listed = Measurements(grant, limits);
			status = 200;
			SendJson(ex, status, {
				experiment: "" + grant.get("experiment"),
				from: "" + GrantedResults(grant).getName(),
				files: listed.files,
				passed_over: listed.passedOver
			});
			return;
		}
		if (path === READ_PATH) {
			if (kind !== "session") { status = 403; SendJson(ex, status, null); return; }
			SendMeasurement(ex, grant, limits);
			status = 200;
			return;
		}
		status = 404;
		SendJson(ex, status, null);
	} catch (e) {
		if (e && e.refusal === true) {
			status = e.status;
			failure = e.words;
			try { SendJson(ex, status, { error: e.words }); } catch (ignored) { }
		} else {
			status = 500;
			failure = "" + e;
			var said = path === SAVE_PATH ? "FluoroMAP could not save the export." : "FluoroMAP could not complete that request.";
			try { SendJson(ex, status, { error: said }); } catch (ignored) { }
		}
		if (saving) ReadRest(ex, 2 * limits.body);
	} finally {
		ex.close();
		if (log) {
			try { log(method, path, status, 0, failure); } catch (ignored) { }
		}
	}
}

// ===========================================================================
// starting and keeping the server
// ===========================================================================

/* WHETHER THE JDK'S LIMITS IN THIS JVM ARE IN FORCE, decided once per JVM, by
 * the first Start() (NOTHING HOLDS THE SERVER FOREVER, in the header) and kept
 * in LIMITS_PROPERTY. Armed when no FluoroMAP server was made in this JVM
 * before: the limits are then set where nobody has, before this Start() makes
 * its server, and both must come out positive (a value someone set to -1 turns
 * the JDK's timer off). Unarmed when a server was made first, by an older copy
 * of this file: the JDK has read its limits already, without these.
 *
 * THE OLDER SERVER'S RECORD IS GONE BY THE TIME THIS RUNS when Ensure()
 * replaces it, so Ensure() marks "unarmed" first (see there): without that, a
 * Fiji updated while open came up capped with the JDK's timer off for good,
 * and 256 held sockets starved it until Fiji restarted.
 * And "armed" is believed only while both limits
 * still read positive.
 */
var JDK_LIMITS = [["sun.net.httpserver.maxReqTime", MAX_REQ_SECONDS],
                  ["sun.net.httpserver.maxRspTime", MAX_RSP_SECONDS]];

function JdkLimitsPositive() {
	for (var p = 0; p < JDK_LIMITS.length; p++) {
		var v = Number("" + JSystem.getProperty(JDK_LIMITS[p][0]));
		if (!(v > 0)) return false;
	}
	return true;
}

function ArmJdkLimits() {
	var marked = JSystem.getProperty(LIMITS_PROPERTY);
	if (marked !== null) return ("" + marked) === "armed" && JdkLimitsPositive();
	var held = JSystem.getProperties().get(PROPERTY);
	if (held !== null && held !== undefined) {
		JSystem.setProperty(LIMITS_PROPERTY, "unarmed");
		return false;
	}
	for (var p = 0; p < JDK_LIMITS.length; p++) {
		if (JSystem.getProperty(JDK_LIMITS[p][0]) === null) JSystem.setProperty(JDK_LIMITS[p][0], JDK_LIMITS[p][1]);
	}
	var armed = JdkLimitsPositive();
	JSystem.setProperty(LIMITS_PROPERTY, armed ? "armed" : "unarmed");
	return armed;
}

/* Starts a server on the first free port in `ports` and returns
 * { server, port, url, grants, capped }. Throws if none is free. `log`, if
 * given, is called as log(method, path, status, bytes, failure) after every
 * request, failure being "" or the exception behind a 500, or the refusal's
 * words - the tests use it; the launcher does not. `grants` is the token table
 * the save door reads, made here when not given; `limits` replaces LIMITS for
 * a test, entry by entry. `capped` says whether the pool is (ArmJdkLimits).
 */
function Start(rootPath, ports, log, grants, limits) {
	var root = new JFile(rootPath);
	var rootCanon = "" + root.getCanonicalPath();
	if (!grants) grants = new ConcurrentMap();
	limits = WithDefaults(limits);
	var saveLock = new ReentrantLock();
	var capped = ArmJdkLimits();

	var server = null, port = -1, why = "";
	for (var i = 0; i < ports.length && server === null; i++) {
		try {
			server = HttpServer.create(
				new SocketAddress(InetAddress.getByName(HOST), ports[i]), 0);
			port = ports[i];
		} catch (e) {
			why = "" + e;
		}
	}
	if (server === null) {
		throw "None of these ports is free: " + ports.join(", ") + " (" + why + ")";
	}

	server.createContext("/", new HttpHandler({
		handle: function (ex) { Handle(ex, root, rootCanon, log); }
	}));
	server.createContext(DOOR_PREFIX, new HttpHandler({
		handle: function (ex) { Doors(ex, port, grants, limits, saveLock, log); }
	}));

	// Daemon threads, so the server can never be what keeps Fiji's JVM alive.
	// With the JDK's limits in force, at most POOL_THREADS of them, each let go
	// after 30 s idle, and a queue that never refuses, since a refused task
	// would drop a request. Without them, a capped pool would never be freed
	// by a timer, so it is uncapped, as it always was.
	var count = 0;
	var factory = new ThreadFactory({
		newThread: function (r) {
			var t = new JThread(r, "FluoroMAP app server " + (++count));
			t.setDaemon(true);
			return t;
		}
	});
	if (capped) {
		var pool = new PoolExecutor(POOL_THREADS, POOL_THREADS, 30, TimeUnit.SECONDS,
		                            new BlockingQueue(), factory);
		pool.allowCoreThreadTimeOut(true);
		server.setExecutor(pool);
	} else {
		server.setExecutor(Executors.newCachedThreadPool(factory));
	}
	server.start();

	return { server: server, port: port, url: "http://" + HOST + ":" + port + "/", grants: grants, capped: capped };
}

/* The base URL of the session's server for `rootPath`, starting one if there is
 * none, on a port drawn at random (A PORT DRAWN AT RANDOM, in the header).
 * `codeId` identifies the version of this file that is asking: a server
 * started by an older copy is stopped and replaced, so an edit here takes effect
 * without restarting Fiji.
 */
function Ensure(rootPath, codeId) {
	var props = JSystem.getProperties();
	var held = props.get(PROPERTY);
	if (held !== null && held !== undefined) {
		if (("" + held.get("root")) === ("" + rootPath)
		        && ("" + held.get("code")) === ("" + codeId)) {
			return "" + held.get("url");
		}
		// A server ran in this JVM before the one about to start. If nothing
		// armed the JDK's limits before it was made, the JDK has read them
		// without ours, for good: say so now, while the evidence stands, since
		// the record goes next and ArmJdkLimits() would take its absence for a
		// first start.
		if (JSystem.getProperty(LIMITS_PROPERTY) === null) JSystem.setProperty(LIMITS_PROPERTY, "unarmed");
		try { held.get("server").stop(0); } catch (e) { }
		props.remove(PROPERTY);
	}

	var started = Start(rootPath, RandomPorts(PORT_TRIES), null, null, null);
	var record = new JHashMap();
	record.put("server", started.server);
	record.put("root", "" + rootPath);
	record.put("code", "" + codeId);
	record.put("url", started.url);
	record.put("grants", started.grants);
	record.put("capped", "" + started.capped);
	props.put(PROPERTY, record);
	return started.url;
}

return {
	ensure: Ensure, grant: Grant, start: Start,
	resolve: Resolve, typeOf: TypeOf, folderName: FolderName, exportName: ExportName,
	resultsFolderName: ResultsFolderName, isResultsFolder: IsResultsFolder,
	randomPorts: RandomPorts, portRange: [PORT_FIRST, PORT_LAST],
	measurementNames: MEASUREMENT_NAMES, isMeasureName: IsMeasureName, measureNameOf: MeasureNameOf,
	armJdkLimits: ArmJdkLimits, limits: LIMITS, poolThreads: POOL_THREADS,
	limitsProperty: LIMITS_PROPERTY, serverProperty: PROPERTY
};

})();
