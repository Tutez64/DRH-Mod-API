package mods.api._internal;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

/**
 * A JSON file of a mod's data folder, written so that a game stopped meanwhile leaves the old content or
 * the new one, never a part. Not for mods: they go through `Context.save` and `Context.load`.
 *
 * The new content goes whole to `<file>.tmp`, the file becomes `<file>.bak`, the new one takes its name:
 * Windows does not rename over a file.
 */
class DataFile {
	static inline final NEXT = ".tmp";

	static inline final LAST = ".bak";

	/** Throws when it cannot be written. */
	public static function write(path:String, content:Dynamic):Void {
		var text = Json.stringify(content, null, "\t");
		try {
			File.saveContent(path + NEXT, text);
			if (FileSystem.exists(path)) {
				if (FileSystem.exists(path + LAST))
					FileSystem.deleteFile(path + LAST);
				FileSystem.rename(path, path + LAST);
			}
			FileSystem.rename(path + NEXT, path);
		} catch (e:Dynamic) {
			// Another program may hold one of them, as an antivirus does: written in place then.
			File.saveContent(path, text);
		}
	}

	/** What it holds, null for nothing. One that cannot be read is told to `log` and gives its last content. */
	public static function read(path:String, log:String->Void):Dynamic {
		// The new content alone: the game stopped between the two renames. Without it either, nothing was
		// saved or the player removed the file, whose last content must not come back.
		var file = FileSystem.exists(path) ? path : path + NEXT;
		if (!FileSystem.exists(file))
			return null;
		for (from in [file, path + LAST]) {
			if (!FileSystem.exists(from))
				continue;
			try {
				return Json.parse(File.getContent(from));
			} catch (e:Dynamic) {
				log("could not read " + haxe.io.Path.withoutDirectory(from) + ": " + Std.string(e));
			}
		}
		return null;
	}
}
