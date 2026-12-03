extends "res://tests/test.gd"
## CompuTrack's modules: the MOD and XM readers on bytes built here, the row timing of speed, tempo,
## pattern break, position jump, pattern loop and pattern delay, and every song's row times against
## the length of its OGG, which openmpt123 rendered (tools/render_modules.sh).

const SONG_FOLDERS: Array[String] = ["res://compufun_db/tracker/songs/", "res://tests/songs/"]
const MOD_READER := preload("res://compufun_db/tracker/mod_reader.gd")
const XM_READER := preload("res://compufun_db/tracker/xm_reader.gd")
const F := TrackerModule.Field
## The seconds that openmpt123 renders past a song's end.
const RENDER_TAIL: float = 0.1


func run() -> void:
	_mod()
	_xm()
	_timing()
	_songs()


func _mod() -> void:
	var data := PackedByteArray()
	data.resize(1084 + 2 * 1024)
	_ascii(data, 0, "tiny tune")
	_ascii(data, 20, "kick")
	data[20 + 25] = 48  # sample 1's volume
	_ascii(data, 50, "bass")
	data[950] = 3  # song length
	data[952] = 0
	data[953] = 1
	data[954] = 0
	_ascii(data, 1080, "M.K.")
	# Pattern 1, row 2, channel 3: sample 18 (0x12) at period 428 (C-2), effect C, param 0x20.
	var at := 1084 + 1024 + (2 * 4 + 2) * 4
	data[at] = 0x10 | (428 >> 8)
	data[at + 1] = 428 & 0xFF
	data[at + 2] = 0x20 | 0xC
	data[at + 3] = 0x20
	var module := TrackerModule.new()
	check("a MOD reads", MOD_READER.read(data, module), "")
	check("its title, samples and orders", [module.title, module.instruments.slice(0, 3), module.instrument_volumes[0], module.orders, module.patterns.size()], ["tiny tune", PackedStringArray(["kick", "bass", ""]), 48, PackedInt32Array([0, 1, 0]), 2])
	var cell := module.cell(1, 2, 2)
	check("a cell: C-2, sample 18, C20", [TrackerModule.note_text(cell[F.NOTE]), cell[F.INSTRUMENT], cell[F.VOLUME], cell[F.EFFECT], cell[F.PARAM]], ["C-2", 18, TrackerModule.EMPTY, 0xC, 0x20])
	check("an empty cell", module.cell(0, 0, 0), PackedInt32Array([-1, -1, -1, -1, -1]))
	_ascii(data, 1080, "8CHN")
	check("an 8-channel MOD is refused", MOD_READER.read(data, TrackerModule.new()).contains("8CHN"), true)


func _xm() -> void:
	var data := PackedByteArray()
	data.append_array("Extended Module: ".to_ascii_buffer())
	data.append_array(_padded("tiny xm", 20))
	data.append(0x1A)
	data.append_array(_padded("CompuTrack 1.0", 20))
	data.append_array(_le([0x0104], 2))
	data.append_array(_le([276], 4))
	data.append_array(_le([2, 0, 2, 1, 2, 1, 3, 140], 2))  # orders, restart, channels, patterns, instruments, flags, speed, BPM
	var orders := PackedByteArray([0, 0])
	orders.resize(256)
	data.append_array(orders)
	# One pattern of 2 rows: row 0 a full unpacked cell and a packed note-off; row 1 two empty cells.
	var packed := PackedByteArray([49, 2, 0x10 + 40, 0xF, 0x7D, 0x81, 97, 0x80, 0x80])
	data.append_array(_le([9], 4))
	data.append(0)
	data.append_array(_le([2, packed.size()], 2))
	data.append_array(packed)
	for name: String in ["lead", "noise"]:  # without samples, an instrument's header ends after its sample count
		data.append_array(_le([29], 4))
		data.append_array(_padded(name, 22))
		data.append(0)
		data.append_array(_le([0], 2))
	var module := TrackerModule.new()
	check("an XM reads", XM_READER.read(data, module), "")
	check("its header", [module.title, module.channels, module.speed, module.tempo, module.orders, module.pattern_rows, module.instruments], ["tiny xm", 2, 3, 140, PackedInt32Array([0, 0]), PackedInt32Array([2]), PackedStringArray(["lead", "noise"])])
	var cell := module.cell(0, 0, 0)
	check("an unpacked cell: C-4, instrument 2, volume 40, F7D", [TrackerModule.note_text(cell[F.NOTE]), cell[F.INSTRUMENT], cell[F.VOLUME], cell[F.EFFECT], cell[F.PARAM]], ["C-4", 2, 40, 0xF, 0x7D])
	check("a packed key off", TrackerModule.note_text(module.cell(0, 0, 1)[F.NOTE]), "===")
	check("an empty packed cell", module.cell(0, 1, 1), PackedInt32Array([-1, -1, -1, -1, -1]))
	check("a cut-off XM is refused", XM_READER.read(data.slice(0, data.size() - 40), TrackerModule.new()) != "", true)


