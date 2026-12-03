extends RefCounted
## Reads a 4-channel ProTracker MOD (M.K. and its kin) into a TrackerModule: 31 samples, 128 orders,
## 64-row patterns of 4-byte cells with a period instead of a note.

const SIGNATURES: PackedStringArray = ["M.K.", "M!K!", "FLT4", "4CHN"]
const HEADER: int = 1084
const ROWS: int = 64
const CHANNELS: int = 4
## ProTracker's periods at finetune 0, C-1 to B-3; a cell's period is the nearest of them.
const PERIODS: PackedInt32Array = [
	856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
	428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
	214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113]


## Fills [param into] from [param data]; returns "", or why it can't.
static func read(data: PackedByteArray, into: TrackerModule) -> String:
	if data.size() < HEADER:
		return "%d bytes is too short for a MOD's header" % data.size()
	var signature := data.slice(1080, 1084).get_string_from_ascii()
	if signature not in SIGNATURES:
		return "not a 4-channel ProTracker MOD (signature '%s')" % signature
	into.format = "ProTracker MOD"
	into.title = TrackerModule.text(data, 0, 20)
	into.channels = CHANNELS
	into.speed = 6
	into.tempo = 125
	for i: int in 31:
		var at := 20 + i * 30
		into.instruments.append(TrackerModule.text(data, at, 22))
		into.instrument_volumes.append(mini(data[at + 25], 64))
	var song_length := data[950]
	if song_length < 1 or song_length > 128:
		return "its song length is %d, not 1 to 128" % song_length
	var pattern_count := 0
	for i: int in 128:
		pattern_count = maxi(pattern_count, data[952 + i] + 1)
	into.orders = _orders(data, song_length)
	var cells := ROWS * CHANNELS
	if data.size() < HEADER + pattern_count * cells * 4:
		return "it has %d patterns, but %d bytes end before them" % [pattern_count, data.size()]
	for p: int in pattern_count:
		var pattern := PackedInt32Array()
		pattern.resize(cells * TrackerModule.FIELDS)
		for c: int in cells:
			var at := HEADER + (p * cells + c) * 4
			var period := ((data[at] & 0x0F) << 8) | data[at + 1]
			var instrument := (data[at] & 0xF0) | (data[at + 2] >> 4)
			var effect := data[at + 2] & 0x0F
			var param := data[at + 3]
			var out := c * TrackerModule.FIELDS
			pattern[out + TrackerModule.Field.NOTE] = _note(period)
			pattern[out + TrackerModule.Field.INSTRUMENT] = instrument if instrument > 0 else TrackerModule.EMPTY
			pattern[out + TrackerModule.Field.VOLUME] = TrackerModule.EMPTY
			var empty := effect == 0 and param == 0
			pattern[out + TrackerModule.Field.EFFECT] = TrackerModule.EMPTY if empty else effect
			pattern[out + TrackerModule.Field.PARAM] = TrackerModule.EMPTY if empty else param
		into.patterns.append(pattern)
		into.pattern_rows.append(ROWS)
	return ""


static func _orders(data: PackedByteArray, song_length: int) -> PackedInt32Array:
	var orders := PackedInt32Array()
	for i: int in song_length:
		orders.append(data[952 + i])
	return orders


# The note of [param period], ProTracker's C-1 shown as "C-1"; EMPTY for none.
static func _note(period: int) -> int:
	if period == 0:
		return TrackerModule.EMPTY
	var best := 0
	for i: int in PERIODS.size():
		if absi(PERIODS[i] - period) < absi(PERIODS[best] - period):
			best = i
	return best + 13
