class_name CompuTrack
extends Node
## CompuTrack 1.0, the work computer's tracker: a text-mode program that the DOS prompt of
## CompuFunDB runs (C:\TRACKER\CT.EXE). It lists the songs in [member songs_dir], plays one from the
## work computer's speaker, and shows its order list, its instruments, its pattern with the playing
## row in the middle, and a VU bar per channel. A song is a module file (TrackerModule.READERS) and
## an OGG of the same name that tools/render_modules.sh renders from it: Godot plays no modules, so
## the pattern view follows the OGG's playback position through the module's row times.
## Keys: Up and Down pick a song, Enter or F5 plays it, Space or F8 stops, Left and Right scroll the
## channels, Page Up and Page Down the instruments, Esc or Ctrl+C leaves to DOS.

## The player left the program: back to the DOS prompt. The song has stopped.
signal exited
## What the program shows changed; its owner repaints.
signal changed

## The folder of the songs: each module file in it, with its OGG beside it.
@export_dir var songs_dir: String = "res://compufun_db/tracker/songs/"
## How fast a channel's VU bar falls after its note: its height is multiplied by e^-x each second.
@export var vu_decay: float = 3.0

## The work computer's speaker, which the song plays from; set before the program enters the tree.
## Null: no song plays, and the status line says so.
var speaker: AudioStreamPlayer3D
## Returns the playing song's position in seconds; by default the speaker's, corrected for the mix.
var clock: Callable = _speaker_seconds

## The rows of the screen: the header, the lists, the pattern view, the status line.
const LIST_TOP: int = 5
const LIST_ROWS: int = 6
const CHANNEL_HEADER: int = 12
const PATTERN_TOP: int = 13
const PATTERN_ROWS: int = 13
const VU_ROW: int = 26
## The columns: the songs, the orders and the instruments; each channel's cell, with its separator.
const SONGS_X: int = 1
const ORDERS_X: int = 18
const INSTRUMENTS_X: int = 31
const CHANNEL_WIDTH: int = 14
const VISIBLE_CHANNELS: int = 5
## How often the VU bars fall a step, per second.
const VU_FRAMES: int = 20
const EFFECT_DIGITS: String = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

@warning_ignore_start("integer_division")

var _songs: PackedStringArray = []
## The 8.3 names of [member _songs], as DIR shows them.
var _names: PackedStringArray = []
var _cursor: int = 0
## Every module read so far, by path; null for one that can't be read.
var _modules: Dictionary[String, TrackerModule] = {}
## The song that plays, and its OGG; empty while none does.
var _playing: String = ""
var _stream: AudioStream
var _first_channel: int = 0
var _first_instrument: int = 0
## The playing row and VU frame that the screen last showed.
var _painted: Vector2i = Vector2i(-1, -1)
## What the status line says instead of the song's state, until the next key.
var _status: String = ""


func _ready() -> void:
	_songs = songs_in(songs_dir)
	var taken := {}
	for path: String in _songs:
		_names.append(DosShell.short_name(path.get_file(), taken))
	set_process(false)


func _exit_tree() -> void:
	stop()


## The module files in [param dir] that CompuTrack reads, sorted; an error names a folder that
## can't be opened.
static func songs_in(dir: String) -> PackedStringArray:
	var songs := PackedStringArray()
	var files := DirAccess.get_files_at(dir)
	if files.is_empty() and DirAccess.get_open_error() != OK:
		push_error("CompuTrack: can't list the songs in %s: %s" % [dir, error_string(DirAccess.get_open_error())])
	for file: String in files:
		if TrackerModule.READERS.has(file.get_extension().to_lower()):
			songs.append(dir.path_join(file))
	songs.sort()
	return songs


## The OGG that tools/render_modules.sh renders from the module at [param module_path].
static func audio_path(module_path: String) -> String:
	return module_path.get_basename() + ".ogg"


## Starts the program as DOS runs it: [param argument], a song's name, picks that song.
func start(argument: String) -> void:
	var wanted := argument.strip_edges().to_upper()
	for i: int in _songs.size():
		if wanted != "" and wanted in [_names[i], _songs[i].get_file().to_upper(), _names[i].get_basename()]:
			_cursor = i
	if _songs.is_empty():
		_status = "No songs in %s" % songs_dir


## True while a song plays from the speaker.
func is_playing() -> bool:
	return _playing != "" and speaker != null and speaker.playing and speaker.stream == _stream


