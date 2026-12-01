extends "res://tests/test.gd"
## The checkpoint (SaveGame): every field of Game, Job and the running copy's types says how the save
## keeps it; a checkpoint written and read back gives the same state and the same running copies, with
## the files that two places share still one file; a checkpoint that Game refuses keeps the state, and
## a file that isn't a checkpoint says so.

const SAVE_GAME_PATH := "res://save_game.gd"  # loaded at run time: it names the Game autoload
const JOB_PATH := "res://customers/job.gd"
const DISK := "res://parts/antivirus_floppy.tres"


func run() -> void:
	var save_game: GDScript = load(SAVE_GAME_PATH)
	var constants := save_game.get_script_constant_map()
	_check_fields("Game", game.get_script(), constants.GAME_FIELDS.keys(), false)
	_check_fields("Job", load(JOB_PATH), constants.JOB_FIELDS.keys(), false)
	for script_path: String in constants.RUNTIME_FIELDS:
		_check_fields(script_path, load(script_path), constants.RUNTIME_FIELDS[script_path], true)

	check("no checkpoint yet", [save_game.call(&"exists"), save_game.call(&"read")], [false, null])
	var refused: String = game.restore({"day": 4, "phase": "CLOSED", "jobs": [{"errand": "0202_young_entrepreneur"}, {"errand": "0301_office_girl"}]})
	check("the morning restores", refused, "")
	var entrepreneur: Job = game.jobs[0]
	var office_girl: Job = game.jobs[1]
	var setup: Win95Setup = game.setup_for(office_girl)
	game.setup_for(entrepreneur)
	var new_part: Win95Setup = (load("res://win95/clean_install.tres") as Win95Setup).copy()
	game.new_part_setups[entrepreneur.customer.computer] = new_part

	var folder: Win95File = setup.drive_c.filter(func(f: Win95File) -> bool: return f.is_folder and not f.children.is_empty()).front()
	var deleted: Win95File = folder.children.pop_back()
	setup.recycle_bin.append(deleted)
	setup.deleted_from[deleted] = folder.children
	var document: Win95File = folder.children.front()
	setup.recent_documents.push_front(document)
	var painted := Win95File.new()
	painted.name = "SMILE.BMP"
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.set_pixel(1, 2, Color.RED)
	painted.picture = ImageTexture.create_from_image(image)
	setup.desktop.append(painted)
	setup.desktop[0].seen_at = Vector2(12, 34)
	setup.insert_floppy(load(DISK))
	setup.defragmenting = true
	setup.defrag_started_day = 3
	setup.defrag_started_daypart = 2
	var shot := DesktopScreenshot.new()
	var screen := Image.create(DesktopScreenshot.SIZE.x, DesktopScreenshot.SIZE.y, false, Image.FORMAT_RGB8)
	screen.set_pixel(3, 4, Color.BLUE)
	shot.picture = screen
	shot.taken = true
	setup.desktop_screenshot = shot
	setup.wallpaper = shot
	setup.muted = true
	setup.emails[0].read = not setup.emails[0].read
	var patched := setup.patched.duplicate()
	var state: Dictionary = game.snapshot()
	var dumps := [plain(setup), plain(game.setups[entrepreneur.customer.computer]), plain(new_part)]

	check("the checkpoint writes", save_game.call(&"write"), "")
	check("and is there", [save_game.call(&"exists"), save_game.call(&"saved_day")], [true, 4])
	game.reboot()
	check("a new game forgets the computers", game.setups.size(), 0)
	var save: Variant = save_game.call(&"read")
	check("it reads back", save is Resource, true)
	if not save is Resource:
		return
	check("Continue restores it", save.call(&"restore"), "")
	check("the state is the same", game.snapshot(), state)
	check("each job keeps its break", game.jobs.map(func(j: Job) -> bool: return j.broken), [true, true])
	var back: Win95Setup = game.setups.get(office_girl.customer.computer)
	check("each running copy is the same", [plain(back), plain(game.setups.get(entrepreneur.customer.computer)), plain(game.new_part_setups.get(entrepreneur.customer.computer))], dumps)
	if back == null:
		return
	var back_folder := back.file_at("C:\\" + folder.name)
	var back_deleted: Win95File = back.recycle_bin.back()
	check("Restore puts the deleted file back in its folder", is_same(back.deleted_from.get(back_deleted), back_folder.children), true)
	check("Start > Documents names the file on the drive", back.recent_documents.front() == back_folder.children.front(), true)
	check("the wallpaper is the prank's screenshot, as it was taken", [back.wallpaper == back.desktop_screenshot, back.desktop_screenshot.taken,
			back.desktop_screenshot.picture.get_pixel(3, 4)], [true, true, Color.BLUE])
	check("the floppy in A: is the box's disk", back.floppy_disk == load(DISK), true)
	check("the setup patches it has are the same", back.patched, patched)
	check("a picture made in Paint keeps its pixels", (back.desktop.back() as Win95File).picture.get_image().get_pixel(1, 2), Color.RED)
	var setups_before: Dictionary = game.setups
	save.set(&"state", {"day": 99})
	check("a checkpoint that Game refuses says why", str(save.call(&"restore")).contains("no day 99"), true)
	check("and keeps the state", [game.snapshot(), is_same(game.setups, setups_before)], [state, true])

	var bad := FileAccess.open(save_game.get(&"path"), FileAccess.WRITE)
	bad.store_string("not a checkpoint")
	bad.close()
	check("a file that isn't a checkpoint says why", str(save_game.call(&"read")).contains("not a saved game"), true)


# Fails when a script field of [param script] is missing from [param listed], or [param listed] names
# a field that isn't there. [param runtime_only]: only the fields that a .tres doesn't keep.
func _check_fields(label: String, script: Script, listed: Array, runtime_only: bool) -> void:
	var fields: Array[String] = []
	for property: Dictionary in script.get_script_property_list():
		if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		if runtime_only and property.usage & PROPERTY_USAGE_STORAGE:
			continue
		fields.append(property.name)
	var missing := fields.filter(func(f: String) -> bool: return f not in listed)
	var stale := listed.filter(func(f: String) -> bool: return f not in fields)
	check("%s: every field says how the save keeps it (docs/save-game.md)" % label, [missing, stale], [[], []])
