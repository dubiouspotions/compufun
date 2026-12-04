class_name StoryFormat
extends RefCounted
## Reads and writes the story files: a day (.day), an errand (.errand), a problem (.problem) and a
## customer's call-outs (.callouts). The format is in
## docs/dialogue.md. Writing a parsed file gives the same text when the file is in the written
## layout, so the Story Lab can edit the text and the graph of one file.

## The result of a parse: the resource, and one "path:line: what" per problem. The resource holds
## what parsed; a file with errors must not play.
class Parsed:
	extends RefCounted
	var value: Resource
	var errors: PackedStringArray = []

const TRIGGERS: Dictionary[String, Conversation.Trigger] = {
	"drop-off": Conversation.Trigger.ARRIVE,
	"pick-up": Conversation.Trigger.PICKUP,
	"phone": Conversation.Trigger.PHONE,
	"event": Conversation.Trigger.EVENT,
	"skip": Conversation.Trigger.SKIP,
}
const BRINGS: Dictionary[String, Errand.Brings] = {
	"leaves": Errand.Brings.LEAVES,
	"none": Errand.Brings.NOTHING,
	"shows": Errand.Brings.SHOWS,
}
## The values of an errand's "comes:", to [member Errand.before_opening].
const COMES: Dictionary[String, bool] = {
	"after opening": false,
	"before opening": true,
}
const CUSTOMERS_DIR: String = "res://customers/"
const PROBLEMS_DIR: String = "res://problems/"
## The problem files: the text of each problem in PROBLEMS_DIR.
const PROBLEM_FILES_DIR: String = "res://story/problems/"
const EFFECTS_DIR: String = "res://voices/effects/"
const _DEFAULT_FIRST_WAIT: Vector2 = Vector2(5.0, 8.0)
const _DEFAULT_GAP: Vector2 = Vector2(20.0, 40.0)
const _DEFAULT_IDLE_WAIT: float = 4.0

static var _mood_change: RegEx

## What a line of a conversation is, by how it starts after its indent (docs/dialogue.md): a
## customer line, a "-" or "+" choice, "set", "if" or "else".
enum LineKind { SAID, CHOICE, SET, IF, ELSE }


## The errand in [param text], read from [param path], whose file name gives its errand code. Its
## problem is the one in [param problems] by id, else the cached res://problems/<id>.tres, else a
## Problem made in memory from story/problems/<id>.problem.
static func parse_errand(text: String, path: String, problems: Dictionary[StringName, Problem] = {}) -> Parsed:
	var reader := _Reader.new(text, path)
	reader._problems = problems
	return reader.errand()


## The customer line [param text], "(mood) words [tags]" without its indent, read from [param path]:
## a DialogueLine, and the errors as "path:1: what".
static func parse_line(text: String, path: String) -> Parsed:
	var reader := _Reader.new(text, path)
	var result := Parsed.new()
	result.value = reader._said({text = text.strip_edges(), line = 0})
	result.errors = reader._sorted_errors()
	return result


## Takes each "(mood)" inside [param line]'s [member DialogueLine.text] out into its
## [member DialogueLine.mood_changes], which it replaces, as a story file reads the words of a line: for an editor
## that sets a line's words as they are written ([method said_text]). Returns what is wrong, one
## "what" each, such as a mood without words after it; empty when the words read.
static func take_mood_changes(line: DialogueLine) -> PackedStringArray:
	var reader := _Reader.new("", "")
	line.mood_changes = {}
	reader._take_mood_changes(line, 0)
	var whats := PackedStringArray()
	for error: String in reader._sorted_errors():
		whats.append(error.trim_prefix(":1: "))
	return whats


## The kind of [param text], a line of a conversation without its indent.
static func line_kind(text: String) -> LineKind:
	if text.begins_with("- ") or text.begins_with("+ "):
		return LineKind.CHOICE
	if text.begins_with("set "):
		return LineKind.SET
	if text.begins_with("if "):
		return LineKind.IF
	if text == "else":
		return LineKind.ELSE
	return LineKind.SAID


## The problem file in [param text], read from [param path] (story/problems/<id>.problem): a Problem
## made in memory with the text only, [member Problem.short_name] the id from the file name and
## [member Resource.resource_path] [param path].
static func parse_problem(text: String, path: String) -> Parsed:
	return _Reader.new(text, path).problem()


## The call-outs in [param text], read from [param path] (story/callouts/<customer>.callouts, or
## everyone.callouts): a CallOuts whose name is the file name.
static func parse_call_outs(text: String, path: String) -> Parsed:
	return _Reader.new(text, path).call_outs()


## Reads the symptoms' search keywords in [param text] (story/symptoms.keywords: one
## "Symptom: word, word" per line; blank lines are skipped) into [param into], symptom to keywords.
## Returns the errors, which name [param path] and the line.
static func parse_keywords(text: String, path: String, into: Dictionary[String, PackedStringArray]) -> PackedStringArray:
	var errors := PackedStringArray()
	var lines := text.split("\n")
	for i: int in lines.size():
		var line := lines[i].strip_edges()
		if line == "":
			continue
		var colon := line.find(":")
		var symptom := line.substr(0, colon).strip_edges() if colon > 0 else ""
		if symptom == "":
			errors.append("%s:%d: not 'Symptom: word, word': %s" % [path, i + 1, line])
		elif into.has(symptom):
			errors.append("%s:%d: '%s' has keywords on an earlier line too" % [path, i + 1, symptom])
		else:
			into[symptom] = PackedStringArray(Array(line.substr(colon + 1).split(",")).map(func(word: String) -> String: return word.strip_edges()).filter(func(word: String) -> bool: return word != ""))
	return errors