## Plays the song under the cursor from the start, or says why it can't in the status line.
func play() -> void:
	if _songs.is_empty():
		return
	var path := _songs[_cursor]
	if _module(path) == null:
		_status = "Can't read %s" % _names[_cursor]
		return
	var ogg := audio_path(path)
	var stream := load(ogg) as AudioStream if ResourceLoader.exists(ogg) else null
	if stream == null:
		push_error("CompuTrack: %s has no OGG at %s: run tools/render_modules.sh" % [path, ogg])
		_status = "Can't play %s: not rendered" % _names[_cursor]
		return
	if speaker == null:
		push_error("CompuTrack: no speaker to play %s from" % path)
		_status = "No sound card"
		return
	stop()
	speaker.stream = stream
	speaker.play()
	_playing = path
	_stream = stream
	_first_channel = 0
	set_process(true)


## Stops the song, if one plays.
func stop() -> void:
	if is_playing():
		speaker.stop()
	_playing = ""
	set_process(false)


## Handles [param key]; true when it did, which is every key while the program runs.
func key(event: InputEventKey) -> bool:
	_status = ""
	if event.keycode == KEY_ESCAPE or (event.keycode == KEY_C and event.ctrl_pressed):
		stop()
		exited.emit()
		return true
	var module := _shown()
	match event.keycode:
		KEY_UP:
			_cursor = maxi(_cursor - 1, 0)
		KEY_DOWN:
			_cursor = clampi(_cursor + 1, 0, maxi(_songs.size() - 1, 0))
		KEY_ENTER, KEY_KP_ENTER, KEY_F5:
			play()
		KEY_SPACE, KEY_F8:
			stop()
		KEY_LEFT:
			_first_channel = maxi(_first_channel - 1, 0)
		KEY_RIGHT:
			_first_channel = clampi(_first_channel + 1, 0, maxi((module.channels if module != null else 0) - VISIBLE_CHANNELS, 0))
		KEY_PAGEUP:
			_first_instrument = maxi(_first_instrument - LIST_ROWS * 2, 0)
		KEY_PAGEDOWN:
			if module != null and _first_instrument + LIST_ROWS * 2 < module.instruments.size():
				_first_instrument += LIST_ROWS * 2
	if module != _shown():
		_first_channel = 0
		_first_instrument = 0
	changed.emit()
	return true


# Repaints when the playing row changes and at VU_FRAMES a second; stops following the song once it
# ends or something else takes the speaker.
func _process(_delta: float) -> void:
	if not is_playing():
		_playing = ""
		set_process(false)
		changed.emit()
		return
	var seconds: float = clock.call()
	var moment := Vector2i(_module(_playing).played_index(seconds), floori(seconds * VU_FRAMES))
	if moment != _painted:
		_painted = moment
		changed.emit()


func _speaker_seconds() -> float:
	if speaker == null:
		return 0.0
	return maxf(speaker.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency(), 0.0)


# The module at [param path], read once.
func _module(path: String) -> TrackerModule:
	if not _modules.has(path):
		_modules[path] = TrackerModule.open(path)
	return _modules[path]


# The song that the screen shows: the one that plays, else the one under the cursor.
func _shown() -> TrackerModule:
	if is_playing():
		return _module(_playing)
	return _module(_songs[_cursor]) if not _songs.is_empty() else null


## Paints the program on [param grid], an 80 x 30 text screen.
func paint(grid: TextGrid) -> void:
	var module := _shown()
	var playing := is_playing()
	var seconds := clampf(clock.call(), 0.0, module.length) if playing and module != null else 0.0
	var index := module.played_index(seconds) if module != null and not module.played_at.is_empty() else -1
	var file := _names[_songs.find(_playing)] if playing else (_names[_cursor] if not _songs.is_empty() else "")
	grid.bar(0, " CompuTrack 1.0", "C:\\TRACKER\\%s " % file, grid.bar_color)
	_frame(grid)
	_paint_songs(grid)
	if module != null:
		var title := module.title if module.title != "" else file
		grid.put(1, 1, "Song: ", grid.text_color)
		grid.put(7, 1, title, grid.bright_color)
		var kind := "%s, %d channels" % [module.format, module.channels]
		grid.put(grid.columns - 1 - kind.length(), 1, kind, grid.text_color)
		if index >= 0:
			_paint_position(grid, module, index, seconds, playing)
			_paint_orders(grid, module, index)
			_paint_instruments(grid, module, index if playing else -1)
			_paint_pattern(grid, module, index, seconds, playing)
	var state := "Playing" if playing else "Stopped"
	grid.bar(28, " " + (_status if _status != "" else state), "%d songs " % _songs.size(), grid.bar_color)
	grid.put(1, 29, "\u2191\u2193 Song  Enter Play  Space Stop  \u2190\u2192 Channels  PgUp/PgDn Samples  Esc DOS", grid.text_color)


