// Desktop file and systemd integration
//
module apputils.system;

import std.path : buildPath;

import apputils.paths : installerPath, systemdUserDir, withoutReplacedInstallerMark,
	writeFileAtomically, xdgDataHome;

// Launcher entry that shows the installer in the application menu and opens AppImage files
public string installerLauncherPath() {
	import constants : INSTALLER_DESKTOP_FILE;

	return buildPath(xdgDataHome(), "applications", INSTALLER_DESKTOP_FILE);
}

// What the installer launcher runs, with %f for the file that was opened
private string installerLauncherCommand() {
	return desktopExecArgument(installerPath()) ~ " %f";
}

// Writes one argument of a desktop entry Exec value, quoted by the spec when it needs to be
// Inside quotes " ` $ \ take a backslash, and the value itself doubles every backslash
public string desktopExecArgument(string argument) {
	import std.algorithm : any, canFind;
	import std.array : replace;

	enum string CHARACTERS_NEEDING_QUOTES = " \t\n\"'\\><~|&;$*?#()`";
	string escaped = argument.replace("%", "%%");
	if (!escaped.any!(character => CHARACTERS_NEEDING_QUOTES.canFind(character)))
		return escaped;

	string quoted = `"`;
	foreach (character; escaped) {
		if (character == '"' || character == '`' || character == '$')
			quoted ~= `\\`;
		else if (character == '\\')
			quoted ~= `\\\`;
		quoted ~= character;
	}
	return quoted ~ `"`;
}

// Splits a desktop entry Exec value into its arguments, each written as desktopExecArgument writes one
// Quotes are found after the string escapes are read, since a quote inside quotes is written as \\"
public string[] desktopExecTokens(string execValue) {
	import std.array : replace;

	string command = execValue.replace(`\\`, `\`);
	string[] tokens;
	size_t index = 0;
	while (index < command.length) {
		if (command[index] == ' ' || command[index] == '\t') {
			index++;
			continue;
		}
		size_t start = index;
		bool inQuotes = false;
		for (; index < command.length; index++) {
			char character = command[index];
			if (!inQuotes && (character == ' ' || character == '\t'))
				break;
			if (character == '"')
				inQuotes = !inQuotes;
			else if (inQuotes && character == '\\' && index + 1 < command.length)
				index++;
		}
		tokens ~= command[start .. index].replace(`\`, `\\`);
	}
	return tokens;
}

// The text that one argument of an Exec value stands for
public string desktopExecTokenValue(string token) {
	import std.array : replace;

	string value = token.replace(`\\`, `\`);
	if (value.length >= 2 && value[0] == '"' && value[$ - 1] == '"') {
		string unquoted;
		for (size_t index = 1; index + 1 < value.length; index++) {
			if (value[index] == '\\' && index + 2 < value.length)
				index++;
			unquoted ~= value[index];
		}
		value = unquoted;
	}
	return value.replace("%%", "%");
}

unittest {
	foreach (path; ["/home/user/bin/app", "/home/my user/50% off/a\"b`c$d\\e"]) {
		string execValue = desktopExecArgument(path) ~ " --flag %U";
		auto tokens = desktopExecTokens(execValue);
		assert(tokens.length == 3 && tokens[2] == "%U");
		assert(desktopExecTokenValue(tokens[0]) == path);
	}
	assert(desktopExecArgument("/plain/path") == "/plain/path");
	assert(desktopExecArgument("/my apps/x") == `"/my apps/x"`);
	assert(desktopExecArgument(`/a"b`) == `"/a\\"b"`);
	assert(desktopExecArgument(`/a\b`) == `"/a\\\\b"`);
	assert(desktopExecArgument("/100%") == "/100%%");
}

// Writes one argument of a systemd ExecStart line, in quotes with its specifiers and variables escaped
private string systemdExecArgument(string argument) {
	import std.array : replace;

	return `"` ~ argument.replace(`\`, `\\`).replace(`"`, `\"`)
		.replace("%", "%%").replace("$", "$$") ~ `"`;
}

// True when the default AppImage MIME handler is this installer's desktop file
// and that desktop file's Exec= points to the currently running binary
public bool isAppImageAssociated() {
	import std.file : exists;
	import std.process : execute, ProcessException;
	import std.string : strip;
	import constants : INSTALLER_DESKTOP_FILE;

	try {
		auto result = execute([
			"xdg-mime", "query", "default", "application/vnd.appimage"
		]);
		if (result.status != 0
			|| result.output.strip() != INSTALLER_DESKTOP_FILE)
			return false;
	} catch (ProcessException) {
		return false;
	}

	if (!exists(installerLauncherPath()))
		return false;
	// Empty locale falls back to the base Exec= value
	return readDesktopFieldLocalized(installerLauncherPath(), "Exec", "")
		== installerLauncherCommand();
}

// Writes the embedded installer icon into the user hicolor theme so launchers can find it
public bool installInstallerIcon(out string error) {
	import std.file : write, FileException, mkdirRecurse;
	import appimage.icon : updateIconCache;
	import constants : INSTALLER_ICON_NAME;

	string hicolorBase = buildPath(xdgDataHome(), "icons", "hicolor");
	string iconDirectory = buildPath(hicolorBase, "scalable", "apps");
	try {
		mkdirRecurse(iconDirectory);
		write(buildPath(iconDirectory, INSTALLER_ICON_NAME ~ ".svg"),
			import(INSTALLER_ICON_NAME ~ ".svg"));
	} catch (FileException fileException) {
		error = fileException.msg;
		return false;
	}
	updateIconCache(hicolorBase);
	return true;
}

// Builds a desktop file key line in English plus one line per other language
private string localizedDesktopField(string key, string translationKey) {
	import lang : availableLangs, translateIn;

	string lines = key ~ "=" ~ translateIn("en", translationKey) ~ "\n";
	foreach (code; availableLangs()) {
		if (code == "en")
			continue;
		lines ~= key ~ "[" ~ code ~ "]=" ~ translateIn(code, translationKey) ~ "\n";
	}
	return lines;
}

// Writes the installer .desktop file to destPath and its icon, always overwriting
// The hidden background updater entry is only kept while the update timer is installed
public bool writeInstallerDesktopFile(string destPath, out string error) {
	import std.file : FileException, mkdirRecurse;
	import std.path : dirName;
	import constants : INSTALLER_ICON_NAME;

	if (!installInstallerIcon(error))
		return false;

	try {
		mkdirRecurse(dirName(destPath));
		writeFileAtomically(destPath,
			"[Desktop Entry]\n"
				~ "Type=Application\n"
				~ localizedDesktopField("Name", "app.name")
				~ localizedDesktopField("Comment", "app.description")
				~ "Icon=" ~ INSTALLER_ICON_NAME ~ "\n"
				~ "Exec=" ~ installerLauncherCommand() ~ "\n"
				~ "MimeType=application/vnd.appimage;"
				~ "application/x-iso9660-appimage;\n"
				~ "NoDisplay=false\n");
	} catch (FileException fileException) {
		error = fileException.msg;
		return false;
	}

	// Keep the hidden updater entry in sync with the systemd timer
	syncBgupdateDesktopFile(dirName(destPath));
	return true;
}

// Writes or removes the hidden background updater desktop entry based on
// whether the systemd update timer is installed
public void syncBgupdateDesktopFile(string desktopDir) {
	if (!isSystemdTimerInstalled()) {
		removeBgupdateDesktopFile(desktopDir);
		return;
	}

	string error;
	if (!writeBgupdateDesktopFile(desktopDir, error) && error.length) {
		import std.stdio : writeln;

		writeln("apputils: could not write background updater desktop entry: ", error);
	}
}

// Writes the hidden background updater desktop entry into desktopDir
// This entry is only needed while the systemd update timer is installed
private bool writeBgupdateDesktopFile(string desktopDir, out string error) {
	import std.file : FileException, mkdirRecurse;
	import constants : INSTALLER_ICON_NAME, BGUPDATE_DESKTOP_FILE;

	try {
		mkdirRecurse(desktopDir);
		writeFileAtomically(buildPath(desktopDir, BGUPDATE_DESKTOP_FILE),
			"[Desktop Entry]\n"
				~ "Type=Application\n"
				~ localizedDesktopField("Name", "app.name")
				~ "Icon=" ~ INSTALLER_ICON_NAME ~ "\n"
				~ "Exec=" ~ desktopExecArgument(installerPath()) ~ " --background-update\n"
				~ "NoDisplay=true\n");
	} catch (FileException fileException) {
		error = fileException.msg;
		return false;
	}
	return true;
}

// Removes the hidden background updater desktop entry from desktopDir if present
private void removeBgupdateDesktopFile(string desktopDir) {
	import std.file : exists, remove, FileException;
	import constants : BGUPDATE_DESKTOP_FILE;

	string path = buildPath(desktopDir, BGUPDATE_DESKTOP_FILE);
	try {
		if (exists(path))
			remove(path);
	} catch (FileException fileException) {
		import std.stdio : writeln;

		writeln("apputils: could not remove background updater desktop entry: ",
			fileException.msg);
	}
}

// Registers desktopFileName as the default handler for both AppImage MIME types
public bool registerAppImages(string desktopFileName, out string error) {
	import std.process : execute, ProcessException;

	try {
		foreach (mime; [
				"application/vnd.appimage",
				"application/x-iso9660-appimage"
			]) {
			auto result = execute([
					"xdg-mime", "default", desktopFileName, mime
				]);
			if (result.status != 0) {
				error = "xdg-mime failed for " ~ mime;
				return false;
			}
		}
	} catch (ProcessException processException) {
		error = "xdg-mime not available: " ~ processException.msg;
		return false;
	}
	return true;
}

// Reads a desktop file field with locale fallback from [Desktop Entry] only
// Tries key[locale]= first then falls back to key= and returns empty on any failure
public string readDesktopFieldLocalized(string path, string key, string locale) {
	import std.file : readText, FileException;
	import std.string : splitLines, strip;

	try {
		string localePrefix = key ~ "[" ~ locale ~ "]=";
		string basePrefix = key ~ "=";
		string baseValue;
		bool inDesktopEntry = false;
		foreach (line; readText(path).splitLines()) {
			string stripped = line.strip();
			if (stripped.length && stripped[0] == '[') {
				if (stripped == "[Desktop Entry]") {
					inDesktopEntry = true;
				} else if (inDesktopEntry) {
					break; // Left [Desktop Entry], nothing more to find
				}
				continue;
			}
			if (!inDesktopEntry)
				continue;
			if (line.length > localePrefix.length
				&& line[0 .. localePrefix.length] == localePrefix)
				return line[localePrefix.length .. $];
			if (!baseValue.length && line.length > basePrefix.length
				&& line[0 .. basePrefix.length] == basePrefix)
				baseValue = line[basePrefix.length .. $];
		}
		return baseValue;
	} catch (FileException) {
		return "";
	}
}

// Writes a systemd user service unit that runs the background update check
public bool writeSystemdServiceFile(
	string destPath, int checkIntervalHours, bool autoUpdate,
	out string error) {
	import std.file : FileException, mkdirRecurse;
	import std.path : dirName;
	import std.conv : to;

	try {
		mkdirRecurse(dirName(destPath));
		writeFileAtomically(destPath,
			"[Unit]\n"
				~ "Description=AppImage Installer background update check\n"
				~ "\n"
				~ "[Service]\n"
				~ "Type=simple\n"
				~ "ExecStart=" ~ systemdExecArgument(installerPath())
				~ " --background-update --check-interval "
				~ to!string(
					checkIntervalHours)
				~ " --auto-update "
				~ (autoUpdate ? "true" : "false") ~ "\n");
	} catch (FileException fileException) {
		error = fileException.msg;
		return false;
	}
	return true;
}

// Writes a systemd user timer unit that triggers the update service
public bool writeSystemdTimerFile(
	string destPath, int timerIntervalHours, out string error) {
	import std.file : FileException, mkdirRecurse;
	import std.path : dirName;
	import std.conv : to;

	try {
		mkdirRecurse(dirName(destPath));
		writeFileAtomically(destPath,
			"[Unit]\n"
				~ "Description=Run AppImage Installer background update check\n"
				~ "\n"
				~ "[Timer]\n"
				~ "OnBootSec=5min\n"
				~ "OnUnitActiveSec=" ~ to!string(
					timerIntervalHours) ~ "h\n"
				~ "Persistent=true\n"
				~ "\n"
				~ "[Install]\n"
				~ "WantedBy=timers.target\n");
	} catch (FileException fileException) {
		error = fileException.msg;
		return false;
	}
	return true;
}

// Writes the desktop file then registers it as the default AppImage handler
public bool associateAppImages(out string error) {
	import constants : INSTALLER_DESKTOP_FILE;

	if (!writeInstallerDesktopFile(installerLauncherPath(), error))
		return false;
	return registerAppImages(INSTALLER_DESKTOP_FILE, error);
}

// True if the background update timer unit file is present in the systemd user dir
public bool isSystemdTimerInstalled() {
	import std.file : exists;
	import constants : SYSTEMD_TIMER_FILE;

	return exists(buildPath(systemdUserDir(), SYSTEMD_TIMER_FILE));
}

// Repairs a launcher or service file whose installer path carries the replaced file mark
// Such a line can be written while the installer's own file is replaced, and KDE refuses to start it
public void repairInstallerPathIn(string launcherPath) {
	import std.file : exists, readText, FileException;
	import std.stdio : writeln;
	import std.utf : UTFException;

	try {
		if (!exists(launcherPath))
			return;
		string content = readText(launcherPath);
		string repaired = withoutReplacedInstallerMark(content);
		if (repaired == content)
			return;
		writeFileAtomically(launcherPath, repaired);
		writeln("apputils: repaired the installer path in ", launcherPath);
	} catch (FileException fileException) {
		writeln("apputils: could not repair ", launcherPath, ": ", fileException.msg);
	} catch (UTFException) {
		// Not a text file we wrote, so nothing in it is ours to repair
	}
}

// Repairs every file that starts the installer itself, at each start
public void repairInstallerLaunchers() {
	import std.path : dirName;
	import constants : BGUPDATE_DESKTOP_FILE, SYSTEMD_SERVICE_FILE;

	repairInstallerPathIn(installerLauncherPath());
	repairInstallerPathIn(buildPath(dirName(installerLauncherPath()), BGUPDATE_DESKTOP_FILE));
	repairInstallerPathIn(buildPath(systemdUserDir(), SYSTEMD_SERVICE_FILE));
}
