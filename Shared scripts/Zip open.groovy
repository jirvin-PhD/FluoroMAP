/*
 * FluoroMAP's ZIP opener: a selection or a mask saved with saveAs("ZIP"), one
 * TIFF inside, opened as the macro language's open() opens it, without holding
 * a second copy of the file while its planes are read.
 *
 * WHY. ImageJ's own route (Opener.openZip, ij 1.54p) hands the ZIP's stream to
 * TiffDecoder, which wraps it in a RandomAccessStream, and FileOpener reads every
 * plane through that same stream. A RandomAccessStream over an InputStream keeps
 * every block it reads, so it can seek back, so at the end of the read the whole
 * inflated TIFF and the decoded planes are held together: about twice the image.
 * Here the header is read the same way, and that stream is closed; the planes are
 * read from a fresh ZipInputStream of the same entry, which keeps nothing.
 * FileOpener takes the stream it is given, and ImageReader reaches each plane
 * with InputStream.skip.
 *
 * Commands (arguments in fluoromap.zipopen.args, read and cleared; answers
 * through toString()):
 *   nop                                               OK|
 *   open|<path>
 *          the TIFF inside the ZIP, as a new image, shown (hidden in batch
 *          mode), as open() shows it: Opener.openZip's steps, its TiffDecoder
 *          header and Opener's own openTiff2 (FileOpener, the flip of a
 *          bottom-up file, the composite), the original file info marked as
 *          ZIP with the ZIP's name and folder, then Opener.open's
 *          checkForDuplicateName and show(). A TIFF with more than one image
 *          record, or compressed, opens through Opener.openZip itself, as
 *          before                                     OK|<image id>|<plain 1/0>
 *          <plain> is 1 when the planes were read through the fresh stream
 *
 * Reached as the other helpers are: from FluoroMAP-helpers.jar by the block's
 * CompiledLoad, kept in ImageJ's property store, called through a call():
 *   CompiledLoad("Zip open.groovy", "FluoroMapZipOpen", "zipopen", "ZIP opener");
 *   old = call("java.lang.System.setProperty", "fluoromap.zipopen.args", "open|" + path);
 *   out = call("ij.IJ.getProperty", "fluoromap.zipopen.obj");
 *
 * openTiff2 is not public in ij 1.54p, so it is reached by reflection: the same
 * method ImageJ runs, so the image it builds is ImageJ's.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.WindowManager
import ij.io.FileInfo
import ij.io.Opener
import ij.io.TiffDecoder
import java.lang.reflect.Method
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream

@CompileStatic
class FluoroMapZipOpen {

	static final String ARGS = "fluoromap.zipopen.args"

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP ZIP open (no arguments set)"
		System.clearProperty(ARGS)
		try {
			int bar = a.indexOf('|')
			String cmd = bar < 0 ? a : a.substring(0, bar)
			if (cmd == "nop") return "OK|"
			if (cmd == "open" && bar > 0) return open(a.substring(bar + 1))
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	// The ZIP's first entry, positioned at its first byte, as Opener.openZip reads it
	static ZipInputStream firstEntry(String path, String[] name) {
		ZipInputStream z = new ZipInputStream(new FileInputStream(path))
		ZipEntry e = z.getNextEntry()
		if (e == null) {
			z.close()
			return null
		}
		name[0] = e.getName()
		return z
	}

	String open(String path) {
		File f = new File(path)
		if (!f.isFile()) return "ERROR|no such file [" + path + "]"
		String[] name = new String[1]
		ZipInputStream head = firstEntry(path, name)
		if (head == null) return "ERROR|an empty ZIP [" + path + "]"
		if (!name[0].endsWith(".tif")) {
			head.close()
			return "ERROR|no TIFF inside [" + path + "]"
		}
		FileInfo[] info = null
		try {
			info = new TiffDecoder(head, name[0]).getTiffInfo()
		} finally {
			head.close()
		}
		ImagePlus imp = null
		boolean plain = false
		if (info != null && info.length == 1 && info[0].compression == FileInfo.COMPRESSION_NONE) {
			// The header's stream, with every block it read, let go before a plane is read
			if (info[0].inputStream != null) info[0].inputStream.close()
			String[] again = new String[1]
			ZipInputStream data = firstEntry(path, again)
			if (data == null) return "ERROR|the ZIP changed while it opened [" + path + "]"
			try {
				info[0].inputStream = data
				Method m = Opener.getDeclaredMethod("openTiff2", FileInfo[].class)
				m.setAccessible(true)
				Object[] args = new Object[1]
				args[0] = info
				imp = (ImagePlus) m.invoke(new Opener(), args)
				plain = true
			} finally {
				data.close()
			}
			if (imp != null) {
				FileInfo ofi = imp.getOriginalFileInfo()
				if (ofi != null) {
					ofi.fileFormat = FileInfo.ZIP_ARCHIVE
					ofi.fileName = f.getName()
					String parent = f.getParent()
					if (parent != null) ofi.directory = parent + File.separator
				}
			}
		} else {
			imp = new Opener().openZip(path)
		}
		if (imp == null) return "ERROR|ImageJ did not open it [" + path + "]"
		WindowManager.checkForDuplicateName = true
		imp.show()
		return "OK|" + imp.getID() + "|" + (plain ? 1 : 0)
	}
}