func _frame(grid: TextGrid) -> void:
	var right := grid.columns - 1
	for y: int in range(3, 28):
		grid.put(0, y, "\u2551", grid.text_color)
		grid.put(right, y, "\u2551", grid.text_color)
	for x: int in [ORDERS_X - 1, INSTRUMENTS_X - 1]:
		for y: int in range(4, 11):
			grid.put(x, y, "\u2551", grid.text_color)
	var line := "\u2550".repeat(right - 1)
	grid.put(0, 3, "\u2554" + line + "\u2557", grid.text_color)
	grid.put(0, 11, "\u2560" + line + "\u2563", grid.text_color)
	grid.put(0, 27, "\u255a" + line + "\u255d", grid.text_color)
	for x: int in [ORDERS_X - 1, INSTRUMENTS_X - 1]:
		grid.put(x, 3, "\u2566", grid.text_color)
		grid.put(x, 11, "\u2569", grid.text_color)
	grid.put(SONGS_X + 1, 4, "SONGS", grid.bright_color)
	grid.put(ORDERS_X + 1, 4, "ORDERS", grid.bright_color)


func _paint_songs(grid: TextGrid) -> void:
	var first := clampi(_cursor - LIST_ROWS / 2, 0, maxi(_songs.size() - LIST_ROWS, 0))
	for row: int in mini(LIST_ROWS, _songs.size() - first):
		var i := first + row
		var on := i == _cursor
		var mark := "\u266a" if _songs[i] == _playing and is_playing() else " "
		var text := (mark + _names[i]).rpad(ORDERS_X - 1 - SONGS_X)
		grid.put(SONGS_X, LIST_TOP + row, text, grid.bright_color if on else grid.text_color, grid.bar_color if on else grid.background)


func _paint_position(grid: TextGrid, module: TrackerModule, index: int, seconds: float, playing: bool) -> void:
	var order := module.played_order[index]
	var pattern := module.orders[order]
	var text := "Order %03d/%03d  Pattern %03d  Row %03d/%03d  Speed %02d  BPM %03d" % [order, module.orders.size(), pattern, module.played_row[index], module.pattern_rows[pattern], module.played_speed[index], module.played_tempo[index]]
	grid.put(1, 2, text, grid.text_color)
	var time := "%s / %s" % [_clock_text(seconds), _clock_text(module.length)]
	grid.put(grid.columns - 1 - time.length(), 2, time, grid.bright_color if playing else grid.text_color)


func _paint_orders(grid: TextGrid, module: TrackerModule, index: int) -> void:
	var current := module.played_order[index]
	var first := clampi(current - LIST_ROWS / 2, 0, maxi(module.orders.size() - LIST_ROWS, 0))
	for row: int in mini(LIST_ROWS, module.orders.size() - first):
		var order := first + row
		var on := order == current
		var text := (" %03d: %03d" % [order, module.orders[order]]).rpad(INSTRUMENTS_X - 1 - ORDERS_X)
		grid.put(ORDERS_X, LIST_TOP + row, text, grid.bright_color if on else grid.text_color, grid.dim_color if on else grid.background)


# Two columns of instrument names; those that the playing row strikes show bright.
func _paint_instruments(grid: TextGrid, module: TrackerModule, index: int) -> void:
	grid.put(INSTRUMENTS_X + 1, 4, "SAMPLES" if module.format.contains("MOD") else "INSTRUMENTS", grid.bright_color)
	var struck := {}
	if index >= 0:
		for channel: int in module.channels:
			var cell := module.cell(module.orders[module.played_order[index]], module.played_row[index], channel)
			struck[cell[TrackerModule.Field.INSTRUMENT]] = true
	var width := (grid.columns - 1 - INSTRUMENTS_X) / 2
	for slot: int in LIST_ROWS * 2:
		var i := _first_instrument + slot
		if i >= module.instruments.size():
			break
		var x := INSTRUMENTS_X + (slot / LIST_ROWS) * width
		var name := module.instruments[i]
		var color := grid.bright_color if struck.has(i + 1) else (grid.text_color if name != "" else grid.dim_color)
		grid.put(x, LIST_TOP + slot % LIST_ROWS, ("%02d %s" % [i + 1, name]).left(width - 1), color)