## The day in [param text], read from [param path] (story/days/day_<n>.day).
static func parse_day(text: String, path: String) -> Parsed:
	return _Reader.new(text, path).day()


## The condition in [param text], as after [code]when:[/code], [code]if[/code] or [code][if ...][/code]
## ("flag, not flag, days 2-4"); errors name [param path] and line 1. Empty text gives a Condition
## that always holds.
static func parse_condition(text: String, path: String) -> Parsed:
	var reader := _Reader.new(text, path)
	var result := Parsed.new()
	result.value = reader._condition(text, 0)
	result.errors = reader._sorted_errors()
	return result


## The flags in [param text], as after [code]set[/code] ("a, b=2, c=0"): [member Parsed.value] is a
## Reply whose [member Reply.set_flags] holds them. Errors name [param path] and line 1.
static func parse_flags(text: String, path: String) -> Parsed:
	var reader := _Reader.new(text, path)
	var result := Parsed.new()
	var reply := Reply.new()
	reply.set_flags = reader._flags(text, 0)
	result.value = reply
	result.errors = reader._sorted_errors()
	return result


## The story file of [param errand].
static func write_errand(errand: Errand) -> String:
	var out := PackedStringArray()
	out.append("customer: " + _stem(errand.customer))
	if errand.problem != null:
		out.append("problem: " + _stem(errand.problem))
	if errand.brings != Errand.Brings.LEAVES:
		out.append("computer: " + BRINGS.find_key(errand.brings))
	if errand.before_opening:
		out.append("comes: " + COMES.find_key(true))
	if errand.daypart != CallOuts.DAYPARTS[0]:
		out.append("daypart: " + errand.daypart)
	if errand.when != null:
		out.append("when: " + write_condition(errand.when))
	_write_text_block(out, "brief", errand.brief)
	for c: Conversation in errand.conversations:
		out.append("")
		var head: String = "== " + TRIGGERS.find_key(c.trigger)
		if c.when != null:
			head += " [if %s]" % write_condition(c.when)
		if c.once:
			head += " [once]"
		if c.daypart != &"":
			head += " [daypart %s]" % c.daypart
		if c.effect != null:
			head += " [effect %s]" % _stem(c.effect)
		if c.follow:
			head += " [follow]"
		if c.dissolve:
			head += " [dissolve]"
		if c.leave_text != Conversation.new().leave_text:
			head += " [leave %s]" % c.leave_text
		if c.back_text != Conversation.new().back_text:
			head += " [back %s]" % c.back_text
		if c.works_on != null:
			head += " [on %s]" % _stem(c.works_on)
		if c.pop_up != null:
			head += " [pop-up %s%s]" % ["" if c.pop_up.mood == &"neutral" else "(%s) " % c.pop_up.mood, said_text(c.pop_up)]
		out.append(head)
		if c.brief != "":
			out.append("brief: " + c.brief)
		_write_block(out, c, 0)
	return "\n".join(out) + "\n"


## The words of [param line] as a story file writes them: its [member DialogueLine.text] with
## "(mood) " back where each of its [member DialogueLine.mood_changes] starts a part; without the
## leading mood and the tags. A line in one mood gives its text as it is.
static func said_text(line: DialogueLine) -> String:
	var text := line.text
	var starts := line.part_starts()
	for i: int in range(starts.size() - 1, 0, -1):
		text = text.insert(starts[i], "(%s) " % line.mood_changes[starts[i]])
	return text


## What starts a part of a customer line in another mood, inside the line: "(mood)" with a mood of
## [constant Person.MOODS], and the spaces after it. Group 1 is the mood.
static func mood_change() -> RegEx:
	if _mood_change == null:
		_mood_change = RegEx.create_from_string("\\((%s)\\)\\s*" % "|".join(PackedStringArray(Person.MOODS)))
	return _mood_change


## The problem file of [param problem]'s text.
static func write_problem(problem: Problem) -> String:
	var out := PackedStringArray()
	out.append("post-it: " + problem.perceived_issue)
	if problem.cause != "":
		out.append("cause: " + problem.cause)
	var no_shows: Dictionary[String, String] = {}
	_write_shown(out, "symptoms", problem.symptoms, no_shows)
	if not problem.checks.is_empty():
		var named := PackedStringArray()
		var shows: Dictionary[String, String] = {}
		for check: String in problem.checks:
			var line := ("yes: " if problem.check_yes.get(check, false) else "no: ") + check
			named.append(line)
			if problem.check_shows.has(check):
				shows[line] = problem.check_shows[check]
		_write_shown(out, "checks", named, shows)
	for key: String in ["hardware steps", "software steps"]:
		var steps: PackedStringArray = problem.hardware_steps if key == "hardware steps" else problem.software_steps
		if not steps.is_empty():
			out.append(key + ":")
			for step: String in steps:
				out.append("\t" + step)
	_write_text_block(out, "notes", problem.notes)
	return "\n".join(out) + "\n"


