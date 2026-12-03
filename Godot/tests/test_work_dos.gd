extends "res://tests/test.gd"
## The start-up echoes AUTOEXEC.BAT. Ctrl+C or Esc in CompuFunDB drops to DOS on the work computer's
## drive; DIR, CD and TYPE walk it, and CFDB brings the database back as it was, without a new
## start-up. CT runs CompuTrack: a song plays from the work modem's speaker, the pattern view follows
## its position, and Esc goes back to DOS.

## CompuFunDB.Mode, which a test can't name: CompuFunDB names the Game autoload.
const DATABASE: int = 0
const DOS: int = 1
const PROGRAM: int = 2


func run() -> void:
	check("a fresh day, CompuFunDB on", game.restore({"day": 1, "db_day": 1}), "")
	var speaker := AudioStreamPlayer3D.new()
	speaker.add_to_group(&"modem_speaker")
	root.add_child(speaker)
	var db: Control = load("res://compufun_db/compufun_db.tscn").instantiate()  # untyped: CompuFunDB names Game
	db.set("hdd_seek", null)
	root.add_child(db)
	await process_frame
	var boot: PackedStringArray = db.call("_autoexec_lines")
	check("the start-up echoes AUTOEXEC.BAT: CompuTrack's folder and the boss's note", [boot.has("PATH C:\\DOS;C:\\CFDB;C:\\TRACKER"), boot.has("REM CT IS MINE. NO MODS DURING OPENING HOURS! -BOSS")], [true, true])
	db.set("_column", 0)
	db.call("_type", "sound")
	_ctrl_c(db)
	check("Ctrl+C drops to DOS", [db.get("_mode"), _screen(db).contains("^C\n\nC:\\>")], [DOS, true])

	var dir := _command(db, "DIR")
	check("DIR lists the work drive", ["CFDB         <DIR>", "TRACKER      <DIR>", "AUTOEXEC BAT", "CONFIG   SYS"].all(func(s: String) -> bool: return dir.contains(s)), true)
	check("TYPE shows AUTOEXEC.BAT's PATH", _command(db, "TYPE AUTOEXEC.BAT").contains("PATH C:\\DOS;C:\\CFDB;C:\\TRACKER"), true)
	_command(db, "CT")
	check("CT is on the PATH, so it runs from C:\\", db.get("_mode"), PROGRAM)
	_press(db, KEY_ESCAPE)
	check("and Esc leaves it for DOS", db.get("_mode"), DOS)
	check("a DOS program is too big", _command(db, "EDIT").contains("Program too big to fit in memory"), true)
	_command(db, "CD TRACKER")
	dir = _command(db, "DIR")
	var songs := CompuTrack.songs_in("res://compufun_db/tracker/songs/")
	var short := DosShell.short_name(songs[0].get_file(), {})
	check("C:\\TRACKER holds CompuTrack and its songs", [dir.contains("CT       EXE"), dir.contains(short.get_basename().rpad(8) + " " + short.get_extension()), _screen(db).ends_with("C:\\TRACKER>_") or _screen(db).ends_with("C:\\TRACKER>")], [true, true, true])

	_command(db, "CFDB")
	check("CFDB, found on the PATH, brings the database back as it was", [db.get("_mode"), db.get("_typed"), db.get("_starting"), game.db_day], [DATABASE, "sound", false, 1])
	_ctrl_c(db)
	check("Ctrl+C again keeps DOS's folder", _screen(db).ends_with("^C\n\nC:\\TRACKER>_") or _screen(db).ends_with("^C\n\nC:\\TRACKER>"), true)
	_command(db, "CFDB")
	_press(db, KEY_ESCAPE)
	check("Esc exits the database to DOS, saying how to start it again", [db.get("_mode"), _screen(db).contains("Type CFDB to start it again.")], [DOS, true])

	_command(db, "CD \\")
	_command(db, "C:\\TRACKER\\CT.EXE")
	var track: Node = db.get("_program")
	check("C:\\TRACKER\\CT.EXE runs CompuTrack", [db.get("_mode"), track != null], [PROGRAM, true])
	if track == null:
		return
	_press(db, KEY_DOWN)
	_press(db, KEY_UP)
	_press(db, KEY_ENTER)
	check("Enter plays the song from the modem's speaker", [track.call("is_playing"), speaker.stream == load(CompuTrack.audio_path(songs[0]))], [true, true])
	var module := TrackerModule.open(songs[0])
	var position := [module.length / 3.0]  # an Array: a lambda captures a float by value
	track.set("clock", func() -> float: return position[0])
	var index := module.played_index(position[0])
	var row := module.played_row[index]
	var text := _screen(db).split("\n")
	check("the pattern view's middle row is the one that plays", [text[19].begins_with("\u2551%03d" % row), text[2].contains("Row %03d/" % row), text[2].contains("Order %03d/" % module.played_order[index])], [true, true, true])
	position[0] += 2.0
	var later := module.played_row[module.played_index(position[0])]
	check("and follows the position", [later != row, _screen(db).split("\n")[19].begins_with("\u2551%03d" % later)], [true, true])

	_press(db, KEY_SPACE)
	check("Space stops", [track.call("is_playing"), speaker.playing], [false, false])
	var widest := 0
	for i: int in songs.size():
		if TrackerModule.open(songs[i]).channels > TrackerModule.open(songs[widest]).channels:
			widest = i
	for i: int in widest:
		_press(db, KEY_DOWN)
	var channels := TrackerModule.open(songs[widest]).channels
	for i: int in channels:
		_press(db, KEY_RIGHT)
	var header := _screen(db).split("\n")[12]
	check("Right scrolls to the last of %d channels" % channels, [header.contains("Channel %d" % channels), header.contains("Channel 1 ")], [true, false])
	_press(db, KEY_ENTER)
	_press(db, KEY_ESCAPE)
	await process_frame
	check("Esc stops the song and goes back to DOS", [db.get("_mode"), is_instance_valid(track), speaker.playing, _screen(db).ends_with("C:\\>_") or _screen(db).ends_with("C:\\>")], [DOS, false, false, true])
	_press(db, KEY_ESCAPE)
	check("Esc on an empty DOS line leaves the screen to the game", db.call("_on_key", _key(KEY_ESCAPE)), false)

	game.restore({"day": 2, "db_day": 2})
	check("a new day starts in the database", db.get("_mode"), DATABASE)
	db.queue_free()
	speaker.queue_free()


# What the screen shows now, row by row, the ends of the rows trimmed.
func _screen(db: Control) -> String:
	var grid: TextGrid = db.get("_grid")
	grid.clear()
	db.call("_paint")
	var rows: PackedStringArray = []
	for y: int in grid.rows:
		rows.append(grid.row_text(y).strip_edges(false, true))
	return "\n".join(rows).strip_edges(false, true)


# Types [param line] at the DOS prompt and presses Enter; returns the screen after.
func _command(db: Control, line: String) -> String:
	for letter: String in line:
		var key := InputEventKey.new()
		key.unicode = letter.unicode_at(0)
		key.pressed = true
		db.call("_on_key", key)
	_press(db, KEY_ENTER)
	return _screen(db)


func _ctrl_c(db: Control) -> void:
	var key := _key(KEY_C)
	key.ctrl_pressed = true
	key.unicode = 0
	db.call("_on_key", key)


func _press(db: Control, keycode: Key) -> void:
	db.call("_on_key", _key(keycode))


func _key(keycode: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	return key
