class_name SaveGame
extends Resource
## The checkpoint of a play-through: the state as the last day started, kept between sessions, so
## that the loading screen offers Continue. Main writes it on Game.day_started. What it holds, and
## what a new piece of state must do, is in docs/save-game.md.

## The format. Raise it when an older checkpoint can no longer load; [method read] refuses those.
const VERSION: int = 1

## Every script field of Game and Job, and how the checkpoint keeps it: "snapshot" (Game.snapshot()
## holds it), "save" (this file holds it beside the snapshot), or why a session starts it afresh.
## test_save_game fails on a field that isn't here, so a new field must choose.
const GAME_FIELDS: Dictionary[String, String] = {
	"phase": "snapshot", "day": "snapshot", "arrivals": "snapshot", "daypart": "snapshot",
	"jobs": "snapshot", "focus": "snapshot", "connected": "snapshot", "calling": "snapshot",
	"phone_off_hook": "snapshot", "hand": "snapshot", "trashed": "snapshot", "printout": "snapshot",
	"printout_ticks": "snapshot", "visitor": "snapshot", "visit": "snapshot",
	"visitor_state": "snapshot", "visitor_from": "snapshot", "visitor_to": "snapshot",
	"view": "snapshot", "flags": "snapshot", "seen": "snapshot", "db_search": "snapshot",
	"db_day": "snapshot", "conversation": "snapshot",
	"setups": "save", "new_part_setups": "save",
	"week": "the story files: Game loads them as it starts",
	"story_errors": "the story files: Game loads them as it starts",
	"story_drafts": "the story files: Game loads them as it starts",
	"errand": "restore() finds it from the visitor and the arrivals",
	"leaving_lines": "a visitor who walks out; the checkpoint is a morning",
	"arrival": "a counter for scenes; restore() raises it",
	"jump": "a counter for scenes; restore() raises it",
	"day_number": "follows from the day", "warp": "follows from the day", "date": "follows from the day",
	"_next_order": "restore() finds it from the jobs",
	"_waited": "the wait for the next customer; restore() starts it again",
	"_wait": "the wait for the next customer; restore() starts it again",
	"_first_wait": "the wait for the next customer; restore() starts it again",
	"_pickup": "restore() finds it from the visitor",
}
const JOB_FIELDS: Dictionary[String, String] = {
	"customer": "snapshot", "errand": "snapshot", "slot": "snapshot", "order": "snapshot",
	"places": "snapshot", "blocker": "snapshot", "misplaced": "snapshot", "mat": "snapshot",
	"lying": "snapshot", "case_open": "snapshot", "was_opened": "snapshot",
	"panel_screws": "snapshot", "hardware_fixed": "snapshot", "software_fixed": "snapshot",
	"powered": "snapshot", "cd_tray_open": "snapshot", "problem": "snapshot", "tested": "snapshot",
	"unanswered": "snapshot",
	"broken": "save",
	"skips_boot": "lasts one boot, from the Story Lab",
	"heat_seconds": "seconds without a fan; the computer switches off long before a night ends",
	"fixed": "follows from the repair", "done": "follows from the repair",
}
## The fields of the running copy's types that a .tres doesn't keep (no @export), by script: the
## checkpoint holds each one ([method _runtime_of]). An @export field needs nothing: the file holds it.
const RUNTIME_FIELDS: Dictionary[String, Array] = {
	"res://win95/win95_setup.gd": ["defragmenting", "defrag_started_day", "defrag_started_daypart",
			"deleted_from", "recent_documents", "desktop_screenshot", "patched", "floppy_disk", "floppy_files"],
	"res://win95/win95_file.gd": ["seen_at"],
	"res://win95/desktop_screenshot.gd": ["taken"],
	"res://win95/email.gd": [],
}

## Where the checkpoint lives. A test points it at its own folder. The name is the game's own: on
## itch.io, every Godot game in a browser shares one user://.
static var path: String = "user://compufun_save.res"

