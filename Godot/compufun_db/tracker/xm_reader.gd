extends RefCounted
## Reads a FastTracker 2 XM (version 1.04) into a TrackerModule: its header, its packed patterns,
## and its instruments' names and their first sample's volume.

const ID: String = "Extended Module: "


## Fills [param into] from [param data]; returns "", or why it can't.
static func read(data: PackedByteArray, into: TrackerModule) -> String:
	if data.size() < 80 or data.slice(0, 17).get_string_from_ascii() != ID:
		return "not an XM: it doesn't start with '%s'" % ID
	into.format = "FastTracker 2 XM"
	into.title = TrackerModule.text(data, 17, 20)
	var song_length := data.decode_u16(64)
	into.channels = data.decode_u16(68)
	var pattern_count := data.decode_u16(70)
	var instrument_count := data.decode_u16(72)
	into.speed = data.decode_u16(76) if data.decode_u16(76) > 0 else 6  # some XMs say 0 and set it on their first row
	into.tempo = data.decode_u16(78)
	if into.channels < 1 or into.channels > 64 or song_length > 256 or into.tempo < 32:
		return "its header says %d channels, %d orders, speed %d, tempo %d" % [into.channels, song_length, into.speed, into.tempo]
	for i: int in song_length:
		into.orders.append(data[80 + i])
	var at := 60 + data.decode_u32(60)
	for p: int in pattern_count:
		if at + 9 > data.size():
			return "pattern %d starts past the end, at byte %d" % [p, at]
		var rows := data.decode_u16(at + 5)
		var packed_size := data.decode_u16(at + 7)
		at += data.decode_u32(at)
		if rows < 1 or rows > 256 or at + packed_size > data.size():
			return "pattern %d has %d rows and %d bytes from byte %d" % [p, rows, packed_size, at]
		var pattern := _unpack(data.slice(at, at + packed_size), rows, into.channels)
		if pattern.is_empty():
			return "pattern %d's cells don't fill its %d rows" % [p, rows]
		into.patterns.append(pattern)
		into.pattern_rows.append(rows)
		at += packed_size
	for order: int in into.orders:
		if order >= pattern_count:
			return "its order list plays pattern %d, but it has %d" % [order, pattern_count]
	for i: int in instrument_count:
		if at + 29 > data.size():
			return "instrument %d starts past the end, at byte %d" % [i + 1, at]
		var size := data.decode_u32(at)
		var samples := data.decode_u16(at + 27)
		into.instruments.append(TrackerModule.text(data, at + 4, 22))
		var next := at + size
		var volume := 64
		if samples > 0:
			var header_size := data.decode_u32(at + 29)
			var sample_bytes := 0
			for s: int in samples:
				var sample := next + s * header_size
				if sample + 13 > data.size():
					return "instrument %d's sample %d starts past the end" % [i + 1, s + 1]
				sample_bytes += data.decode_u32(sample)
				if s == 0:
					volume = mini(data[sample + 12], 64)
			next += samples * header_size + sample_bytes
		into.instrument_volumes.append(volume)
		at = next
	return ""


# The cells of a pattern from its packed bytes: a byte with the high bit says which of note,
# instrument, volume, effect and param follow; any other byte is a note with all four after it.
# Empty when the bytes run out before [param rows] rows.
static func _unpack(packed: PackedByteArray, rows: int, channels: int) -> PackedInt32Array:
	var cells := PackedInt32Array()
	cells.resize(rows * channels * TrackerModule.FIELDS)
	var i := 0
	for c: int in rows * channels:
		var values := [0, 0, 0, 0, 0]
		if not packed.is_empty():
			if i >= packed.size():
				return PackedInt32Array()
			var first := packed[i]
			var flags := first & 0x1F if first & 0x80 else 0x1F
			if first & 0x80:
				i += 1
			for field: int in 5:
				if flags & (1 << field):
					if i >= packed.size():
						return PackedInt32Array()
					values[field] = packed[i]
					i += 1
		var out := c * TrackerModule.FIELDS
		var note: int = values[0]
		var volume: int = values[2]
		var empty_effect: bool = values[3] == 0 and values[4] == 0
		cells[out + TrackerModule.Field.NOTE] = TrackerModule.EMPTY if note == 0 or note > TrackerModule.KEY_OFF else note
		cells[out + TrackerModule.Field.INSTRUMENT] = values[1] if values[1] > 0 else TrackerModule.EMPTY
		cells[out + TrackerModule.Field.VOLUME] = volume - 0x10 if volume >= 0x10 and volume <= 0x50 else TrackerModule.EMPTY
		cells[out + TrackerModule.Field.EFFECT] = TrackerModule.EMPTY if empty_effect else values[3]
		cells[out + TrackerModule.Field.PARAM] = TrackerModule.EMPTY if empty_effect else values[4]
	return cells
