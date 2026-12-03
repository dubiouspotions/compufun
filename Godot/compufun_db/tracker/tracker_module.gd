class_name TrackerModule
extends RefCounted
## A tracker module as CompuTrack shows it: its patterns, order list and instrument names, which a
## reader of its format fills (ModReader, XmReader), and the time at which each row plays, which
## [method time_rows] works out the way libopenmpt plays it. Open one with [method open].

## A cell field that holds nothing.
const EMPTY: int = -1
## The note that stops a channel's sound: XM's key off.
const KEY_OFF: int = 97
## The values of a cell, in the order that [member patterns] holds them.
enum Field { NOTE, INSTRUMENT, VOLUME, EFFECT, PARAM }
const FIELDS: int = 5
## The reader of each format, by file extension. A reader has
## [code]static func read(data: PackedByteArray, into: TrackerModule) -> String[/code], which fills
## the module and returns "", or returns why it can't.
const READERS: Dictionary[String, Script] = {"mod": preload("res://compufun_db/tracker/mod_reader.gd"), "xm": preload("res://compufun_db/tracker/xm_reader.gd")}
## The sample rate of the OGGs that tools/render_modules.sh renders. libopenmpt plays each tick as
## a whole number of samples at it, rounded down, so a row's time depends on it.
const RENDER_RATE: int = 44100
## The most rows that [method time_rows] plays before it gives up on a song that never ends.
const MAX_ROWS: int = 100000
const NOTE_NAMES: Array[String] = ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"]

var title: String = ""
## The format's name as the screen shows it, such as "ProTracker MOD".
var format: String = ""
var channels: int = 0
## The names of the instruments (a MOD's samples); instrument 1 is index 0.
var instruments: PackedStringArray = []
## The volume, 0 to 64, that a note of each instrument starts at; indexed as [member instruments].
var instrument_volumes: PackedInt32Array = []
## The pattern that each position of the song plays.
var orders: PackedInt32Array = []
## Ticks per row and beats per minute at the start of the song.
var speed: int = 6
var tempo: int = 125
## Each pattern's cells, row by row and channel by channel, [constant FIELDS] values each (Field).
## NOTE: 1 is C-0, up to 96, B-7; KEY_OFF. INSTRUMENT: from 1. VOLUME: 0 to 64. EFFECT: 0 to 35,
## shown as 0-9 and A-Z. Any of them can be EMPTY.
var patterns: Array[PackedInt32Array] = []
## The number of rows of each pattern.
var pattern_rows: PackedInt32Array = []

## The rows in the order that they play, until the song ends or loops: the position in the order
## list, the row, the second it starts at, and the speed and tempo that it plays at.
var played_order: PackedInt32Array = []
var played_row: PackedInt32Array = []
var played_at: PackedFloat64Array = []
var played_speed: PackedInt32Array = []
var played_tempo: PackedInt32Array = []
## The seconds that the song plays: the end of its last row.
var length: float = 0.0