## The format of this checkpoint (see [constant VERSION]).
@export var version: int = VERSION
## Game.snapshot() as the day started, with "broken" on each job (Game.restore takes it).
@export var state: Dictionary = {}
## Game.setups and Game.new_part_setups, by the resource path of the customer whose computer runs it.
@export var setups: Dictionary[String, Win95Setup] = {}
@export var new_part_setups: Dictionary[String, Win95Setup] = {}
## The fields in [constant RUNTIME_FIELDS] of each running copy, keyed as [member setups] and
## [member new_part_setups] are, with "new " before the key for the latter.
@export var runtime: Dictionary = {}


## True when a checkpoint file is there, readable or not.
static func exists() -> bool:
	return FileAccess.file_exists(path)


## The day number of the checkpoint at [member path], or 0 when there is none or it doesn't load.
static func saved_day() -> int:
	var save: Variant = read()
	return int(save.state.get("day", 0)) if save is SaveGame else 0


## Writes the checkpoint of Game's state now: to a file beside [member path], which it reads back,
## then over [member path]. A write that fails keeps the last good checkpoint. Returns "" or why
## it failed.
static func write() -> String:
	var save := SaveGame.new()
	save.state = Game.snapshot()
	var jobs: Array = save.state["jobs"]
	for i in jobs.size():
		(jobs[i] as Dictionary)["broken"] = Game.jobs[i].broken
	for pair: Array in [[Game.setups, save.setups, ""], [Game.new_part_setups, save.new_part_setups, "new "]]:
		var running: Dictionary = pair[0]
		for computer: Computer in running:
			var owner := _owner_of(computer)
			if owner == "":
				return "no customer of the week has the computer %s" % computer
			pair[1][owner] = running[computer]
			save.runtime[pair[2] + owner] = _runtime_of(running[computer])
	var temp := path.get_basename() + ".new.res"
	var err := ResourceSaver.save(save, temp)
	if err != OK:
		return "can't write %s: %s" % [temp, error_string(err)]
	var back: Variant = _load(temp)
	if back is String:
		return "the file written doesn't read back: %s" % back
	err = DirAccess.rename_absolute(temp, path)
	if err != OK:
		return "can't move %s to %s: %s" % [temp, path, error_string(err)]
	return ""


## The checkpoint at [member path]; null when there is no file; a String that says why for a file
## that doesn't load.
static func read() -> Variant:
	if not exists():
		return null
	return _load(path)


## Sets Game's state to this checkpoint's. Returns "" or why it refused; a refusal keeps Game's state.
func restore() -> String:
	var copies: Variant = running_copies()
	if copies is String:
		return copies
	var old := [Game.setups, Game.new_part_setups]
	Game.setups = copies[0]
	Game.new_part_setups = copies[1]
	var refused := Game.restore(state)
	if refused != "":
		Game.setups = old[0]
		Game.new_part_setups = old[1]
	return refused


## The running copies of this checkpoint, with their runtime fields, by computer: Game.setups' and
## Game.new_part_setups' as two dictionaries; or a String that says why there are none.
func running_copies() -> Variant:
	var new_setups: Dictionary[Computer, Win95Setup] = {}
	var new_part: Dictionary[Computer, Win95Setup] = {}
	for pair: Array in [[setups, new_setups, ""], [new_part_setups, new_part, "new "]]:
		var saved: Dictionary = pair[0]
		for owner: String in saved:
			var customer := load(owner) as Customer if ResourceLoader.exists(owner) else null
			if customer == null or customer.computer == null:
				return "the checkpoint has a computer of %s, which is not a customer with a computer" % owner
			var setup: Win95Setup = saved[owner]
			var refused := _restore_runtime(setup, runtime.get(pair[2] + owner, {}))
			if refused != "":
				return "%s: %s" % [owner, refused]
			pair[1][customer.computer] = setup
	return [new_setups, new_part]


static func _load(file: String) -> Variant:
	var save := ResourceLoader.load(file, "", ResourceLoader.CACHE_MODE_IGNORE) as SaveGame
	if save == null:
		return "%s is not a saved game that this game can read" % file
	if save.version != VERSION:
		return "%s is from another version of the game (format %d, not %d)" % [file, save.version, VERSION]
	return save