# The playing pattern, its playing row in the middle in the bar colour, and a VU bar per channel.
func _paint_pattern(grid: TextGrid, module: TrackerModule, index: int, seconds: float, playing: bool) -> void:
	var pattern := module.orders[module.played_order[index]]
	var current := module.played_row[index]
	var channels := range(_first_channel, mini(_first_channel + VISIBLE_CHANNELS, module.channels))
	for i: int in channels.size():
		var x := 4 + i * CHANNEL_WIDTH
		grid.put(x, CHANNEL_HEADER, "\u2502Channel %d" % (channels[i] + 1), grid.bright_color)
		var level := _vu(module, index, seconds, channels[i]) if playing else 0.0
		grid.put(x, VU_ROW, "\u2502", grid.text_color)
		for cell: int in roundi(level * (CHANNEL_WIDTH - 1)):
			var color := grid.bar_color if cell >= CHANNEL_WIDTH - 3 else (grid.bright_color if cell >= CHANNEL_WIDTH - 6 else grid.text_color)
			grid.put(x + 1 + cell, VU_ROW, "\u2588", color)
	if _first_channel > 0:
		grid.put(1, CHANNEL_HEADER, "\u25c4", grid.bright_color)
	if _first_channel + VISIBLE_CHANNELS < module.channels:
		grid.put(grid.columns - 2, CHANNEL_HEADER, "\u25ba", grid.bright_color)
	var middle := PATTERN_ROWS / 2
	for line: int in PATTERN_ROWS:
		var row := current - middle + line
		if row < 0 or row >= module.pattern_rows[pattern]:
			continue
		var y := PATTERN_TOP + line
		var on := line == middle
		var back := grid.bar_color if on else grid.background
		if on:
			grid.put(1, y, " ".repeat(grid.columns - 2), grid.bright_color, back)
		grid.put(1, y, "%03d" % row, grid.bright_color if on or row % 4 == 0 else grid.dim_color, back)
		for i: int in channels.size():
			var x := 4 + i * CHANNEL_WIDTH
			var cell := module.cell(pattern, row, channels[i])
			grid.put(x, y, "\u2502", grid.text_color if not on else grid.bright_color, back)
			_put_field(grid, x + 1, y, TrackerModule.note_text(cell[TrackerModule.Field.NOTE]), cell[TrackerModule.Field.NOTE] == TrackerModule.EMPTY, grid.bright_color, on, back)
			var instrument := cell[TrackerModule.Field.INSTRUMENT]
			_put_field(grid, x + 5, y, "%02d" % instrument if instrument != TrackerModule.EMPTY else "..", instrument == TrackerModule.EMPTY, grid.text_color, on, back)
			var volume := cell[TrackerModule.Field.VOLUME]
			_put_field(grid, x + 8, y, "%02d" % volume if volume != TrackerModule.EMPTY else "..", volume == TrackerModule.EMPTY, grid.text_color, on, back)
			var effect := cell[TrackerModule.Field.EFFECT]
			var effect_text := "%s%02X" % [EFFECT_DIGITS[effect], cell[TrackerModule.Field.PARAM]] if effect != TrackerModule.EMPTY else "..."
			_put_field(grid, x + 11, y, effect_text, effect == TrackerModule.EMPTY, grid.text_color, on, back)


func _put_field(grid: TextGrid, x: int, y: int, text: String, empty: bool, color: Color, on: bool, back: Color) -> void:
	grid.put(x, y, text, grid.bright_color if on else (grid.dim_color if empty else color), back)


# How high a channel's VU bar is, 0 to 1: the volume of its last note, fallen since it struck.
func _vu(module: TrackerModule, index: int, seconds: float, channel: int) -> float:
	for i: int in range(index, maxi(index - 64, -1), -1):
		var cell := module.cell(module.orders[module.played_order[i]], module.played_row[i], channel)
		var note := cell[TrackerModule.Field.NOTE]
		if note == TrackerModule.KEY_OFF:
			return 0.0
		if note == TrackerModule.EMPTY:
			continue
		var volume := 64
		var instrument := cell[TrackerModule.Field.INSTRUMENT]
		if cell[TrackerModule.Field.VOLUME] != TrackerModule.EMPTY:
			volume = cell[TrackerModule.Field.VOLUME]
		elif cell[TrackerModule.Field.EFFECT] == 0xC:
			volume = cell[TrackerModule.Field.PARAM]
		elif instrument >= 1 and instrument <= module.instrument_volumes.size():
			volume = module.instrument_volumes[instrument - 1]
		return clampf(volume / 64.0, 0.0, 1.0) * exp(-(seconds - module.played_at[i]) * vu_decay)
	return 0.0


static func _clock_text(seconds: float) -> String:
	return "%02d:%02d" % [floori(seconds / 60.0), floori(seconds) % 60]