# A block of entries, each with its 'shows:' line under it when it has one; nothing when empty.
static func _write_shown(out: PackedStringArray, key: String, entries: PackedStringArray, shows: Dictionary[String, String]) -> void:
	if entries.is_empty():
		return
	out.append(key + ":")
	for entry: String in entries:
		out.append("\t" + entry)
		if shows.has(entry):
			out.append("\t\tshows: " + shows[entry])


## The story file of [param day].
static func write_day(day: Day) -> String:
	var out := PackedStringArray()
	out.append("weather: " + ("rain" if day.rain else "clear"))
	out.append("warp: " + _number(day.warp))
	if not day.set_flags.is_empty():
		out.append("on start: " + write_flags(day.set_flags))
	if not day.close_flags.is_empty():
		out.append("on close: " + write_flags(day.close_flags))
	if not day.close_signs.is_empty():
		out.append("close signs: " + ", ".join(PackedStringArray(day.close_signs)))
	if day.first_wait_seconds != _DEFAULT_FIRST_WAIT:
		out.append("first customer: " + _range(day.first_wait_seconds))
	if day.gap_seconds != _DEFAULT_GAP:
		out.append("between customers: " + _range(day.gap_seconds))
	if not is_equal_approx(day.idle_wait_seconds, _DEFAULT_IDLE_WAIT):
		out.append("empty counter wait: " + _number(day.idle_wait_seconds))
	_write_text_block(out, "notes", day.notes)
	return "\n".join(out) + "\n"


## [param when] as a story file writes it: needed flags, then "not" flags, then the days.
static func write_condition(when: Condition) -> String:
	var terms := PackedStringArray()
	for flag: StringName in when.need_flags:
		terms.append(flag)
	for flag: StringName in when.not_flags:
		terms.append("not " + flag)
	if when.from_day == when.to_day:
		terms.append("day %d" % when.from_day)
	elif when.from_day != 1 or when.to_day != 7:
		terms.append("days %d-%d" % [when.from_day, when.to_day])
	return ", ".join(terms)


## [param flags] as a story file writes them: "a, b=2, c=0".
static func write_flags(flags: Dictionary[StringName, int]) -> String:
	var terms := PackedStringArray()
	for flag: StringName in flags:
		terms.append(String(flag) if flags[flag] == 1 else "%s=%d" % [flag, flags[flag]])
	return ", ".join(terms)


static func _write_block(out: PackedStringArray, reply: Reply, depth: int) -> void:
	var tabs := "\t".repeat(depth)
	if not reply.set_flags.is_empty():
		out.append(tabs + "set " + write_flags(reply.set_flags))
	for line: DialogueLine in reply.lines:
		var said: String = "%s(%s) %s" % [tabs, line.mood, said_text(line)]
		if line.look != &"":
			said += " [look %s]" % line.look
		if line.voice_mood != &"" and (line.voice_mood != line.mood or not line.mood_changes.is_empty()):
			said += " [voice %s]" % line.voice_mood
		if line.effect != null:
			said += " [effect %s]" % _stem(line.effect)
		if line.leaving:
			said += " [leaving]"
		out.append(said)
	for choice: Choice in reply.choices:
		var said: String = "%s%s %s" % [tabs, "+" if choice.returns else "-", choice.text]
		if choice.when != null:
			said += " [if %s]" % write_condition(choice.when)
		if choice.ends:
			said += " [end]"
		out.append(said)
		if choice.replies.size() == 1 and choice.replies[0].when == null:
			_write_block(out, choice.replies[0], depth + 1)
			continue
		for answer: Reply in choice.replies:
			out.append(tabs + "\t" + ("if " + write_condition(answer.when) if answer.when != null else "else"))
			_write_block(out, answer, depth + 2)
	if reply.then != null:
		var starts_with_choice := reply.then.set_flags.is_empty() and reply.then.lines.is_empty()
		if starts_with_choice and not reply.choices.is_empty():
			out.append("")
		_write_block(out, reply.then, depth)


static func _write_text_block(out: PackedStringArray, key: String, text: String) -> void:
	if text == "":
		return
	out.append(key + ":")
	for line: String in text.split("\n"):
		out.append("\t" + line)


static func _stem(resource: Resource) -> String:
	return resource.resource_path.get_file().get_basename() if resource != null else ""


static func _number(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.001))


static func _range(seconds: Vector2) -> String:
	return "%s-%s" % [_number(seconds.x), _number(seconds.y)]


