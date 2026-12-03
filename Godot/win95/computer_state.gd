class_name ComputerState
extends Node
## The live Win95 state of one job's computer. ScreenView makes one desktop per job, at the job's
## first connection, and keeps it while the cable is on another computer. Its setup is the
## computer's running copy from Game.setup_for, which outlives this node: a power cycle or a return
## visit keeps the player's changes. It follows the job's power, and takes the running copy again
## while the power is off.

## The power came on, or the computer rebooted. [member setup] is ready: rebuild everything from it.
signal booted
## Windows starts to hang, as an overheating computer does; it reboots [param seconds] later.
signal hanging(seconds: float)
## The power went off.
signal powered_off
## Windows shut down (Start > Shut Down). The power stays on, and only a power cycle boots it again.
signal shut_down_done
## A setter changed [member setup]; re-read what you show.
signal changed

const _NEW_FOLDER_ICON := preload("res://win95/theme/icons/folder_closed_32.png")
const _SYSTEM_PATH := "C:\\WINDOWS\\SYSTEM"
const _PROGRAM_FILES_PATH := "C:\\Program Files"
const _START_MENU_PATH := "C:\\WINDOWS\\Start Menu"
const _WINDOWS_PATH := "C:\\WINDOWS"
## The fresh install whose program files in C:\WINDOWS are Win95's own ([method is_protected]).
const _CLEAN_INSTALL_PATH := "res://win95/clean_install.tres"

## The running copy; null when the computer has no Win95 setup. Change it only through the setters
## here, so that Game hears whether the problem is fixed.
var setup: Win95Setup
var is_on: bool = false
## The job whose computer this is. Set before the node enters the tree; [method adopt] changes it.
var job: Job

## Counts boots, so that a hang timer from an earlier boot does nothing.
var _boots: int = 0
## The boot whose desktop stayed up for the problem's hangs_after seconds; -1 for none.
var _stayed_up: int = -1
## Whether a floppy was in A: at the last sync; Game.eject_floppy takes it out from the world.
var _floppy_in_a: bool = false


func _ready() -> void:
	if job != null:
		setup = Game.setup_for(job)
		_floppy_in_a = setup != null and setup.floppy_in_a
		_report_fixed()
	Game.changed.connect(_sync)
	Game.changed.connect(_report_tested)
	_sync()


func set_sound(volume: float, muted: bool) -> void:
	if setup == null or (setup.volume == volume and setup.muted == muted):
		return
	setup.volume = volume
	setup.muted = muted
	_changed()


## Sets each Win95Setup property in [param values] (property name to value) and reports once, as
## a property sheet's Apply does. A name that Win95Setup lacks is a programmer error, and then
## nothing changes.
func apply_settings(values: Dictionary[StringName, Variant]) -> void:
	if setup == null:
		return
	for property in values:
		if not property in setup:
			push_error("ComputerState.apply_settings: Win95Setup has no setting %s" % property)
			return
	var any := false
	for property in values:
		if setup.get(property) != values[property]:
			setup.set(property, values[property])
			any = true
	if any:
		_changed()