func _timing() -> void:
	# Speed 6 at 125 BPM: a row is 0.12 s.
	var module := _module([16, 16], [0, 1])
	module.time_rows()
	check("rows at speed 6, 125 BPM", [module.played_at.size(), _ms(module.played_at[1]), _ms(module.length)], [32, 120, 3840])
	_effect(module, 0, 4, 0xF, 3)
	_effect(module, 0, 8, 0xF, 150)
	module.time_rows()
	check("F03 from row 4, F96 (150 BPM) from row 8", [_ms(module.played_at[5] - module.played_at[4]), _ms(module.played_at[9] - module.played_at[8])], [60, 50])
	check("libopenmpt's ticks are whole samples: 2.5 / 137 s rounds down to 804 samples", TrackerModule.tick_seconds(137), 804.0 / 44100.0)

	module = _module([16, 16], [0, 1])
	_effect(module, 0, 3, 0xD, 0x12)  # break to row 12 of the next order
	module.time_rows()
	check("D12 breaks to row 12 of the next order", [module.played_order[4], module.played_row[4], module.played_at.size()], [1, 12, 8])

	module = _module([16, 16], [0, 1, 0])
	_effect(module, 1, 5, 0xB, 0)  # back to the first order: the song ends
	module.time_rows()
	check("B00 back to the start ends the song", [module.played_at.size(), _ms(module.length)], [22, 2640])
	_effect(module, 1, 5, 0xB, 2)
	_effect(module, 1, 5, 0xD, 0x04, 1)
	module.time_rows()
	check("B02 with D04 jumps to the third order's row 4", [module.played_order[22], module.played_row[22]], [2, 4])

	module = _module([16], [0])
	_effect(module, 0, 2, 0xE, 0x60)
	_effect(module, 0, 5, 0xE, 0x62)  # rows 2 to 5 play three times
	_effect(module, 0, 9, 0xE, 0xE3)  # row 9 lasts four rows
	module.time_rows()
	check("E62 loops twice, EE3 delays", [module.played_at.size(), Array(module.played_row.slice(0, 11)), _ms(module.length)], [24, [0, 1, 2, 3, 4, 5, 2, 3, 4, 5, 2], 27 * 120])
	check("the row at a second", [module.played_index(0.0), module.played_index(0.119), module.played_index(0.12), module.played_index(999.0)], [0, 0, 1, 23])


func _songs() -> void:
	var count := 0
	for folder: String in SONG_FOLDERS:
		for path: String in CompuTrack.songs_in(folder):
			var module := TrackerModule.open(path)
			var ogg := load(CompuTrack.audio_path(path)) as AudioStream
			check("%s reads, and its OGG loads" % path, [module != null, ogg != null], [true, true])
			if module != null and ogg != null:  # openmpt123 renders RENDER_TAIL past the end
				check("%s: the rows end where the OGG does (ms)" % path, absf(module.length + RENDER_TAIL - ogg.get_length()) < 0.01, true)
				if absf(module.length + RENDER_TAIL - ogg.get_length()) >= 0.01:
					print("%s: rows %.3f s, OGG %.3f s" % [path, module.length, ogg.get_length()])
			count += 1
	check("the songs and the test songs", count >= 2, true)


# A module of empty patterns with [param rows] rows each, playing [param orders], 4 channels.
func _module(rows: Array[int], orders: Array[int]) -> TrackerModule:
	var module := TrackerModule.new()
	module.channels = 4
	for count: int in rows:
		var pattern := PackedInt32Array()
		pattern.resize(count * 4 * TrackerModule.FIELDS)
		pattern.fill(TrackerModule.EMPTY)
		module.patterns.append(pattern)
		module.pattern_rows.append(count)
	module.orders = PackedInt32Array(orders)
	return module


func _ms(seconds: float) -> int:
	return roundi(seconds * 1000.0)


func _effect(module: TrackerModule, pattern: int, row: int, effect: int, param: int, channel: int = 0) -> void:
	var at := (row * module.channels + channel) * TrackerModule.FIELDS
	module.patterns[pattern][at + F.EFFECT] = effect
	module.patterns[pattern][at + F.PARAM] = param


func _ascii(data: PackedByteArray, at: int, text: String) -> void:
	for i: int in text.length():
		data[at + i] = text.unicode_at(i)


func _padded(text: String, size: int) -> PackedByteArray:
	var bytes := text.to_ascii_buffer()
	bytes.resize(size)
	return bytes


func _le(values: Array, size: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	for value: int in values:
		for i: int in size:
			bytes.append((value >> (8 * i)) & 0xFF)
	return bytes
