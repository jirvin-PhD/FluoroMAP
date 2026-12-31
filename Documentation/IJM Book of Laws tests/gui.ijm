// IJM Book of Laws tests: put the ImageJ window on screen as a normal start does,
// then run run.ijm, so that checks flagged [gui] run unattended.
//
//   <Fiji>/fiji-windows-x64.exe -macro "<this folder>/gui.ijm" "<run.ijm's argument>"
//
// A command-line launch builds the ImageJ window and keeps it hidden. A normal
// start shows it through the UI service's default UI, which packs and shows
// the window and makes the Console. This makes the same call, on the event
// thread. Where it cannot (no Fiji), run.ijm reports the [gui] checks SKIP.

js = "var c = Packages.net.imagej.legacy.IJ1Helper.getLegacyContext();"
	+ "var loader = c.getClass().getClassLoader();"
	+ "var ui = c.service(Packages.java.lang.Class.forName('org.scijava.ui.UIService', true, loader)).getDefaultUI();"
	+ "Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () { ui.show(); } }));"
	+ "var ij = Packages.ij.IJ.getInstance();"
	+ "var t0 = Packages.java.lang.System.currentTimeMillis();"
	+ "while (!ij.isShowing() && Packages.java.lang.System.currentTimeMillis() - t0 < 5000) Packages.java.lang.Thread.sleep(50);"
	+ "Packages.java.lang.Thread.sleep(500);"
	+ "ij.isShowing() ? 'shown' : 'hidden';";
shown = eval("script", js);
runMacro(File.getDirectory(getInfo("macro.filepath")) + "run.ijm", getArgument());