## The Control Panel's icons: the applets of every file in C:\WINDOWS\SYSTEM whose name ends in
## .CPL, sorted by name as Win95 lists them.
func control_panel() -> Array[Applet]:
	var applets: Array[Applet] = []
	var system := setup.file_at(_SYSTEM_PATH) if setup != null else null
	if system == null:
		return applets
	for file: Win95File in system.children:
		if not file.is_folder and file.name.get_extension().to_lower() == "cpl":
			applets.append_array(file.applets)
	applets.sort_custom(func(a: Applet, b: Applet) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return applets


## The programs that Add/Remove Programs lists: the folders in C:\Program Files, by name.
func removable_programs() -> Array[Win95File]:
	var found: Array[Win95File] = []
	var program_files := setup.file_at(_PROGRAM_FILES_PATH) if setup != null else null
	if program_files != null:
		for file: Win95File in program_files.children:
			if file.is_folder:
				found.append(file)
	found.sort_custom(func(a: Win95File, b: Win95File) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return found


## Removes [param folder], one of [method removable_programs], for good, with every shortcut in the
## Start Menu and on the desktop that points into it and its name in installed_apps, as an
## uninstaller does.
func uninstall(folder: Win95File) -> void:
	var program_files := setup.file_at(_PROGRAM_FILES_PATH) if setup != null else null
	if program_files == null or not program_files.children.has(folder):
		push_error("ComputerState.uninstall: %s is not in %s" % [folder.name, _PROGRAM_FILES_PATH])
		return
	var inside := (_PROGRAM_FILES_PATH + "\\" + folder.name + "\\").to_lower()
	program_files.children.erase(folder)
	var start_menu := setup.file_at(_START_MENU_PATH)
	if start_menu != null:
		_remove_shortcuts(start_menu.children, inside)
	_remove_shortcuts(setup.desktop, inside)
	var app := setup.installed_apps.find(folder.name)
	if app >= 0:
		setup.installed_apps.remove_at(app)
	_changed()


## True when C:\Program Files\[param app_name] holds a file named [param program_name], as
## [method install] leaves it.
func is_installed(program_name: String, app_name: String) -> bool:
	return setup != null and setup.file_at("%s\\%s\\%s" % [_PROGRAM_FILES_PATH, app_name, program_name]) != null


## Installs a copy of [param program] as a setup program does: in C:\Program Files\[param app_name],
## making the folders that are missing, with a shortcut named [param app_name] in the Start menu's
## Programs and on the desktop, and [param app_name] in installed_apps. What is there already stays,
## so a second run adds only what is missing. Returns the installed program file; null while the
## computer has no setup, or with an error when a file stands where a folder goes.
func install(program: Win95File, app_name: String) -> Win95File:
	if setup == null:
		return null
	var folder := _make_folder(_PROGRAM_FILES_PATH + "\\" + app_name)
	var programs := _make_folder(_START_MENU_PATH + "\\Programs")
	if folder == null or programs == null:
		return null
	var path := "%s\\%s\\%s" % [_PROGRAM_FILES_PATH, app_name, program.name]
	var installed := setup.file_at(path)
	if installed == null:
		installed = program.duplicate_deep()
		_stamp(installed)
		folder.children.append(installed)
	for container: Array in [programs.children, setup.desktop]:
		if not container.any(func(file: Win95File) -> bool: return file.target.nocasecmp_to(path) == 0):
			var shortcut := Win95File.new()
			shortcut.name = app_name
			shortcut.icon = program.icon
			shortcut.target = path
			container.append(shortcut)
	if not setup.installed_apps.has(app_name):
		setup.installed_apps.append(app_name)
	_changed()
	return installed


# The folder at [param path] on drive C, made with the folders above it where they are missing;
# null, with an error, when a file stands in the way.
func _make_folder(path: String) -> Win95File:
	var parts := path.split("\\", false)
	var container: Array = setup.drive_c
	var folder: Win95File
	for i in range(1, parts.size()):
		var at := "\\".join(parts.slice(0, i + 1))
		folder = setup.file_at(at)
		if folder != null and not folder.is_folder:
			push_error("ComputerState: %s is a file, so no folder can be made there" % at)
			return null
		if folder == null:
			folder = Win95File.new()
			folder.name = parts[i]
			folder.icon = _NEW_FOLDER_ICON
			folder.is_folder = true
			container.append(folder)
		container = folder.children
	return folder


## Ends every task that is a Virus, then deletes for good every file on the desktop and drive C that
## is one and every StartUp shortcut to one (Win95Setup.remove_files), as CompuFun AntiVirus's
## Clean does.
## Returns how many files it deleted.
func remove_viruses() -> int:
	if setup == null:
		return 0
	for task in tasks():
		if task is Virus:
			task.stop()
	var removed := setup.remove_files(Virus.infects)
	if removed > 0:
		_changed()
	return removed


func _remove_shortcuts(container: Array, inside: String) -> void:
	for i in range(container.size() - 1, -1, -1):
		var file: Win95File = container[i]
		if file.is_folder:
			_remove_shortcuts(file.children, inside)
		elif file.target.to_lower().begins_with(inside):
			container.remove_at(i)


## This computer's clock: the game's date and the real time of day, moved by the setup's
## clock_offset_seconds. A Time datetime dictionary, weekday included.
func now() -> Dictionary:
	var offset := setup.clock_offset_seconds if setup != null else 0
	return Time.get_datetime_dict_from_unix_time(game_unix() + offset)


## The clock_offset_seconds that makes [method now] show [param t], a Time datetime dictionary.
func offset_for(t: Dictionary) -> int:
	return Time.get_unix_time_from_datetime_dict(t) - game_unix()


## The game's date and the real time of day, in Unix seconds: the clock with no offset.
static func game_unix() -> int:
	var t: Dictionary = Game.date
	t.merge(Time.get_time_dict_from_system(), true)
	return Time.get_unix_time_from_datetime_dict(t)


## Renames [param file] to [param new_name]. Returns why Win95 refused, as it says it, or "" when
## renamed or unchanged: a running task's file, or a folder that holds one, is in use.
func rename_file(file: Win95File, new_name: String) -> String:
	if setup == null or file.name == new_name:
		return ""
	if in_use(file):
		return _sharing_violation("rename", file)
	file.name = new_name
	_changed()
	return ""


## Saves [param text] as the contents of [param file], as Notepad's File > Save does.
func write_text(file: Win95File, text: String) -> void:
	if setup == null or file.contents == text:
		return
	file.contents = text
	_stamp(file)
	_changed()


## Saves [param image] as the picture of [param file], as Paint's File > Save does. Keeps a copy, so
## later strokes on [param image] stay unsaved.
func write_picture(file: Win95File, image: Image) -> void:
	if setup == null:
		return
	file.picture = ImageTexture.create_from_image(image.duplicate())
	_stamp(file)
	_changed()


## Puts [param file] first in the Start menu's Documents, as opening a document does in Win95,
## which lists 15.
func note_opened(file: Win95File) -> void:
	if setup == null:
		return
	setup.recent_documents.erase(file)
	setup.recent_documents.push_front(file)
	setup.recent_documents.resize(mini(setup.recent_documents.size(), 15))


## Marks [param email] read, as opening it in Exchange does, or unread with [param read] false, as
## Exchange's Edit > Mark as Unread does.
func mark_read(email: Email, read: bool = true) -> void:
	if setup == null or email.read == read:
		return
	email.read = read
	_changed()


## Puts a new mail in Sent Items, as Exchange's Send does: from [method Win95Setup.own_address],
## else the customer, dated by this computer's clock. Returns the mail, or null
## without a setup.
func send_email(to: String, subject: String, body: String) -> Email:
	if setup == null:
		return null
	var mail := Email.new()
	mail.folder = Email.Folder.SENT
	mail.read = true
	mail.from = setup.own_address()
	if mail.from == "" and job != null:
		mail.from = job.customer.display_name
	var t := now()
	mail.sent = "%04d-%02d-%02d %02d:%02d" % [t.year, t.month, t.day, t.hour, t.minute]
	mail.to = to
	mail.subject = subject
	mail.body = body
	setup.emails.append(mail)
	_changed()
	return mail


## Moves [param email] to [param folder], as Exchange's Delete moves it to Deleted Items.
func move_email(email: Email, folder: Email.Folder) -> void:
	if setup == null or email.folder == folder:
		return
	email.folder = folder
	_changed()


## Removes [param email] for good, as deleting it from Deleted Items does.
func purge_email(email: Email) -> void:
	if setup == null or not setup.emails.has(email):
		return
	setup.emails.erase(email)
	_changed()


## Moves [param files] into the Recycle Bin, and remembers where each came from; a file on the
## floppy in A: is gone for good. Returns why a file stayed, as Win95 says it, or "" when all went:
## a file in use (see [method in_use]) or protected ([method is_protected]) stays.
func delete_files(files: Array[Win95File]) -> String:
	if setup == null or files.is_empty():
		return ""
	var refused := ""
	var any := false
	for file in files:
		var from: Variant = _container_of(file)
		if from == null:
			push_error("ComputerState.delete_files: %s is not on the desktop, drive C or the floppy in A:" % file.name)
			continue
		var why := _access_denied("delete", file) if is_protected(file) else (_sharing_violation("delete", file) if in_use(file) else "")
		if why != "":
			if refused == "":
				refused = why
			continue
		(from as Array).erase(file)
		any = true
		if is_same(from, setup.floppy_files):
			continue  # a floppy has no Recycle Bin: the file is gone for good
		setup.deleted_from[file] = from
		setup.recycle_bin.append(file)
	if any:
		_changed()
	return refused


## Puts [param files] from the Recycle Bin back where they were deleted from; files that the setup
## put in the bin go to the desktop.
func restore_files(files: Array[Win95File]) -> void:
	if setup == null or files.is_empty():
		return
	for file in files:
		if not setup.recycle_bin.has(file):
			push_error("ComputerState.restore_files: %s is not in the Recycle Bin" % file.name)
			continue
		setup.recycle_bin.erase(file)
		var to: Array = setup.deleted_from.get(file, setup.desktop)
		to.append(file)
		setup.deleted_from.erase(file)
	_changed()


## Removes [param files] from the Recycle Bin for good.
func purge_files(files: Array[Win95File]) -> void:
	if setup == null or files.is_empty():
		return
	for file in files:
		setup.recycle_bin.erase(file)
		setup.deleted_from.erase(file)
	_changed()


func empty_recycle_bin() -> void:
	if setup != null:
		purge_files(setup.recycle_bin.duplicate())


## Moves [param files] into [param container] (the desktop, drive_c or a folder's children), as
## Cut and Paste or a drag do. [param places] says where each one stands on the desktop
## (Win95File.desktop_position); without it, a moved file lines up with the others. Returns why a
## file stayed where it was, as Win95 says it, or "" when all moved.
func move_files(files: Array[Win95File], container: Array, places: Array[Vector2] = []) -> String:
	if setup == null:
		return "Cannot move files: the computer is off."
	var refused := ""
	for i in files.size():
		var file := files[i]
		var from: Variant = _container_of(file)
		var why := ""
		var place := places[i] if i < places.size() else Vector2.ZERO
		if from == null:
			why = "Cannot move %s: Cannot find the specified file. Make sure you specify the correct path and filename." % file.name
		elif is_same(from, container):
			if i < places.size():
				file.desktop_position = place.round()  # whole pixels, as Win95 has
				file.seen_at = Vector2.ZERO
			continue
		elif file.is_folder and _holds(file.children, container):
			why = "Cannot move %s: The destination folder is a subfolder of the source folder." % file.name
		elif container.any(func(other: Win95File) -> bool: return other.name.nocasecmp_to(file.name) == 0):
			why = "Cannot move %s: There is already a file with the same name in this location." % file.name
		elif is_protected(file):
			why = _access_denied("move", file)
		elif in_use(file):
			why = _sharing_violation("move", file)
		if why != "":
			if refused == "":
				refused = why
			continue
		(from as Array).erase(file)
		container.append(file)
		file.desktop_position = place.round()
		file.seen_at = Vector2.ZERO
	_changed()
	return refused


# [param container] is [param children] or the children of a folder somewhere in it.
static func _holds(children: Array, container: Array) -> bool:
	if is_same(children, container):
		return true
	for file: Win95File in children:
		if file.is_folder and _holds(file.children, container):
			return true
	return false


## Adds an empty folder named "New Folder" (or "New Folder (2)", ...) to [param container]: the
## setup's desktop or drive_c, or a folder's children. Returns it.
func new_folder(container: Array) -> Win95File:
	var taken := {}
	for file: Win95File in container:
		taken[file.name] = true
	var folder := Win95File.new()
	folder.name = "New Folder"
	var n := 2
	while taken.has(folder.name):
		folder.name = "New Folder (%d)" % n
		n += 1
	folder.icon = _NEW_FOLDER_ICON
	folder.is_folder = true
	container.append(folder)
	_changed()
	return folder


## The installed programs: program files on drive C, at any depth, whose names end in .EXE or
## .COM, as Win95 runs only those.
func installed_programs() -> Array[Win95File]:
	var found: Array[Win95File] = []
	if setup != null:
		_collect_programs(setup.drive_c, func(file: Win95File) -> bool: return is_runnable(file), found)
	return found


## The program files on drive C whose app opens files with [param extension] (lower case, no dot),
## installed or not: a program file that lost its .EXE still claims its files. Apps whose root sets
## claims_file_types come first, as Office 97's setup registered .doc to Word over WordPad.
func programs_for(extension: String) -> Array[Win95File]:
	var found: Array[Win95File] = []
	if setup != null and extension != "":
		_collect_programs(setup.drive_c, func(file: Win95File) -> bool: return opens_of(file.program).has(extension), found)
	var claiming: Array[Win95File] = []
	var others: Array[Win95File] = []
	for program in found:
		(claiming if Win95File.root_property(program.program, &"claims_file_types") == true else others).append(program)
	claiming.append_array(others)
	return claiming


## True when [param file] is a program file that Win95 would run: it has a program, and its name
## ends in .EXE or .COM.
static func is_runnable(file: Win95File) -> bool:
	return file.program != null and is_program_name(file.name)


## True when Win95 would run a file named [param file_name]: it ends in .EXE or .COM.
static func is_program_name(file_name: String) -> bool:
	return file_name.get_extension().to_lower() in ["exe", "com"]


## The extensions that the app in [param program] opens: its root's `opens` (see
## Win95File.root_property).
static func opens_of(program: PackedScene) -> Array:
	var opens: Variant = Win95File.root_property(program, &"opens")
	return opens if opens is Array else []


## Where [param file] is, as Properties shows it: "Desktop", "C:\", "C:\WINDOWS", "A:\" or
## "Recycle Bin".
func location_of(file: Win95File) -> String:
	if setup.desktop.has(file):
		return "Desktop"
	if setup.floppy_files.has(file):
		return "A:\\"
	if setup.recycle_bin.has(file):
		return "Recycle Bin"
	var path: Variant = _folder_path(setup.drive_c, file, "C:")
	return path if path != null else "C:\\"


## Where [param file] in the Recycle Bin was deleted from, as its Original Location column shows
## it: "C:\WINDOWS\Desktop", "C:\" or "C:\WINDOWS". The setup's own bin files came from the desktop.
func original_location(file: Win95File) -> String:
	var from: Array = setup.deleted_from.get(file, setup.desktop)
	if is_same(from, setup.desktop):
		return "C:\\WINDOWS\\Desktop"
	var folder := _folder_holding(setup.drive_c, from)
	return path_of(folder) if folder != null else "C:\\"


# The folder whose children are [param children], by identity: two empty folders are equal Arrays.
func _folder_holding(container: Array, children: Array) -> Win95File:
	for other: Win95File in container:
		if other.is_folder:
			if is_same(other.children, children):
				return other
			var found := _folder_holding(other.children, children)
			if found != null:
				return found
	return null


func _folder_path(container: Array, file: Win95File, path: String) -> Variant:
	if container.has(file):
		return path + "\\" if path == "C:" else path
	for other: Win95File in container:
		if other.is_folder:
			var found: Variant = _folder_path(other.children, file, path + "\\" + other.name)
			if found != null:
				return found
	return null


## The full path of [param file], as Notepad names it: "C:\WINDOWS\Desktop\todo.txt".
func path_of(file: Win95File) -> String:
	var location := location_of(file)
	if location == "Desktop":
		location = "C:\\WINDOWS\\Desktop"
	return location.trim_suffix("\\") + "\\" + file.name


func _collect_programs(container: Array, wanted: Callable, found: Array[Win95File]) -> void:
	for file: Win95File in container:
		if file.is_folder:
			_collect_programs(file.children, wanted, found)
		elif file.program != null and wanted.call(file):
			found.append(file)


## True when [param file] is on the desktop, drive C or the floppy in A:, at any depth; false in the
## Recycle Bin.
func has_file(file: Win95File) -> bool:
	return setup != null and _container_of(file) != null


## Runs [param task], made from the program [param file], as a task without a window: it starts at
## once and runs until it stops, End Task stops it, or Windows shuts down, restarts or loses power.
func run_task(task: BackgroundTask, file: Win95File) -> void:
	task.file = file
	add_child(task)
	task.stopped.connect(changed.emit)
	task.start(self)
	changed.emit()


## The running tasks, oldest first.
func tasks() -> Array[BackgroundTask]:
	var running: Array[BackgroundTask] = []
	for child in get_children():
		if child is BackgroundTask and (child as BackgroundTask).is_running():
			running.append(child)
	return running


## True while a running task runs from [param file], or from a file inside the folder
## [param file]: Win95 refuses to delete, rename or move it.
func in_use(file: Win95File) -> bool:
	return tasks().any(func(task: BackgroundTask) -> bool:
		return task.file == file or (file.is_folder and _find_container(file.children, task.file) != null))


## True for one of Win95's own program files in C:\WINDOWS (a program that a clean install has there),
## whatever it is named now, and for C:\WINDOWS while it holds one: Win95 refuses to delete or move
## them, so that a problem that renames them (noimages) or needs one (Disk Defragmenter) stays
## fixable. Renaming them works.
func is_protected(file: Win95File) -> bool:
	var windows := setup.file_at(_WINDOWS_PATH) if setup != null else null
	if windows == null:
		return false
	if file == windows:
		return windows.children.any(_is_own_program)
	return windows.children.has(file) and _is_own_program(file)


static var _own_programs: Dictionary[String, bool] = {}


# True when [param file] runs one of the programs in a clean install's C:\WINDOWS.
static func _is_own_program(file: Win95File) -> bool:
	if _own_programs.is_empty():
		var clean := load(_CLEAN_INSTALL_PATH) as Win95Setup
		var windows := clean.file_at(_WINDOWS_PATH) if clean != null else null
		if windows == null:
			push_error("ComputerState: %s has no %s to tell Win95's own programs by" % [_CLEAN_INSTALL_PATH, _WINDOWS_PATH])
			return false
		for each: Win95File in windows.children:
			if each.program != null:
				_own_programs[each.program.resource_path] = true
	return file.program != null and _own_programs.has(file.program.resource_path)


static func _access_denied(verb: String, file: Win95File) -> String:
	return "Cannot %s %s: Access is denied.\n\nMake sure the disk is not full or write-protected and that the file is not currently in use." % [verb, file.name]


static func _sharing_violation(verb: String, file: Win95File) -> String:
	return "Cannot %s %s: There has been a sharing violation.\nThe source or destination file may be in use." % [verb, file.name]


func _end_tasks() -> void:
	for task in tasks():
		task.stop()


## The Array that holds [param file] (the desktop, drive C, the floppy in A: or a folder's
## children), or null.
func _container_of(file: Win95File) -> Variant:
	for top: Array in [setup.desktop, setup.drive_c, setup.floppy_files]:
		var found: Variant = _find_container(top, file)
		if found != null:
			return found
	return null


func _find_container(container: Array, file: Win95File) -> Variant:
	if container.has(file):
		return container
	for other: Win95File in container:
		if other.is_folder:
			var found: Variant = _find_container(other.children, file)
			if found != null:
				return found
	return null


## Shuts Windows down: the running boot ends, with its hang and its test (see
## [method reached_desktop]), and [signal shut_down_done] fires. The power stays on, so the computer
## boots again only after its power button turns it off and on. Does nothing while it is off.
func shut_down() -> void:
	if not is_on:
		return
	_boots += 1
	_end_tasks()
	shut_down_done.emit()


## Restarts the computer: Windows shuts down, and [param wait_seconds] later the power goes off,
## then [param off_seconds] later on again, through Game.set_powered as the power button does. It
## stops where the player switches the power or takes the job off the counter meanwhile. Does
## nothing while it is off.
func restart(wait_seconds: float, off_seconds: float) -> void:
	if not is_on:
		return
	shut_down()
	var boot := _boots
	await get_tree().create_timer(wait_seconds).timeout
	if not _still_on(boot):
		return
	Game.set_powered(job, false)
	await get_tree().create_timer(off_seconds).timeout
	if boot == _boots and not job.powered and job in Game.jobs:
		Game.set_powered(job, true)


## Runs on as [param heir], the job that Game.restore made anew for this computer. A different
## running copy boots, as the computer is then another one.
func adopt(heir: Job) -> void:
	job = heir
	var running := Game.setup_for(heir)
	if running != setup:
		setup = running
		if is_on:
			_boots += 1
			booted.emit()
	_sync()


func _sync() -> void:
	if not is_on:
		setup = Game.setup_for(job)  # a swapped part can bring its own setup (Problem.new_part_setup)
	if setup != null and setup.floppy_in_a != _floppy_in_a:
		_floppy_in_a = setup.floppy_in_a
		changed.emit()
	var on := setup != null and job.powered
	if on == is_on:
		return
	is_on = on
	if on:
		_boots += 1
		booted.emit()
	else:
		_end_tasks()
		powered_off.emit()


## The desktop appeared after a boot. A problem that hangs Windows starts counting: the computer
## hangs, then reboots, and does it again after every boot until the hardware is fixed. A desktop
## that stays up that long tests the computer (see [member Job.tested]).
func reached_desktop() -> void:
	var problem := job.problem if job.problem != null else Problem.new()
	var boot := _boots
	var hangs := problem.hangs_after > 0.0 and not job.hardware_fixed
	if problem.hangs_after > 0.0:
		await get_tree().create_timer(problem.hangs_after).timeout
		if not _still_on(boot):
			return
	if not hangs or job.hardware_fixed:
		_stayed_up = boot
		_report_tested()
		return
	hanging.emit(problem.hang_seconds)
	await get_tree().create_timer(problem.hang_seconds).timeout
	if _still_on(boot):  # hung is hung, also if the fan was fixed meanwhile
		_boots += 1
		_end_tasks()
		booted.emit()


func _still_on(boot: int) -> bool:
	return boot == _boots and is_on and job in Game.jobs


func _report_tested() -> void:
	if _still_on(_stayed_up) and job.fixed and not job.tested:
		Game.set_tested(job)


## Starts Disk Defragmenter on drive C. Game finishes it at Game.defrag_finish (Win95Setup's
## defrag_finish_day or defrag_days, and defrag_daypart), while the computer is on, or as it next comes on.
## Switching off keeps the run, and the next boot reopens its window (Win95's StartUp pass). Does
## nothing while a run goes or its "complete" box waits (Win95Setup.defrag_complete).
func start_defrag() -> void:
	if setup == null or setup.defragmenting or setup.defrag_complete:
		return
	setup.defragmenting = true
	setup.defrag_started_day = Game.day_number
	setup.defrag_started_daypart = Game.daypart
	Game.finish_due_defrags()  # a run that a fixed finish day has already passed
	_changed()


## The player OKs the box that says Disk Defragmenter's run is complete
## ([member Win95Setup.defrag_complete]): drive C is no longer fragmented, which fixes the Defrag
## problem. Does nothing while no box waits.
func confirm_defrag() -> void:
	if setup == null or not setup.defrag_complete:
		return
	setup.defrag_complete = false
	setup.fragmented = false
	_changed()


## Stops the running Disk Defragmenter; drive C stays fragmented, and a new run starts over.
func stop_defrag() -> void:
	if setup == null or not setup.defragmenting:
		return
	setup.defragmenting = false
	_changed()


func _stamp(file: Win95File) -> void:
	var t := now()
	file.modified = "%s %s" % [Win95Time.long_date(t), Win95Time.clock(t, true)]


func _changed() -> void:
	changed.emit()
	_report_fixed()


func _report_fixed() -> void:
	if setup != null and job.software_check() != null:
		Game.set_software_fixed(job, job.software_check().is_fixed(setup))
