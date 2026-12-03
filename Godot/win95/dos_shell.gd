class_name DosShell
extends RefCounted
## A DOS command interpreter over a drive C of Win95Files, which both the MS-DOS Prompt and the work
## computer's DOS prompt run: DIR, CD, TYPE, ECHO, VER, HELP, CLS and EXIT, and the programs that
## [member launch] runs, found in the current folder, on the PATH that AUTOEXEC.BAT sets, or by
## their path. DIR and the prompt show the short 8.3 names.

## CLS ran: the host clears its screen.
signal cleared
## EXIT ran.
signal exited

const BAD_COMMAND: String = "Bad command or file name"
const HELP: PackedStringArray = [
	"CD       Changes the current directory.", "CLS      Clears the screen.", "DIR      Lists the files in a directory.",
	"ECHO     Displays a message.", "HELP     Lists the commands.", "TYPE     Displays the contents of a text file.",
	"VER      Shows the version."]
## The extensions of the files that run, in the order that DOS tries them.
const RUNNABLE: PackedStringArray = ["COM", "EXE", "BAT"]

## The files at the top of drive C.
var drive: Array = []
## The folders from drive C's top down to the current one, by name.
var path: PackedStringArray = []
## What VER says.
var version: String = "MS-DOS Version 6.22"
## What DIR says is free on drive C.
var bytes_free: int = 312885248
## Lines that HELP lists besides [constant HELP], such as EXIT's in the MS-DOS Prompt.
var more_help: PackedStringArray = []
## Runs a program file that a command names: called with the Win95File and the rest of the line,
## returns what the program printed. Unset: no program runs, and the command is a bad one.
var launch: Callable


## Runs [param line] as if the player typed it, and returns what it printed.
func run(line: String) -> String:
	var words := line.strip_edges().split(" ", false)
	if words.is_empty():
		return ""
	var command := words[0].to_upper()
	var argument := " ".join(words.slice(1))
	if command.begins_with("CD.") or command.begins_with("CD\\"):  # DOS takes CD.. and CD\ without a space
		argument = command.substr(2)
		command = "CD"
	match command:
		"CLS":
			cleared.emit()
			return ""
		"DIR":
			return _dir()
		"TYPE":
			return _type(argument)
		"CD", "CHDIR":
			return _cd(argument)
		"ECHO":
			return argument
		"VER":
			return version
		"HELP":
			var lines := HELP + more_help
			lines.sort()
			return "\n".join(lines)
		"EXIT":
			exited.emit()
			return ""
		"C:":
			return ""
	if command.length() == 2 and command.ends_with(":"):
		return "Invalid drive specification"
	return _run_program(words[0], argument)


## The prompt, as PROMPT $P$G draws it: the current folder and >.
func prompt() -> String:
	return where() + ">"


## The current folder, as DOS shows it: C:\MYDOCU~1.
func where() -> String:
	var shorts: PackedStringArray = []
	for depth in path.size():
		var here := _files_in(path.slice(0, depth))
		var found := here.filter(func(f: Win95File) -> bool: return f.is_folder and f.name == path[depth])
		shorts.append(_short_in(here, found[0]) if not found.is_empty() else path[depth].to_upper())
	return "C:\\" + "\\".join(shorts)


# As Win95 lists a folder: the short 8.3 name, the size or <DIR>, the date and the long name.
func _dir() -> String:
	var lines: PackedStringArray = [" Volume in drive C has no label", " Volume Serial Number is 1F2A-0C17", " Directory of %s" % where(), ""]
	var files := 0
	var folders := 0
	var bytes := 0
	if not path.is_empty():
		lines.append_array([_dir_line(".", "", true, 0, {}, "."), _dir_line("..", "", true, 0, {}, "..")])
		folders += 2
	var taken := {}
	for file: Win95File in _files_in(path):
		var short := short_name(file.name, taken)
		var dot := short.find(".")
		var when := Win95Time.parse_long(file.modified) if file.modified != "" else {}
		lines.append(_dir_line(short.left(dot) if dot >= 0 else short, short.substr(dot + 1) if dot >= 0 else "", file.is_folder, file.size_in_bytes(), when, file.name))
		if file.is_folder:
			folders += 1
		else:
			files += 1
			bytes += file.size_in_bytes()
	lines.append("%9d file(s) %14s bytes" % [files, grouped(bytes)])
	lines.append("%9d dir(s)  %14s bytes free" % [folders, grouped(bytes_free)])
	return "\n".join(lines)


func _dir_line(base: String, extension: String, is_folder: bool, bytes: int, when: Dictionary, long_name: String) -> String:
	var amount := "<DIR>       " if is_folder else "%12s" % grouped(bytes)
	var date := ""
	if not when.is_empty():
		var hour: int = when.hour
		date = "%02d-%02d-%02d %2d:%02d%s" % [when.month, when.day, when.year % 100, (hour + 11) % 12 + 1, when.minute, "p" if hour >= 12 else "a"]
	return "%-8s %-3s %s  %-15s %s" % [base, extension, amount, date, long_name]