# The resource path of the customer whose computer is [param computer], or "".
static func _owner_of(computer: Computer) -> String:
	if Game.week == null:
		return ""
	for errand: Errand in Game.week.errands():
		if errand.customer != null and errand.customer.computer == computer:
			return errand.customer.resource_path
	return ""


# The fields of [param setup] in RUNTIME_FIELDS, as plain data that keeps the files that they name:
# the file saves a resource once, so a file in two places loads as one.
static func _runtime_of(setup: Win95Setup) -> Dictionary:
	var deleted_from: Array = []
	for file: Win95File in setup.deleted_from:
		var container: Array = setup.deleted_from[file]
		var folder: Variant = _folder_of(container, setup)
		if is_same(container, setup.desktop):
			folder = &"desktop"
		elif is_same(container, setup.drive_c):
			folder = &"drive_c"
		if folder == null:
			push_error("SaveGame: %s was deleted from a folder that is gone; Restore puts it on the desktop" % file.name)
			continue
		deleted_from.append([file, folder])
	var seen_at: Array = []
	for file in _every_file(setup):
		if file.seen_at != Vector2.ZERO:
			seen_at.append([file, file.seen_at])
	return {
		"defragmenting": setup.defragmenting,
		"defrag_started_day": setup.defrag_started_day,
		"defrag_started_daypart": setup.defrag_started_daypart,
		"deleted_from": deleted_from,
		"recent_documents": _plain(setup.recent_documents),
		"desktop_screenshot": setup.desktop_screenshot,
		"taken": setup.desktop_screenshot.taken if setup.desktop_screenshot != null else false,
		"patched": setup.patched,
		"floppy_disk": setup.floppy_disk,
		"floppy_files": _plain(setup.floppy_files),
		"seen_at": seen_at,
	}


# Puts back on [param setup] what _runtime_of kept. Returns "" or why it can't.
static func _restore_runtime(setup: Win95Setup, data: Dictionary) -> String:
	for key: String in ["defragmenting", "defrag_started_day", "defrag_started_daypart", "patched"]:
		if not data.has(key):
			return "the checkpoint misses %s" % key
		setup.set(key, data[key])
	setup.deleted_from.clear()
	for pair: Array in data.get("deleted_from", []):
		var folder: Variant = pair[1]
		if folder is Win95File:
			setup.deleted_from[pair[0]] = (folder as Win95File).children
		else:
			setup.deleted_from[pair[0]] = setup.desktop if folder == &"desktop" else setup.drive_c
	setup.recent_documents.assign(data.get("recent_documents", []))
	setup.desktop_screenshot = data.get("desktop_screenshot")
	if setup.desktop_screenshot != null:
		setup.desktop_screenshot.taken = data.get("taken", false)
	setup.floppy_disk = data.get("floppy_disk")
	setup.floppy_files.assign(data.get("floppy_files", []))
	for pair: Array in data.get("seen_at", []):
		(pair[0] as Win95File).seen_at = pair[1]
	return ""


# The folder in [param setup] whose children are [param container], or null.
static func _folder_of(container: Array, setup: Win95Setup) -> Win95File:
	for file in _every_file(setup):
		if is_same(file.children, container):
			return file
	return null


# Every file and folder of [param setup], at any depth: the desktop, drive C, the Recycle Bin and A:.
static func _every_file(setup: Win95Setup) -> Array[Win95File]:
	var all: Array[Win95File] = []
	var stack: Array = []
	for top: Array in [setup.desktop, setup.drive_c, setup.recycle_bin, setup.floppy_files]:
		stack.append_array(top)
	while not stack.is_empty():
		var file: Win95File = stack.pop_back()
		all.append(file)
		stack.append_array(file.children)
	return all


# An untyped copy of [param items]: the file keeps the items, not the type of the array.
static func _plain(items: Array) -> Array:
	var plain: Array = []
	plain.append_array(items)
	return plain
