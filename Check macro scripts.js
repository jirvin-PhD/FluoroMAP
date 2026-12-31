/* CHECK MACRO SCRIPTS - every script a macro builds in its strings and hands to
 * eval("script"), parsed and not run. ImageJ returns "" for a script that does
 * not parse and the macro carries on, so nothing else reports one.
 *
 * Run by verify.sh (`macro_scripts`) from the repository root, on Nashorn and
 * on Rhino:
 *     java -cp <nashorn and asm jars> org.openjdk.nashorn.tools.Shell "Check macro scripts.js"
 *
 * A script is read off the macro's source: the argument of eval("script", ...)
 * itself, or the last value the function gave the variable passed to it, its
 * later `x = x + ...` lines added on. String literals are joined as the macro
 * would join them. Anything else in the expression, a variable or a call, is read
 * as (1) where the script needs a value and as nothing elsewhere (standIn). A
 * script whose text comes from a function or a file is not seen here. The last
 * line is "<n> scripts in <m> macros, <k> do not parse",
 * and the first is a control, a script known to be broken, which must be caught.
 */
var UNESCAPE = { n: "\n", t: "\t", "\\": "\\", "\"": "\"", "'": "'" };

function readText(path) {
	return String(new java.lang.String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(path)), "UTF-8"));
}

function macrosUnder(folder, into) {
	var list = new java.io.File(folder).listFiles();
	if (list === null) return into;
	java.util.Arrays.sort(list);
	for (var i = 0; i < list.length; i++) {
		var path = String(list[i].getPath());
		if (list[i].isDirectory()) macrosUnder(path, into);
		else if (/\.ijm$/.test(path)) into.push(path);
	}
	return into;
}

function unquoted(token) {
	return token.substring(1, token.length - 1).replace(/\\([\s\S])/g, function (all, c) {
		return UNESCAPE.hasOwnProperty(c) ? UNESCAPE[c] : "\\" + c;
	});
}

// The source's tokens, comments and white space left out, each with its line
function tokensOf(text) {
	var re = /"(?:\\.|[^"\\\n])*"|\/\*[\s\S]*?\*\/|\/\/[^\n]*|[A-Za-z_]\w*|\d+(?:\.\d+)?|\n|[^\S\n]+|[\s\S]/g;
	var T = [], L = [], line = 1, m;
	while ((m = re.exec(text)) !== null) {
		var t = m[0], c = t.charAt(0);
		if (c === "\n") { line++; continue; }
		if (t.substring(0, 2) === "/*") { line += t.split("\n").length - 1; continue; }
		if (t.substring(0, 2) === "//" || /^\s/.test(t)) continue;
		T.push(t); L.push(line);
	}
	return { T: T, L: L };
}

function opens(t) { return t === "(" || t === "[" || t === "{"; }
function closes(t) { return t === ")" || t === "]" || t === "}"; }

// What a variable or a call is read as, by the text before it: a value after an
// operator, a comma, a colon or an opening bracket, and nothing after the end of a
// value or of a statement, where it can only be more code
function standIn(before) {
	var last = before.replace(/\s+$/, "");
	return last === "" || /[=(\[,:+\-*\/<>?&|!%]$/.test(last) || /\b(return|case|typeof|in)$/.test(last) ? "(1)" : "";
}

// The expression's text, tokens from..to: its literals joined, a variable VALUES
// knows put in, anything else standIn's. null when it holds no string at all
function valueOf(T, from, to, values) {
	var out = "", depth = 0, part = [], any = false;
	function end() {
		if (part.length === 0) return;
		if (part.length === 1 && part[0].charAt(0) === "\"") { out += unquoted(part[0]); any = true; }
		else if (part.length === 1 && typeof values["$" + part[0]] === "string") { out += values["$" + part[0]]; any = true; }
		else out += standIn(out);
		part = [];
	}
	for (var i = from; i < to; i++) {
		if (opens(T[i])) depth++;
		if (closes(T[i])) depth--;
		if (depth === 0 && T[i] === "+") end();
		else part.push(T[i]);
	}
	end();
	return any ? out : null;
}

// What a parser says of the script, "" when it parses
function complaint(script) {
	try { new Function(script); return ""; } catch (e) { return String(e).split("\n").slice(0, 2).join(" / ").substring(0, 220); }
}

// The parts of a macro that hold a call: each function with one in it, and the
// code outside any function, as [first line, text]. The rest is never tokenized
function partsOf(text) {
	var out = [], at = 0, line = 1;
	while (at < text.length) {
		var next = text.indexOf("\nfunction ", at + 1);
		var end = next < 0 ? text.length : next + 1;
		var part = text.substring(at, end);
		if (part.indexOf("eval(\"script\",") >= 0) out.push([line, part]);
		line += part.split("\n").length - 1;
		at = end;
	}
	return out;
}

function scriptsIn(text) {
	var s = tokensOf(text), T = s.T, found = [], values = {}, i, j, depth;
	for (i = 0; i < T.length; i++) {
		if (T[i] === "function") values = {};
		if (T[i] === "eval" && T[i + 1] === "(" && T[i + 2] === "\"script\"" && T[i + 3] === ",") {
			depth = 1;
			for (j = i + 4; j < T.length && depth > 0; j++) { if (opens(T[j])) depth++; if (closes(T[j])) depth--; }
			var script = valueOf(T, i + 4, j - 1, values);
			if (script !== null) found.push([s.L[i], script]);
			continue;
		}
		if (T[i + 1] !== "=" || T[i + 2] === "=" || !/^[A-Za-z_]\w*$/.test(T[i])) continue;
		if (i > 0 && !/^[;{})]$/.test(T[i - 1]) && T[i - 1] !== "else" && T[i - 1] !== "var") continue;
		depth = 0;
		for (j = i + 2; j < T.length && !(T[j] === ";" && depth === 0); j++) { if (opens(T[j])) depth++; if (closes(T[j])) depth--; }
		if (T[i + 2] === "eval") continue;
		values["$" + T[i]] = valueOf(T, i + 2, j, values);
	}
	return found;
}

var control = scriptsIn("x = \"'a'.split('\\n');\";\ny = eval(\"script\", x);");
print("control, a script with a line break inside its quotes: " + (control.length === 1 && complaint(control[0][1]) !== "" ? "caught" : "MISSED"));

// A function carried in many macros is read once and counted in each
var macros = macrosUnder("2 Measurement routines", macrosUnder("1 ROI selection", [])), n = 0, bad = 0, read = {};
for (var f = 0; f < macros.length; f++) {
	var parts = partsOf(readText(macros[f]));
	for (var p = 0; p < parts.length; p++) {
		var key = "$" + parts[p][1];
		if (!read.hasOwnProperty(key)) {
			var list = scriptsIn(parts[p][1]), broken = [];
			for (var q = 0; q < list.length; q++) {
				var said = complaint(list[q][1]);
				if (said !== "") broken.push([list[q][0], said]);
			}
			read[key] = { count: list.length, broken: broken };
		}
		n += read[key].count;
		for (var b = 0; b < read[key].broken.length; b++) {
			bad++;
			print("BROKEN " + macros[f] + ":" + (parts[p][0] + read[key].broken[b][0] - 1) + "  " + read[key].broken[b][1]);
		}
	}
}
print(n + " scripts in " + macros.length + " macros, " + bad + " do not parse");