## The module in the file at [param path], read and timed; null, with an error that names the file,
## when it can't be read.
static func open(path: String) -> TrackerModule:
	var reader: Script = READERS.get(path.get_extension().to_lower())
	if reader == null:
		push_error("CompuTrack: %s is not a module that CompuTrack reads (%s)" % [path, ", ".join(READERS.keys())])
		return null
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty():
		push_error("CompuTrack: can't read %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return null
	var module := TrackerModule.new()
	var error: String = reader.call(&"read", data, module)
	if error != "":
		push_error("CompuTrack: can't read %s: %s" % [path, error])
		return null
	module.time_rows()
	return module


## The cell at [param row] and [param channel] of pattern [param pattern]: FIELDS values (Field).
func cell(pattern: int, row: int, channel: int) -> PackedInt32Array:
	var at := (row * channels + channel) * FIELDS
	return patterns[pattern].slice(at, at + FIELDS)


## The index in the played_* arrays of the row that plays at [param seconds] into the song.
func played_index(seconds: float) -> int:
	return clampi(played_at.bsearch(seconds, false) - 1, 0, maxi(played_at.size() - 1, 0))


## How [param note] shows: "C#4", "===" for KEY_OFF, "..." for EMPTY.
static func note_text(note: int) -> String:
	if note == EMPTY:
		return "..."
	if note == KEY_OFF:
		return "==="
	@warning_ignore("integer_division")
	return NOTE_NAMES[(note - 1) % 12] + str((note - 1) / 12)


## Fills the played_* arrays and [member length]: plays the order list row by row, with the effects
## that move it (Fxx speed and tempo, Bxx position jump, Dxx pattern break, E6x pattern loop, EEx
## pattern delay), until a row plays a second time outside a pattern loop or the order list ends.
func time_rows() -> void:
	played_order.clear()
	played_row.clear()
	played_at.clear()
	played_speed.clear()
	played_tempo.clear()
	var ticks := speed
	var bpm := tempo
	var seconds := 0.0
	var order := 0
	var row := 0
	var visited := {}
	var loop_start := PackedInt32Array()
	loop_start.resize(channels)
	var loop_count := PackedInt32Array()
	loop_count.resize(channels)
	while order < orders.size() and played_at.size() < MAX_ROWS:
		var pattern := orders[order]
		if row >= pattern_rows[pattern]:
			row = 0
		var key := order * 65536 + row
		if visited.has(key) and not _looping(loop_count):
			break
		visited[key] = true
		var jump := -1
		var break_row := -1
		var delay := 0
		var loop_to := -1
		for channel: int in channels:
			var at := (row * channels + channel) * FIELDS
			var effect := patterns[pattern][at + Field.EFFECT]
			var param := maxi(patterns[pattern][at + Field.PARAM], 0)
			match effect:
				0xB:
					jump = param
				0xD:
					break_row = (param >> 4) * 10 + (param & 0xF)
				0xF:
					if param >= 0x20:
						bpm = param
					elif param > 0:
						ticks = param
				0xE:
					var x := param & 0xF
					match param >> 4:
						0x6:
							if x == 0:
								loop_start[channel] = row
							elif loop_count[channel] == 0:
								loop_count[channel] = x
								loop_to = loop_start[channel]
							else:
								loop_count[channel] -= 1
								if loop_count[channel] > 0:
									loop_to = loop_start[channel]
						0xE:
							if delay == 0:
								delay = x
		played_order.append(order)
		played_row.append(row)
		played_at.append(seconds)
		played_speed.append(ticks)
		played_tempo.append(bpm)
		seconds += ticks * (1 + delay) * tick_seconds(bpm)
		if loop_to >= 0:
			row = loop_to
		elif jump >= 0 or break_row >= 0:
			order = jump if jump >= 0 else order + 1
			row = maxi(break_row, 0)
			loop_start.fill(0)
		else:
			row += 1
			if row >= pattern_rows[pattern]:
				row = 0
				order += 1
				loop_start.fill(0)
	if played_at.size() >= MAX_ROWS:
		push_error("CompuTrack: '%s' plays more than %d rows; timed only those" % [title, MAX_ROWS])
	length = seconds


## The seconds of one tick at [param bpm] beats per minute, as libopenmpt renders it: 2.5 / bpm,
## rounded down to whole samples at RENDER_RATE.
static func tick_seconds(bpm: int) -> float:
	@warning_ignore("integer_division")
	return float(RENDER_RATE * 5 / (bpm * 2)) / RENDER_RATE


# True while a pattern loop repeats rows: they play again without ending the song.
static func _looping(loop_count: PackedInt32Array) -> bool:
	return Array(loop_count).any(func(count: int) -> bool: return count > 0)


## The text of [param length] bytes from [param from] in [param data], up to the first NUL, with
## anything but printable ASCII as spaces and the ends trimmed.
static func text(data: PackedByteArray, from: int, length: int) -> String:
	var out := ""
	for i: int in length:
		var byte := data[from + i]
		if byte == 0:
			break
		out += char(byte) if byte >= 32 and byte < 127 else " "
	return out.strip_edges()