## The DOS name of [param long_name], as Win95 makes it: "TAXES1~1.TXT" for "taxes 1995.txt".
## [param taken] holds the short names already given in the folder and gets this one.
static func short_name(long_name: String, taken: Dictionary) -> String:
	var dot := long_name.rfind(".")
	var base := long_name.left(dot) if dot > 0 else long_name
	var extension := long_name.substr(dot + 1) if dot > 0 else ""
	var clean := func(text: String) -> String:
		var kept := ""
		for c in text.to_upper():
			if c != " " and c != ".":
				kept += c
		return kept
	var short_base: String = clean.call(base)
	var short_extension: String = clean.call(extension).left(3)
	if short_base.length() > 8 or short_base != base.to_upper() or extension.length() > 3:
		var n := 1
		while true:
			var candidate := "%s~%d" % [short_base.left(8 - 1 - str(n).length()), n]
			if not taken.has(candidate + "." + short_extension):
				short_base = candidate
				break
			n += 1
	var short := short_base + ("." + short_extension if short_extension != "" else "")
	taken[short] = true
	return short


## [param value] with commas between the thousands: 1,234,567.
static func grouped(value: int) -> String:
	var text := str(value)
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, ",")
	return text


# TYPE prints a text file, by its long or its short name.
func _type(argument: String) -> String:
	var wanted := argument.strip_edges().to_upper()
	if wanted == "":
		return "Required parameter missing"
	var file := _file_in(_files_in(path), wanted)
	if file != null and not file.is_folder:
		return file.contents.trim_suffix("\n")
	return "File not found - %s" % argument.strip_edges()


func _cd(argument: String) -> String:
	var target := argument.strip_edges().to_upper()
	if target == "":
		return where()
	var found: Variant = _resolve(target)
	if found == null:
		return "Invalid directory"
	path = found
	return ""


# The folder path that [param target] names from the current folder, such as "..\TRACKER" or
# "C:\TRACKER"; null when there is no such folder.
func _resolve(target: String) -> Variant:
	var resolved := path.duplicate()
	target = target.trim_prefix("C:")
	if target.begins_with("\\"):
		resolved = PackedStringArray()
	for step in target.split("\\", false):
		if step == "..":
			if not resolved.is_empty():
				resolved.remove_at(resolved.size() - 1)
			continue
		var folder := _file_in(_files_in(resolved), step)
		if folder == null or not folder.is_folder:
			return null
		resolved.append(folder.name)
	return resolved


# Runs the program that [param command] names, with [param argument].
func _run_program(command: String, argument: String) -> String:
	if not launch.is_valid():
		return BAD_COMMAND
	var spec := command.to_upper()
	var slash := spec.rfind("\\")
	var places: Array[PackedStringArray] = []
	if slash >= 0:
		var folder_spec := spec.left(slash)
		var folder: Variant = _resolve("\\" if folder_spec in ["", "C:"] else folder_spec)
		if folder == null:
			return BAD_COMMAND
		places.append(folder)
	else:
		places.append(path)
		places.append_array(_search_path())
	var name := spec.substr(slash + 1)
	var names := [name] if name.get_extension() != "" else Array(RUNNABLE).map(func(e: String) -> String: return name + "." + e)
	for place: PackedStringArray in places:
		var files := _files_in(place)
		for wanted: String in names:
			var file := _file_in(files, wanted)
			if file != null and not file.is_folder and file.name.get_extension().to_upper() in RUNNABLE:
				return launch.call(file, argument)
	return BAD_COMMAND


# The folders of the PATH line in AUTOEXEC.BAT at the top of drive C, which exist.
func _search_path() -> Array[PackedStringArray]:
	var folders: Array[PackedStringArray] = []
	var autoexec := _file_in(drive, "AUTOEXEC.BAT")
	if autoexec == null:
		return folders
	for line: String in autoexec.contents.split("\n"):
		var upper := line.strip_edges().to_upper()
		if upper.begins_with("PATH ") or upper.begins_with("PATH="):
			for entry: String in upper.substr(5).strip_edges().trim_prefix("=").split(";", false):
				var folder: Variant = _resolve(entry.strip_edges() if entry.strip_edges().begins_with("C:") else "C:\\" + entry.strip_edges())
				if folder != null:
					folders.append(folder)
	return folders


# The file in [param files] whose long or short name is [param wanted], in upper case; null for none.
static func _file_in(files: Array, wanted: String) -> Win95File:
	var taken := {}
	for file: Win95File in files:
		if file.name.to_upper() == wanted or short_name(file.name, taken) == wanted:
			return file
	return null


# The files in the folder at [param folders], or [] when there is no such folder.
func _files_in(folders: PackedStringArray) -> Array:
	var files := drive
	for folder_name in folders:
		var found := files.filter(func(f: Win95File) -> bool: return f.is_folder and f.name == folder_name)
		if found.is_empty():
			return []
		files = found[0].children
	return files


# The short name of [param file] among [param files], its folder, which numbers the ~1, ~2 in order.
static func _short_in(files: Array, file: Win95File) -> String:
	var taken := {}
	for other: Win95File in files:
		var short := short_name(other.name, taken)
		if other == file:
			return short
	return ""