# One parse of one file: its lines, where it is, and the errors so far.
class _Reader:
	extends RefCounted

	var _path: String
	var _lines: PackedStringArray
	var _errors: PackedStringArray = []
	# The tokens of the conversation being read: {depth, kind, text, line, gap}; gap is an empty
	# line before it.
	var _tokens: Array[Dictionary] = []
	var _at: int = 0
	var _problems: Dictionary[StringName, Problem] = {}

	func _init(text: String, path: String) -> void:
		_path = path
		_lines = text.replace("\r\n", "\n").split("\n")

	func errand() -> Parsed:
		var result := Parsed.new()
		var parsed := Errand.new()
		result.value = parsed
		var stem := _path.get_file().get_basename()
		if RegEx.create_from_string("^[0-7][0-9][0-9][0-9]_[a-z0-9_]+$").search(stem) == null:
			_error(0, "the file name must be <errand code>_<name>, such as 0101_skater_bro, not '%s'" % stem)
		else:
			parsed.code = stem.substr(0, 4)
			parsed.file = _path
			if parsed.day_number() < 1 or parsed.day_number() > 7 or parsed.place() < 1:
				_error(0, "errand code %s: the day must be 01 to 07 and the place 01 or more" % parsed.code)
		var sections := _section_starts()
		var header_end: int = sections[0] if not sections.is_empty() else _lines.size()
		var fields := _read_fields(0, header_end, ["customer", "problem", "computer", "comes", "daypart", "when", "brief"])
		if not fields.has("customer"):
			_error(0, "no 'customer:'")
		else:
			parsed.customer = _load(CUSTOMERS_DIR, fields.customer, fields.customer_line, "customer") as Customer
		if fields.has("problem"):
			parsed.problem = _problem(fields.problem, fields.problem_line)
		if fields.has("computer"):
			if BRINGS.has(fields.computer):
				parsed.brings = BRINGS[fields.computer]
			else:
				_error(fields.computer_line, "computer: '%s' is not leaves, none or shows" % fields.computer)
		if fields.has("comes"):
			if not COMES.has(fields.comes):
				_error(fields.comes_line, "comes: '%s' is not after opening or before opening" % fields.comes)
			elif COMES[fields.comes] and parsed.code != "" and parsed.place() != 1:
				_error(fields.comes_line, "comes: before opening is only for the day's first errand (place 01), not %s" % parsed.code)
			else:
				parsed.before_opening = COMES[fields.comes]
		if fields.has("daypart"):
			if StringName(fields.daypart) in CallOuts.DAYPARTS:
				parsed.daypart = StringName(fields.daypart)
			else:
				_error(fields.daypart_line, "daypart: '%s' is not %s" % [fields.daypart, ", ".join(PackedStringArray(CallOuts.DAYPARTS))])
		if fields.has("when"):
			parsed.when = _condition(fields.when, fields.when_line)
		parsed.brief = fields.get("brief", "")
		var counts: Dictionary[String, int] = {}
		for i: int in sections.size():
			var end: int = sections[i + 1] if i + 1 < sections.size() else _lines.size()
			var c := _conversation(sections[i], end)
			if c == null:
				continue
			var name: String = TRIGGERS.find_key(c.trigger)
			counts[name] = counts.get(name, 0) + 1
			c.id = StringName("%s/%s/%d" % [parsed.code, name, counts[name]])
			parsed.conversations.append(c)
		result.errors = _sorted_errors()
		return result

	func call_outs() -> Parsed:
		var result := Parsed.new()
		var outs := CallOuts.new()
		result.value = outs
		outs.file = _path
		outs.name = StringName(_path.get_file().get_basename())
		if outs.name != CallOuts.EVERYONE and (not _is_name(outs.name) or not ResourceLoader.exists(CUSTOMERS_DIR + outs.name + ".tres")):
			_error(0, "the file name must be a customer's (%s<name>.tres) or %s, not '%s'" % [CUSTOMERS_DIR, CallOuts.EVERYONE, outs.name])
		var sections := _section_starts()
		var header_end: int = sections[0] if not sections.is_empty() else _lines.size()
		for i: int in header_end:
			if _lines[i].strip_edges() != "":
				_error(i, "a line before the first '== waiting'")
				break
		var plain := -1
		for i: int in sections.size():
			var end: int = sections[i + 1] if i + 1 < sections.size() else _lines.size()
			var each := _call_out_set(sections[i], end)
			if each == null:
				continue
			each.id = StringName("%s/waiting/%d" % [outs.name, outs.sets.size() + 1])
			if each.with_everyone and outs.name == CallOuts.EVERYONE:
				_error(sections[i], "[with everyone] in everyone's own file adds nothing")
			if each.is_plain():
				if plain >= 0:
					_error(sections[i], "a second '== waiting' without [if] or [daypart]; only one plays when no other set matches (line %d)" % (plain + 1))
				plain = sections[i]
			outs.sets.append(each)
		result.errors = _sorted_errors()
		return result

	func _call_out_set(from: int, to: int) -> CallOuts.Set:
		var tags := _split_tags(_lines[from].substr(2).strip_edges())
		if tags.text != "waiting":
			_error(from, "'== %s': a call-out set starts with '== waiting'" % tags.text)
			return null
		var each := CallOuts.Set.new()
		for tag: String in tags.tags:
			if tag.begins_with("if "):
				each.when = _condition(tag.substr(3), from)
			elif tag.begins_with("daypart "):
				each.daypart = StringName(tag.substr(8).strip_edges())
				if each.daypart not in CallOuts.DAYPARTS:
					_error(from, "[%s]: the daypart must be %s" % [tag, ", ".join(PackedStringArray(CallOuts.DAYPARTS))])
			elif tag.begins_with("effect "):
				each.effect = _load(EFFECTS_DIR, tag.substr(7).strip_edges(), from, "voice effect") as VoiceEffect
			elif tag == "with everyone":
				each.with_everyone = true
			else:
				_error(from, "[%s] is not a tag of a call-out set: if, daypart, effect or with everyone" % tag)
		var body := from + 1
		while body < to and _lines[body].strip_edges() == "":
			body += 1
		if body < to and _lines[body].begins_with("brief:"):
			each.brief = _lines[body].substr(6).strip_edges()
			body += 1
		_tokenize(body, to)
		for token: Dictionary in _tokens:
			if token.kind != LineKind.SAID or token.depth != 0:
				_error(token.line, "'%s': a call-out set holds only lines, (mood) text, without indent" % token.text)
				continue
			var line := _said(token)
			if line.leaving or line.look != &"":
				_error(token.line, "'%s': a call-out can't have [leaving] or [look]" % token.text)
			each.lines.append(line)
		if each.lines.is_empty():
			_error(from, "a call-out set without lines")
		return each

	func day() -> Parsed:
		var result := Parsed.new()
		var d := Day.new()
		result.value = d
		var stem := _path.get_file().get_basename()
		if not stem.begins_with("day_") or not stem.substr(4).is_valid_int() or stem.substr(4).to_int() < 1 or stem.substr(4).to_int() > 7:
			_error(0, "the file name must be day_1 to day_7, not '%s'" % stem)
		else:
			d.number = stem.substr(4).to_int()
		var keys := ["weather", "warp", "on start", "on close", "close signs", "first customer", "between customers", "empty counter wait", "notes"]
		var fields := _read_fields(0, _lines.size(), keys)
		if fields.has("weather"):
			if fields.weather in ["clear", "rain"]:
				d.rain = fields.weather == "rain"
			else:
				_error(fields.weather_line, "weather: '%s' is not clear or rain" % fields.weather)
		if fields.has("warp"):
			if fields.warp.is_valid_float() and fields.warp.to_float() >= 0.0 and fields.warp.to_float() <= 1.0:
				d.warp = fields.warp.to_float()
			else:
				_error(fields.warp_line, "warp: '%s' is not a number from 0 to 1" % fields.warp)
		if fields.has("on start"):
			d.set_flags = _flags(fields["on start"], fields["on start_line"])
		if fields.has("on close"):
			d.close_flags = _flags(fields["on close"], fields["on close_line"])
		if fields.has("close signs"):
			for id: String in _terms(fields["close signs"]):
				if _is_name(id):
					d.close_signs.append(StringName(id))
				else:
					_error(fields["close signs_line"], "close signs: '%s' is not a sign id" % id)
		if fields.has("first customer"):
			d.first_wait_seconds = _seconds(fields["first customer"], fields["first customer_line"])
		if fields.has("between customers"):
			d.gap_seconds = _seconds(fields["between customers"], fields["between customers_line"])
		if fields.has("empty counter wait"):
			var idle: String = fields["empty counter wait"]
			if idle.is_valid_float() and idle.to_float() >= 0.0:
				d.idle_wait_seconds = idle.to_float()
			else:
				_error(fields["empty counter wait_line"], "empty counter wait: '%s' is not a number of seconds" % idle)
		d.notes = fields.get("notes", "")
		result.errors = _sorted_errors()
		return result

	func problem() -> Parsed:
		var result := Parsed.new()
		var p := Problem.new()
		result.value = p
		p.set_path_cache(_path)
		var stem := _path.get_file().get_basename()
		if not _is_name(stem):
			_error(0, "the file name must be the problem's id, in lower case, digits and _, not '%s'" % stem)
		p.short_name = StringName(stem)
		var fields := _read_fields(0, _lines.size(), ["post-it", "cause", "symptoms", "checks", "hardware steps", "software steps", "notes"])
		if fields.get("post-it", "") == "":
			_error(fields.get("post-it_line", 0), "no 'post-it:' text, which the post-it shows")
		elif fields["post-it"].contains("\n"):
			_error(fields["post-it_line"], "'post-it:' is one line, after the colon")
		else:
			p.perceived_issue = fields["post-it"]
		if fields.get("cause", "").contains("\n"):
			_error(fields["cause_line"], "'cause:' is one line, after the colon")
		else:
			p.cause = fields.get("cause", "")
		var no_shows: Dictionary[String, String] = {}
		p.symptoms = _read_shown(fields, "symptoms", "symptom", no_shows, false)
		var shows: Dictionary[String, String] = {}
		var checks := PackedStringArray()  # built here: a packed array is a copy, not a reference
		for line: String in _read_shown(fields, "checks", "check", shows):
			var check := line.trim_prefix("yes:").trim_prefix("no:").strip_edges()  # a bare check is a no:
			checks.append(check)
			p.check_yes[check] = line.begins_with("yes:")
			if shows.has(line):
				p.check_shows[check] = shows[line]
		p.checks = checks
		for key: String in ["hardware steps", "software steps"]:
			var steps := PackedStringArray()
			for row: Array in _rows(fields, key):
				if (row[1] as String).begins_with("\t"):
					_error(row[0], "a step is one line, with nothing under it")
				else:
					steps.append(row[1])
			if key == "hardware steps":
				p.hardware_steps = steps
			else:
				p.software_steps = steps
		p.notes = fields.get("notes", "")
		result.errors = _sorted_errors()
		return result

	# The entries of the block [param key] of [param fields], each [param noun] once; the 'shows:' line
	# under each goes into [param shows].
	func _read_shown(fields: Dictionary, key: String, noun: String, shows: Dictionary[String, String], takes_shows: bool = true) -> PackedStringArray:
		var entries := PackedStringArray()
		for row: Array in _rows(fields, key):
			var text: String = row[1]
			if not text.begins_with("\t"):
				if text in entries:
					_error(row[0], "the %s '%s' a second time" % [noun, text])
				else:
					entries.append(text)
			elif not takes_shows:
				_error(row[0], "nothing goes under a %s; its search keywords are in %s" % [noun, "story/symptoms.keywords"])
			elif not text.substr(1).begins_with("shows:"):
				_error(row[0], "under a %s goes only 'shows:' and how it shows in the game" % noun)
			elif entries.is_empty():
				_error(row[0], "'shows:' before any %s" % noun)
			elif shows.has(entries[-1]):
				_error(row[0], "a second 'shows:' for the %s '%s'" % [noun, entries[-1]])
			else:
				shows[entries[-1]] = text.substr(7).strip_edges()
		return entries

	# The lines under the block key [param key] of [param fields], as [line index, text], blank ones
	# left out; a value on the key's own line is an error.
	func _rows(fields: Dictionary, key: String) -> Array[Array]:
		var rows: Array[Array] = []
		if not fields.has(key):
			return rows
		var at: int = fields[key + "_line"]
		if _lines[at].substr(_lines[at].find(":") + 1).strip_edges() != "":
			_error(at, "'%s:' takes one entry per line, under it" % key)
			return rows
		var text: String = fields[key]
		var block := text.split("\n") if text != "" else PackedStringArray()
		for i: int in block.size():
			if block[i].strip_edges() != "":
				rows.append([at + 1 + i, block[i].strip_edges(false, true)])
		return rows

	# The problem named [param name]: the week's, the cached .tres, or one made from its problem file.
	func _problem(name: String, line: int) -> Problem:
		if _problems.has(StringName(name)):
			return _problems[StringName(name)]
		var file := PROBLEM_FILES_DIR + name + ".problem"
		if _is_name(name) and not ResourceLoader.exists(PROBLEMS_DIR + name + ".tres") and FileAccess.file_exists(file):
			var parsed := StoryFormat.parse_problem(FileAccess.get_file_as_string(file), file)
			for error: String in parsed.errors:
				_error(line, "the problem file has an error: " + error)
			return parsed.value
		return _load(PROBLEMS_DIR, name, line, "problem") as Problem

	# The line indices of the "==" lines.
	func _section_starts() -> Array[int]:
		var found: Array[int] = []
		for i: int in _lines.size():
			if _lines[i].begins_with("=="):
				found.append(i)
		return found

	# Reads "key: value" lines from [param from] to [param to]: key to value, and key_line to its
	# line index. A key with an empty value takes the tab-indented lines under it as its text.
	func _read_fields(from: int, to: int, keys: Array) -> Dictionary:
		var fields := {}
		var i := from
		while i < to:
			var raw := _lines[i]
			if raw.strip_edges() == "":
				i += 1
				continue
			if raw.begins_with("\t") or raw.begins_with(" "):
				_error(i, "an indented line without a key above it")
				i += 1
				continue
			var colon := raw.find(":")
			var key := raw.substr(0, colon).strip_edges() if colon > 0 else ""
			if key not in keys:
				_error(i, "'%s' is not a key here; the keys are %s" % [raw.strip_edges(), ", ".join(PackedStringArray(keys))])
				i += 1
				continue
			if fields.has(key):
				_error(i, "'%s:' a second time" % key)
			var value := raw.substr(colon + 1).strip_edges()
			fields[key + "_line"] = i
			i += 1
			if value == "":
				var text := PackedStringArray()
				while i < to and (_lines[i].begins_with("\t") or _lines[i].strip_edges() == ""):
					text.append(_lines[i].substr(1) if _lines[i].begins_with("\t") else "")
					i += 1
				while not text.is_empty() and text[text.size() - 1] == "":
					text.remove_at(text.size() - 1)
				value = "\n".join(text)
			fields[key] = value
		return fields

	func _conversation(from: int, to: int) -> Conversation:
		var head := _lines[from].substr(2).strip_edges()
		var tags := _split_tags(head)
		var name: String = tags.text
		if not TRIGGERS.has(name):
			_error(from, "'== %s': the trigger must be drop-off, pick-up, phone, event or skip" % name)
			return null
		var c := Conversation.new()
		c.trigger = TRIGGERS[name]
		for tag: String in tags.tags:
			if tag.begins_with("if "):
				c.when = _condition(tag.substr(3), from)
			elif tag == "once":
				c.once = true
			elif tag.begins_with("daypart "):
				c.daypart = StringName(tag.substr(8).strip_edges())
				if c.daypart not in CallOuts.DAYPARTS:
					_error(from, "[%s]: the daypart must be %s" % [tag, ", ".join(PackedStringArray(CallOuts.DAYPARTS))])
			elif tag.begins_with("effect "):
				c.effect = _load(EFFECTS_DIR, tag.substr(7).strip_edges(), from, "voice effect") as VoiceEffect
			elif tag == "follow":
				c.follow = true
			elif tag == "dissolve":
				c.dissolve = true
			elif tag.begins_with("leave "):
				c.leave_text = tag.substr(6).strip_edges()
			elif tag.begins_with("back "):
				c.back_text = tag.substr(5).strip_edges()
			elif tag.begins_with("pop-up ") and c.trigger == Conversation.Trigger.EVENT:
				c.pop_up = _said({text = tag.substr(7).strip_edges(), line = from})
			elif tag.begins_with("pop-up "):
				_error(from, "[%s]: only an event pops up" % tag)
			elif tag.begins_with("on ") and c.trigger == Conversation.Trigger.EVENT:
				c.works_on = _load(CUSTOMERS_DIR, tag.substr(3).strip_edges(), from, "customer") as Customer
			elif tag.begins_with("on "):
				_error(from, "[%s]: only an event waits for a computer" % tag)
			else:
				_error(from, "[%s] is not a tag of a conversation: if, once, daypart, effect, follow, dissolve, leave, back, on or pop-up" % tag)
		var body := from + 1
		while body < to and _lines[body].strip_edges() == "":
			body += 1
		if body < to and _lines[body].begins_with("brief:"):
			c.brief = _lines[body].substr(6).strip_edges()
			body += 1
		_tokenize(body, to)
		_block(0, c)
		return c

	func _tokenize(from: int, to: int) -> void:
		_tokens.clear()
		_at = 0
		var gap := false
		for i: int in range(from, to):
			var raw := _lines[i]
			if raw.strip_edges() == "":
				gap = true
				continue
			var depth := 0
			while depth < raw.length() and raw[depth] == "\t":
				depth += 1
			var text := raw.substr(depth).strip_edges(false, true)
			if text.begins_with(" "):
				_error(i, "indented with spaces; indent with tabs")
				text = text.strip_edges()
			_tokens.append({depth = depth, kind = StoryFormat.line_kind(text), text = text, line = i, gap = gap})
			gap = false

	func _peek() -> Dictionary:
		return _tokens[_at] if _at < _tokens.size() else {}

	# Reads the block at [param depth] into [param into]: its flags and lines, its list of choices,
	# and what follows the list as [member Reply.then].
	func _block(depth: int, into: Reply) -> void:
		while _at < _tokens.size():
			var token := _peek()
			if token.depth < depth:
				return
			if token.depth > depth:
				_error(token.line, "indented deeper than the line above it")
				_at += 1
				continue
			match token.kind:
				LineKind.SET:
					into.set_flags.merge(_flags(token.text.substr(4), token.line), true)
					_at += 1
				LineKind.SAID:
					into.lines.append(_said(token))
					_at += 1
				LineKind.IF, LineKind.ELSE:
					_error(token.line, "'%s' must start the lines under a choice" % token.text)
					_at += 1
				LineKind.CHOICE:
					into.choices.append(_choice(depth))
					while not _peek().is_empty() and _peek().depth == depth and _peek().kind == LineKind.CHOICE and not _peek().gap:
						into.choices.append(_choice(depth))
					if not _peek().is_empty() and _peek().depth == depth:
						into.then = Reply.new()
						_block(depth, into.then)
					return

	func _choice(depth: int) -> Choice:
		var token := _peek()
		_at += 1
		var choice := Choice.new()
		choice.returns = token.text.begins_with("+")
		var tags := _split_tags(token.text.substr(2).strip_edges())
		choice.text = tags.text
		for tag: String in tags.tags:
			if tag.begins_with("if "):
				choice.when = _condition(tag.substr(3), token.line)
			elif tag == "end":
				choice.ends = true
			else:
				_error(token.line, "[%s] is not a tag of a choice: if or end" % tag)
		var next := _peek()
		if next.is_empty() or next.depth <= depth:
			choice.replies.append(Reply.new())
			return choice
		if next.depth == depth + 1 and next.kind in [LineKind.IF, LineKind.ELSE]:
			var after_else := false
			while not _peek().is_empty() and _peek().depth == depth + 1 and _peek().kind in [LineKind.IF, LineKind.ELSE]:
				var branch := _peek()
				_at += 1
				if after_else:
					_error(branch.line, "'%s' after 'else' never plays" % branch.text)
				var answer := Reply.new()
				if branch.kind == LineKind.IF:
					answer.when = _condition(branch.text.substr(3), branch.line)
				else:
					after_else = true
				_block(depth + 2, answer)
				choice.replies.append(answer)
			if not _peek().is_empty() and _peek().depth == depth + 1:
				_error(_peek().line, "after 'if' and 'else', a line belongs under one of them")
				_block(depth + 1, Reply.new())
			return choice
		var reply := Reply.new()
		_block(depth + 1, reply)
		choice.replies.append(reply)
		return choice

	func _said(token: Dictionary) -> DialogueLine:
		var line := DialogueLine.new()
		var text: String = token.text
		var mood := RegEx.create_from_string("^\\(([a-z0-9_]+)\\)\\s*").search(text)
		if mood != null:
			line.mood = StringName(mood.get_string(1))
			text = text.substr(mood.get_end())
		var tag := RegEx.create_from_string("\\s*\\[(effect [a-z0-9_]+|look [a-z0-9_]+|voice [a-z0-9_]+|leaving)\\]$")
		var found := tag.search(text)
		while found != null:
			if found.get_string(1) == "leaving":
				line.leaving = true
			elif found.get_string(1).begins_with("look "):
				line.look = StringName(found.get_string(1).substr(5))
			elif found.get_string(1).begins_with("voice "):
				line.voice_mood = StringName(found.get_string(1).substr(6))
			else:
				line.effect = _load(EFFECTS_DIR, found.get_string(1).substr(7), token.line, "voice effect") as VoiceEffect
			text = text.substr(0, found.get_start())
			found = tag.search(text)
		line.text = text
		_take_mood_changes(line, token.line)
		if line.voice_mood == line.mood and line.mood_changes.is_empty():
			line.voice_mood = &""
		if text == "":
			_error(token.line, "a line without text")
		return line

	# Takes each "(mood)" inside [param line]'s text, a mood of Person.MOODS, and the spaces after
	# it out of the text into DialogueLine.mood_changes; any other "(...)" stays text.
	func _take_mood_changes(line: DialogueLine, at: int) -> void:
		var words := ""
		var from := 0
		for found: RegExMatch in StoryFormat.mood_change().search_all(line.text):
			words += line.text.substr(from, found.get_start() - from)
			if line.mood_changes.has(words.length()):
				_error(at, "no words after (%s): each mood inside a line starts a part that says something" % line.mood_changes[words.length()])
			line.mood_changes[words.length()] = StringName(found.get_string(1))
			from = found.get_end()
		if line.mood_changes.is_empty():
			return
		line.text = words + line.text.substr(from)
		var parts := line.parts()
		for i: int in parts.size():
			if parts[i].text != "":
				continue
			if i == 0:
				_error(at, "no words before (%s): a line starts with its mood, \"(%s) words\"" % [parts[1].mood, parts[1].mood])
			else:
				_error(at, "no words after (%s): each mood inside a line starts a part that says something" % parts[i].mood)

	# Splits trailing "[...]" tags off [param text]: {text, tags} with the tags in written order.
	func _split_tags(text: String) -> Dictionary:
		var tags := PackedStringArray()
		var tag := RegEx.create_from_string("\\s*\\[([^\\[\\]]*)\\]$")
		var found := tag.search(text)
		while found != null:
			tags.insert(0, found.get_string(1).strip_edges())
			text = text.substr(0, found.get_start())
			found = tag.search(text)
		return {text = text.strip_edges(), tags = tags}

	func _condition(text: String, line: int) -> Condition:
		var when := Condition.new()
		for term: String in _terms(text):
			var days := RegEx.create_from_string("^days? ([1-7])(?:-([1-7]))?$").search(term)
			if days != null:
				when.from_day = days.get_string(1).to_int()
				when.to_day = days.get_string(2).to_int() if days.get_string(2) != "" else when.from_day
				if when.to_day < when.from_day:
					_error(line, "'%s': the days run backwards" % term)
			elif term.begins_with("not ") and _is_name(term.substr(4)):
				when.not_flags.append(StringName(term.substr(4)))
			elif _is_name(term):
				when.need_flags.append(StringName(term))
			else:
				_error(line, "'%s' is not a condition: a flag, not flag, day 3 or days 2-4" % term)
		return when

	func _flags(text: String, line: int) -> Dictionary[StringName, int]:
		var flags: Dictionary[StringName, int] = {}
		for term: String in _terms(text):
			var parts := term.split("=")
			var value := 1
			if parts.size() == 2 and parts[1].strip_edges().is_valid_int():
				value = parts[1].strip_edges().to_int()
			elif parts.size() != 1:
				_error(line, "'%s' is not a flag: name, or name=number" % term)
				continue
			var name := parts[0].strip_edges()
			if not _is_name(name):
				_error(line, "'%s' is not a flag name: lower case, digits and _" % name)
				continue
			flags[StringName(name)] = value
		return flags

	func _seconds(text: String, line: int) -> Vector2:
		var parts := text.split("-")
		if parts.size() == 2 and parts[0].strip_edges().is_valid_float() and parts[1].strip_edges().is_valid_float():
			return Vector2(parts[0].to_float(), parts[1].to_float())
		_error(line, "'%s' is not seconds from-to, such as 20-40" % text)
		return Vector2.ZERO

	func _terms(text: String) -> PackedStringArray:
		var terms := PackedStringArray()
		for term: String in text.split(","):
			if term.strip_edges() != "":
				terms.append(term.strip_edges())
		return terms

	func _is_name(text: String) -> bool:
		return RegEx.create_from_string("^[a-z0-9_]+$").search(text) != null

	func _load(dir: String, name: String, line: int, what: String) -> Resource:
		var path := dir + name + ".tres"
		if not _is_name(name) or not ResourceLoader.exists(path):
			_error(line, "no %s '%s' (%s)" % [what, name, path])
			return null
		var resource := load(path)
		if resource == null:
			_error(line, "the %s %s doesn't load" % [what, path])
		return resource

	func _error(line: int, what: String) -> void:
		_errors.append("%s:%d: %s" % [_path, line + 1, what])

	# The errors from the top of the file down; a sort that keeps the order of one line's errors.
	func _sorted_errors() -> PackedStringArray:
		var keyed: Array = []
		for i: int in _errors.size():
			keyed.append([_errors[i].trim_prefix(_path + ":").get_slice(":", 0).to_int(), i, _errors[i]])
		keyed.sort()
		var sorted := PackedStringArray()
		for each: Array in keyed:
			sorted.append(each[2])
		return sorted
