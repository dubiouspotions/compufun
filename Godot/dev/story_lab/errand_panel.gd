class_name StoryErrandPanel
extends HBoxContainer
## The Story Lab's picked errand: on the left who comes and why (the brief, the problem, the
## computer, the condition), on the right a tab per conversation, as a graph or as text, the text
## with a sidebar (StoryTextSidebar). Each edit that parses is a new text of the whole file, which
## [signal saved] hands up. An edit with errors stays marked, and the file keeps its last good text;
## [signal unfinished_changed] hands up the writer's text, so that it outlives a quit.

## [param text], which parses, is the new text of the errand file [param path].
signal saved(path: String, text: String)
## The unfinished text of the errand file [param path] changed: [param text] is the last good text
## with every conversation that doesn't parse yet as the writer has it; "" when none is left.
signal unfinished_changed(path: String, text: String)
## The writer asked to play [param conversation] of [param errand] in the game's dialogue box over
## the Lab (Play in editor): from its start (Play in editor, or the cursor above every customer line;
## [param from] is null), or from [param from], the customer line at or above the cursor (Shift+Enter
## or the sidebar's Play in the text view) or a line's Play in the graph. [param errand] is null
## when none is open. The text view saves first; [method shown_text_parses] says whether it parsed.
signal play_in_editor_requested(errand: Errand, conversation: Conversation, from: DialogueLine)
## The writer asked to remove the errand file [param path].
signal remove_requested(path: String)
## The writer asked to edit the problem [param id] in the Problems section.
signal edit_problem_requested(id: StringName)
## The writer asked to play [param errand]'s conversation for [param trigger] in the game (Play in
## game).
signal play_requested(errand: Errand, trigger: Conversation.Trigger)
## The writer asked to open the errand file [param path] in story mode ("Full screen").
signal story_requested(path: String)
## The writer asked to leave story mode ("Exit full screen").
signal timeline_requested
## The writer clicked the errand file [param path] in the list of the customer's errands.
signal errand_picked(path: String)

## The conversation graph, while the game has it (contract: show_conversation and edited).
const GRAPH: String = "res://dev/story_lab/conversation_graph.tscn"
const TRIGGER_NAMES: Dictionary[Conversation.Trigger, String] = {
	Conversation.Trigger.ARRIVE: "Drop-off",
	Conversation.Trigger.PICKUP: "Pick-up",
	Conversation.Trigger.PHONE: "Phone",
	Conversation.Trigger.EVENT: "Event",
	Conversation.Trigger.SKIP: "Skip",
}
const COMPUTER_HINTS: PackedStringArray = [
	"They leave it on the counter for repair.",
	"They come without one, and leave when the conversation ends.",
	"It stands on the counter while they visit, and goes with them.",
]
## Seconds of no typing before an edit is parsed and saved.
const SETTLE_SECONDS: float = 0.4

## The flags to offer while typing and in the sidebar; the Lab fills it from the week.
var flags: PackedStringArray = []:
	set(value):
		flags = value
		if _sidebar != null:
			_sidebar.show_facts(value)
## The week's problems by id (StoryFiles.Week.problems), which the problem picker lists and the
## errand names; the Lab fills it.
var problems: Dictionary[StringName, Problem] = {}:
	set(value):
		problems = value
		if _problem != null:
			_fill_problem_picker()
## True: the left column lists the customer's errands ([method show_errands]) and the full screen
## button leaves story mode, as story mode shows the panel.
var story_mode: bool = false:
	set(on):
		story_mode = on
		if _errand_list != null:
			_errand_list.visible = on
			_show_full_screen()

var _path: String = ""
var _text: String = ""
var _errand: Errand
var _tab: int = 0
## Conversation index to the text of its section that doesn't parse yet.
var _pending: Dictionary[int, String] = {}
# The unfinished text as last handed up.
var _kept: String = ""
# Mood to completion icon, for the open errand's person.
var _icons: Dictionary[StringName, Texture2D] = {}
var _view: String = ""
var _filling: bool = false
var _remove_armed: bool = false

var _face: Control
var _face_slot: Control
var _name: Label
var _code_label: Label
var _remove: Button
var _full_screen: Button
var _errand_list: VBoxContainer
var _brief: TextEdit
var _problem: OptionButton
var _problem_text: Label
var _edit_problem: Button
var _computer: ButtonGroup
var _computer_hint: Label
var _when: StoryConditionEditor
var _when_error: Label
var _header_error: Label
var _tabs: HBoxContainer
var _tab_group: ButtonGroup
var _views: ButtonGroup
var _remove_conversation: Button
var _code: CodeEdit
var _highlighter: StoryHighlighter
var _errors: ItemList
var _text_view: Control
var _sidebar: StoryTextSidebar
var _graph_view: Control
var _empty: Control
var _play: Button
var _play_here: Button
var _graph: Node
var _header: StoryConversationHeader
var _settle: Timer
var _field_settle: Timer


func _ready() -> void:
	_build()


## Opens the errand file [param path] with [param text]. Text that doesn't parse opens read-only
## with its errors, so the writer sees what to fix in the file. With [param unfinished], the file's
## unfinished text, the text view shows its conversations that differ, with their errors, at the first
## of them; the graph shows [param text].
func show_errand(errand_path: String, text: String, unfinished: String = "") -> void:
	save_now()
	if errand_path != _path:
		_tab = 0
	_path = errand_path
	_text = text
	_kept = unfinished
	_pending = unfinished_sections(text, unfinished)
	var parsed := StoryFormat.parse_errand(text, errand_path, problems)
	_errand = parsed.value as Errand
	_fill_fields()
	_fill_tabs()
	_header_error.text = "" if parsed.errors.is_empty() else "This file doesn't parse; fix it as text:\n" + "\n".join(parsed.errors)
	if not _pending.is_empty():
		_tab = _pending.keys().min()
		_view = "Text"
	_show_tab(clampi(_tab, 0, maxi(_errand.conversations.size() - 1, 0)))


## Saves at once the edits that wait for the typing to settle: what parses as the file's text
## ([signal saved]), the rest as its unfinished text ([signal unfinished_changed]).
func save_now() -> void:
	if _settle != null and not _settle.is_stopped():
		_settle.stop()
		_apply_section()
	if _field_settle != null and not _field_settle.is_stopped():
		_field_settle.stop()
		_apply_fields()


## Lists [param errands] (errand file path to Errand), one row each in errand code order with its
## day, errand code and problem, the row of [param open] highlighted. Shows only in
## [member story_mode]; a click on a row emits [signal errand_picked].
func show_errands(errands: Dictionary, open: String) -> void:
	for child: Node in _errand_list.get_children():
		_errand_list.remove_child(child)
		child.queue_free()
	var paths: Array = errands.keys()
	paths.sort()
	for errand_path: String in paths:
		_errand_list.add_child(_errand_row(errand_path, errands[errand_path], errand_path == open))


## The open errand file, or "".
func path() -> String:
	return _path


## The open errand as it last parsed.
func errand() -> Errand:
	return _errand


## The trigger of the conversation tab that shows; ARRIVE without one.
func trigger() -> Conversation.Trigger:
	return _errand.conversations[_tab].trigger if _tab < _errand.conversations.size() else Conversation.Trigger.ARRIVE


## Shows the conversations as "Graph" or "Text".
func show_view(view: String) -> void:
	_view = view
	_show_conversation()


## Makes [param section] the text of the conversation tab that shows, as typing there does, and
## saves the file when it parses. Returns the errors, as "line: what" within the section for its own
## lines; empty when it saved.
func edit_section(section: String) -> PackedStringArray:
	if _code.text != section:
		_code.text = section
	return _apply_section()


## The header (the lines before the first "==") and each "==" section of [param text], each without
## its trailing empty lines.
static func split(text: String) -> Dictionary:
	var header := PackedStringArray()
	var sections: Array[PackedStringArray] = []
	for line: String in text.split("\n"):
		if line.begins_with("=="):
			sections.append(PackedStringArray())
		if sections.is_empty():
			header.append(line)
		else:
			sections[sections.size() - 1].append(line)
	var texts := PackedStringArray()
	for lines: PackedStringArray in sections:
		texts.append(_trimmed(lines))
	return {"header": _trimmed(header), "sections": texts}


## The file of [param header] and [param sections], leaving out empty sections: an empty line
## between each, as StoryFormat.write_errand writes it.
static func join(header: String, sections: PackedStringArray) -> String:
	var parts := PackedStringArray([header]) if header != "" else PackedStringArray()
	for section: String in sections:
		if section != "":
			parts.append(section)
	return "\n\n".join(parts) + "\n"


## The conversations of [param unfinished], an errand file's unfinished text, by the index of the
## conversation of [param text], its last good text, that they stand in for: past the sections that
## both end with and start with, the run where the two differ goes to the first conversation of the
## run, and the run's other conversations become "". Lines that [param unfinished] has before its
## first "==" beyond [param text]'s header count as a section of their own. Empty when the two
## don't differ.
static func unfinished_sections(text: String, unfinished: String) -> Dictionary[int, String]:
	var found: Dictionary[int, String] = {}
	if unfinished == "":
		return found
	var good := split(text)
	var mine := split(unfinished)
	var goods: PackedStringArray = good["sections"]
	var mines: PackedStringArray = mine["sections"]
	if mine["header"] != good["header"]:
		var extra: String = mine["header"]
		if extra.begins_with(good["header"]):
			extra = extra.substr(String(good["header"]).length()).strip_edges(true, false)
		mines.insert(0, extra)
	if goods == mines:
		return found
	if goods.is_empty():
		found[0] = "\n\n".join(mines)
		return found
	var tail := 0
	while tail < goods.size() - 1 and tail < mines.size() and goods[goods.size() - 1 - tail] == mines[mines.size() - 1 - tail]:
		tail += 1
	var start := 0
	while start < goods.size() - tail - 1 and start < mines.size() - tail and goods[start] == mines[start]:
		start += 1
	found[start] = "\n\n".join(mines.slice(start, mines.size() - tail))
	for i: int in range(start + 1, goods.size() - tail):
		found[i] = ""
	return found


static func _trimmed(lines: PackedStringArray) -> String:
	var kept := lines.duplicate()
	while not kept.is_empty() and kept[kept.size() - 1].strip_edges() == "":
		kept.remove_at(kept.size() - 1)
	return "\n".join(kept)


# --- Saving

# Parses [param full] as the whole file; saves it when it parses. Returns the errors.
func _apply(full: String, keep_errand: bool = false) -> PackedStringArray:
	if full == _text:
		return PackedStringArray()
	var parsed := StoryFormat.parse_errand(full, _path, problems)
	if not parsed.errors.is_empty():
		return parsed.errors
	_text = full
	if not keep_errand:
		_errand = parsed.value as Errand
	_header_error.text = ""
	saved.emit(_path, full)
	return PackedStringArray()


func _apply_section() -> PackedStringArray:
	var parts := split(_text)
	var sections: PackedStringArray = parts["sections"]
	var before := sections.size()
	var section := _trimmed(_code.text.split("\n"))
	if _tab < sections.size():
		sections[_tab] = section
	elif section != "":
		sections.append(section)
	var full := join(parts["header"], sections)
	var errors := _apply(full)
	_mark(errors, parts["header"], sections)
	if not errors.is_empty():
		_pending[_tab] = _code.text
		_keep_unfinished()
		return _local(errors, parts["header"], sections)
	_pending.erase(_tab)
	_shift_pending(_tab, split(_text)["sections"].size() - before)
	_keep_unfinished()
	if _tab_names() != _shown_tab_names():
		_fill_tabs()
		_show_tab(clampi(_tab, 0, maxi(_errand.conversations.size() - 1, 0)))
	else:
		_show_conversation()
	return PackedStringArray()


# Saves the header with [param when] as written, and the left column's other fields.
func _apply_fields() -> void:
	if _filling or _errand == null:
		return
	var copy := _errand.duplicate() as Errand
	copy.conversations = []
	copy.when = null
	copy.brief = _brief.text.strip_edges(false, true)
	copy.problem = null if _problem.selected <= 0 else problems.get(_problem.get_item_metadata(_problem.selected)) as Problem
	copy.brings = _computer.get_pressed_button().get_index() as Errand.Brings
	var header := Array(StoryFormat.write_errand(copy).strip_edges(false, true).split("\n"))
	var condition := _when.condition()
	var when := StoryFormat.write_condition(condition) if condition != null else ""
	if when != "":
		var at := header.find("brief:")
		header.insert(at if at >= 0 else header.size(), "when: " + when)
	var errors := _apply(join("\n".join(PackedStringArray(header)), split(_text)["sections"]))
	_keep_unfinished()
	_when_error.text = "" if errors.is_empty() else "\n".join(Array(errors).map(func(e: String) -> String: return e.get_slice(": ", 1) if e.get_slice(": ", 1) != "" else e))
	_show_problem()
	_select_problem()
	_computer_hint.text = COMPUTER_HINTS[_errand.brings]


# Marks the lines of the section that showed errors, and lists every error.
func _mark(errors: PackedStringArray, header: String, sections: PackedStringArray) -> void:
	for line: int in _code.get_line_count():
		_code.set_line_background_color(line, Color.TRANSPARENT)
	_errors.clear()
	var start := _section_start(header, sections)
	for error: String in errors:
		var line := error.trim_prefix(_path + ":").get_slice(":", 0).to_int() - 1 - start
		var what := error.trim_prefix(_path + ":").substr(error.trim_prefix(_path + ":").find(":") + 1).strip_edges()
		if line >= 0 and line < _code.get_line_count():
			_code.set_line_background_color(line, Color(LabUI.BAD, 0.22))
			_errors.add_item("line %d: %s" % [line + 1, what])
			_errors.set_item_metadata(_errors.item_count - 1, line)
		else:
			_errors.add_item("elsewhere in the file: %s" % what)
			_errors.set_item_metadata(_errors.item_count - 1, -1)
	_errors.visible = not errors.is_empty()


func _local(errors: PackedStringArray, header: String, sections: PackedStringArray) -> PackedStringArray:
	var start := _section_start(header, sections)
	var local := PackedStringArray()
	for error: String in errors:
		var rest := error.trim_prefix(_path + ":")
		var line := rest.get_slice(":", 0).to_int() - 1 - start
		local.append("%d:%s" % [line + 1, rest.substr(rest.find(":") + 1)])
	return local


# The line index in the joined file where section [member _tab] starts.
func _section_start(header: String, sections: PackedStringArray) -> int:
	var start := header.split("\n").size() + 1 if header != "" else 0
	for i: int in mini(_tab, sections.size()):
		start += sections[i].split("\n").size() + 1
	return start


# The last good text with each pending conversation as the writer has it; "" without any.
func _unfinished_text() -> String:
	if _pending.is_empty():
		return ""
	var parts := split(_text)
	var sections: PackedStringArray = parts["sections"]
	var indexes: Array = _pending.keys()
	indexes.sort()
	for i: int in indexes:
		var section := _trimmed(_pending[i].split("\n"))
		if i < sections.size():
			sections[i] = section
		else:
			sections.append(section)
	return join(parts["header"], sections)


# Hands up the unfinished text when it differs from what was handed up last.
func _keep_unfinished() -> void:
	var text := _unfinished_text()
	if text != _kept:
		_kept = text
		unfinished_changed.emit(_path, text)


# Moves the pending conversations after [param index] by [param by] places, as a save of
# [param index] added or removed conversations; one that lands on or before it was merged into it.
func _shift_pending(index: int, by: int) -> void:
	if by == 0:
		return
	var moved: Dictionary[int, String] = {}
	for i: int in _pending:
		if i <= index:
			moved[i] = _pending[i]
		elif i + by > index:
			moved[i + by] = _pending[i]
	_pending = moved


# --- Conversations

func _tab_names() -> PackedStringArray:
	var names := PackedStringArray()
	var counts: Dictionary[Conversation.Trigger, int] = {}
	for c: Conversation in _errand.conversations:
		counts[c.trigger] = counts.get(c.trigger, 0) + 1
	var seen: Dictionary[Conversation.Trigger, int] = {}
	for c: Conversation in _errand.conversations:
		seen[c.trigger] = seen.get(c.trigger, 0) + 1
		names.append(TRIGGER_NAMES[c.trigger] + (" %d" % seen[c.trigger] if counts[c.trigger] > 1 else ""))
	return names


func _shown_tab_names() -> PackedStringArray:
	var names := PackedStringArray()
	for button: BaseButton in _tab_group.get_buttons():
		names.append((button as Button).text)
	return names


func _fill_tabs() -> void:
	for child: Node in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_tab_group = ButtonGroup.new()
	var names := _tab_names()
	for i: int in names.size():
		var tab := Button.new()
		tab.text = names[i]
		tab.toggle_mode = true
		tab.button_group = _tab_group
		tab.theme_type_variation = &"SegmentButton"
		tab.tooltip_text = _errand.conversations[i].brief if _errand.conversations[i].brief != "" else "No brief yet: say what this conversation must get across, above its graph"
		tab.toggled.connect(func(on: bool) -> void:
			if on:
				_show_tab(i))
		_tabs.add_child(tab)


func _show_tab(index: int) -> void:
	if index != _tab:
		save_now()
	_tab = index
	for button: BaseButton in _tab_group.get_buttons():
		button.set_pressed_no_signal(button.get_index() == index)
	var sections: PackedStringArray = split(_text)["sections"]
	_code.text = _pending.get(index, sections[index] if index < sections.size() else "")
	_code.clear_undo_history()
	_code.editable = _header_error.text == ""
	if _pending.has(index):
		_apply_section()
	else:
		_mark(PackedStringArray(), "", PackedStringArray())
	_show_said()
	_show_conversation()


# Shows what the open errand's tab and view call for: the conversation as text or as a graph, or,
# without conversations, a way to add one. Every change of errand, tab or view comes here.
func _show_conversation() -> void:
	var has := _errand != null and _tab < _errand.conversations.size()
	_empty.visible = not has
	_text_view.visible = has and _view == "Text"
	_graph_view.visible = has and _view == "Graph"
	_remove_conversation.visible = has
	var why := "" if has else "Add a conversation first"
	for button: BaseButton in _views.get_buttons():
		button.set_pressed_no_signal((button as Button).text == _view)
		button.disabled = not has
		button.tooltip_text = why
	_play.disabled = not has
	_play.tooltip_text = "Jump the game to this errand and play this conversation there; Esc or F4 comes back" if has else why
	_play_here.disabled = not has
	_play_here.tooltip_text = "Play this conversation in the game's dialogue box over the Lab; the game stays as it was" if has else why
	if has and _view == "Graph":
		_show_graph()


func _add_conversation(trigger_index: int) -> void:
	var trigger_name: String = StoryFormat.TRIGGERS.keys()[trigger_index]
	var parts := split(_text)
	var sections: PackedStringArray = parts["sections"]
	sections.append("== " + trigger_name)
	if _apply(join(parts["header"], sections)).is_empty():
		_keep_unfinished()
		_fill_tabs()
		_show_tab(_errand.conversations.size() - 1)


func _remove_shown_conversation() -> void:
	if _tab >= _errand.conversations.size():
		return
	var conversation := _errand.conversations[_tab]
	var said := not conversation.lines.is_empty() or not conversation.choices.is_empty()
	if said and _remove_conversation.text != "Remove: sure?":
		_remove_conversation.text = "Remove: sure?"
		return
	_remove_conversation.text = "Remove"
	var parts := split(_text)
	var sections: PackedStringArray = parts["sections"]
	sections.remove_at(_tab)
	if _apply(join(parts["header"], sections)).is_empty():
		_pending.erase(_tab)
		_shift_pending(_tab, -1)
		_keep_unfinished()
		_fill_tabs()
		_show_tab(clampi(_tab, 0, maxi(_errand.conversations.size() - 1, 0)))


func _show_graph() -> void:
	for child: Node in _graph_view.get_children():
		if child != _graph and child != _header:
			child.queue_free()
	if _graph == null:
		var scene := load(GRAPH) as PackedScene
		if scene == null:
			push_error("Story Lab: %s doesn't load" % GRAPH)
			return
		_graph = scene.instantiate()
		if _graph is Control:
			(_graph as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		_graph_view.add_child(_graph)
		_graph.connect(&"edited", func() -> void:
			_apply(StoryFormat.write_errand(_errand), true)
			_keep_unfinished())
		_graph.connect(&"preview_requested", func(line: DialogueLine) -> void:
			play_in_editor_requested.emit(_errand, _shown_conversation(), line))
	if _errand != null and _tab < _errand.conversations.size():
		_graph.set(&"facts", flags)
		_graph.call(&"show_conversation", _errand.conversations[_tab], _errand.customer)
		_header.facts = flags
		_header.show_conversation(_errand.conversations[_tab])


# --- Completion

# What fits at the caret: {"options": the words, "suffix": what follows each, "moods": true for moods}.
func _options() -> Dictionary:
	var before := _code.get_line(_code.get_caret_line()).substr(0, _code.get_caret_column())
	if RegEx.create_from_string("^\\t*\\([a-z0-9_]*$").search(before) != null:
		return {"options": _moods(), "suffix": ") ", "moods": true}
	if _is_said(_code.get_caret_line()) and RegEx.create_from_string("^[^\\[]*\\([a-z0-9_]*$").search(before) != null:
		return {"options": PackedStringArray(Array(_moods()).filter(func(mood: String) -> bool: return Person.MOODS.has(StringName(mood)))), "suffix": ") ", "moods": true}
	if RegEx.create_from_string("\\[effect [a-z0-9_]*$").search(before) != null:
		return {"options": LabUI.resource_names("res://voices/effects/"), "suffix": "]"}
	if RegEx.create_from_string("\\[voice [a-z0-9_]*$").search(before) != null:
		return {"options": LabUI.resource_names(Voices.MOODS_DIR), "suffix": "]", "moods": true}
	if RegEx.create_from_string("\\[[a-z]*$").search(before) != null:
		return {"options": PackedStringArray(["if ", "once]", "effect ", "follow]", "dissolve]", "leave ", "back "] if before.begins_with("==") else ["if ", "end]"]), "suffix": ""}
	if RegEx.create_from_string("(^\\t*(set|if) |\\[if )[^\\]]*$").search(before) != null:
		return {"options": flags, "suffix": ""}
	return {"options": PackedStringArray(), "suffix": ""}


func _complete() -> void:
	var found := _options()
	for option: String in found["options"]:
		var icon := _mood_icon(StringName(option)) if found.get("moods", false) else null
		_code.add_code_completion_option(CodeEdit.KIND_PLAIN_TEXT, option.strip_edges(), option + found["suffix"], Color.WHITE, icon)
	_code.update_code_completion_options(true)


# Opens the completion list as the writer types where it has options, and closes it where it has none.
func _offer_completion() -> void:
	if not _code.has_focus():
		return
	var options: PackedStringArray = _options()["options"]
	if options.is_empty():
		_code.cancel_code_completion()
	elif _code.get_code_completion_selected_index() < 0:
		_code.request_code_completion(true)


# The face of [param mood]'s portrait as a completion icon, or null when the person has none.
func _mood_icon(mood: StringName) -> Texture2D:
	if _icons.has(mood):
		return _icons[mood]
	var person := _errand.customer.person if _errand != null and _errand.customer != null else null
	var portrait: Texture2D = person.portraits.get(mood) if person != null else null
	if portrait == null:
		return null
	var image := LabUI.face_of(portrait).get_image()
	if image == null:
		push_error("Story Lab: can't read %s for its completion icon" % portrait.resource_path)
		return null
	if image.is_compressed():
		image.decompress()
	var side := maxi(roundi(_code.get_line_height() * 0.7), 1)  # CodeEdit draws an icon at 0.7 of the row height
	image.resize(side, side, Image.INTERPOLATE_LANCZOS)
	_icons[mood] = ImageTexture.create_from_image(image)
	return _icons[mood]


# --- The text view

func _on_code_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and key.shift_pressed:
		_code.accept_event()  # Shift+Enter plays; it never breaks the line
		if not key.echo:
			_play_from_caret()
		return
	if key.unicode >= 32 or key.keycode == KEY_BACKSPACE:
		_offer_completion.call_deferred()


## False while the text of the conversation tab that shows doesn't parse, so it plays only as it
## last parsed.
func shown_text_parses() -> bool:
	return not _pending.has(_tab)


func _play_from_caret() -> void:
	save_now()
	var conversation := _shown_conversation()
	var at := _said_at(_code.get_caret_line())
	play_in_editor_requested.emit(_errand, conversation, _parsed_line(conversation, at.get("row", -1)) if conversation != null and not at.is_empty() else null)


# The line of [param conversation] that customer line [param row] of the text view parsed into: the
# customer lines are in the text's order, depth first. Its own parse when the text doesn't match.
func _parsed_line(conversation: Conversation, row: int) -> DialogueLine:
	var said := 0
	for at: int in row:
		if _is_said(at):
			said += 1
	var lines := conversation.all_lines()
	if conversation.pop_up != null:
		lines.pop_front()
	var own := StoryFormat.parse_line(_code.get_line(row), _path).value as DialogueLine
	return lines[said] if said < lines.size() and lines[said].text == own.text else own


# The conversation of the tab that shows, as it last parsed; null without one.
func _shown_conversation() -> Conversation:
	return _errand.conversations[_tab] if _errand != null and _tab < _errand.conversations.size() else null


# True when [param row] of the text view is a customer line.
func _is_said(row: int) -> bool:
	var body := _code.get_line(row).strip_edges()
	if body == "" or body.begins_with("==") or body.begins_with("brief:"):
		return false
	return StoryFormat.line_kind(body) == StoryFormat.LineKind.SAID


# The customer line at [param row], or else the nearest one above it: {"row", "line" (a
# DialogueLine), "own" (true when it is at [param row])}; {} without one.
func _said_at(row: int) -> Dictionary:
	for at: int in range(row, -1, -1):
		if _is_said(at):
			var parsed := StoryFormat.parse_line(_code.get_line(at), _path)
			return {"row": at, "line": parsed.value, "own": at == row}
	return {}


func _show_said() -> void:
	var at := _said_at(_code.get_caret_line())
	var line := at.get("line") as DialogueLine
	if line != null:
		var parts := line.parts()
		# The line above shows as the player answers it: all shown, in its last part's face.
		var part := _mood_changes_before(_code.get_line(at.row), _code.get_caret_column()).size() if at.own else parts.size() - 1
		line = parts[mini(part, parts.size() - 1)]
	_sidebar.show_line(line, at.get("own", false))


# The "(mood)"s inside the customer line [param raw], as written with its indent, that start before
# [param column]: each starts a part, so their count is the part that the column is in.
func _mood_changes_before(raw: String, column: int) -> Array[RegExMatch]:
	var lead := RegEx.create_from_string("^\\t*(\\([a-z0-9_]*\\)\\s*)?").search(raw)
	var tags := raw.find(" [", lead.get_end())
	var found: Array[RegExMatch] = []
	for change: RegExMatch in StoryFormat.mood_change().search_all(raw.substr(0, tags if tags >= 0 else raw.length()), lead.get_end()):
		if change.get_start() < column:
			found.append(change)
	return found


# Gives the line under the caret [param mood], in one undo step: the mood of a customer line's part
# under the caret is replaced; an empty line gets "(mood) "; under a choice, an if or an else, a new line one tab deeper
# gets it; after set, a new line beside it; after the "==" line and its brief, a new first line.
func _set_mood(mood: StringName) -> void:
	if not _code.editable:
		return
	var row := _code.get_caret_line()
	var raw := _code.get_line(row)
	var depth := 0
	while depth < raw.length() and raw[depth] == "\t":
		depth += 1
	var tabs := raw.substr(0, depth)
	var body := raw.substr(depth)
	var said := "(%s) " % mood
	_code.begin_complex_operation()
	if body.strip_edges() == "":
		_code.set_line(row, tabs + said)
		_code.set_caret_column(_code.get_line(row).length())
	elif _is_said(row) and not _mood_changes_before(raw, _code.get_caret_column()).is_empty():
		var change: RegExMatch = _mood_changes_before(raw, _code.get_caret_column()).back()
		var column := _code.get_caret_column()
		var marker := "(%s)" % mood
		var old_end := change.get_start() + change.get_string(1).length() + 2
		_code.set_line(row, raw.substr(0, change.get_start()) + marker + raw.substr(old_end))
		_code.set_caret_column(column + marker.length() - (old_end - change.get_start()) if column >= old_end else mini(column, change.get_start() + marker.length()))
	elif _is_said(row):
		var old := RegEx.create_from_string("^\\([a-z0-9_]*\\)\\s*").search(body)
		var old_end := depth + (old.get_end() if old != null else 0)
		var column := _code.get_caret_column()
		_code.set_line(row, tabs + said + body.substr(old_end - depth))
		_code.set_caret_column(depth + said.length() if column <= old_end else column + depth + said.length() - old_end)
	else:
		var under := depth
		var kind := StoryFormat.line_kind(body)
		if body.begins_with("==") or body.begins_with("brief:"):
			under = 0
			if row + 1 < _code.get_line_count() and _code.get_line(row + 1).strip_edges().begins_with("brief:"):
				row += 1
		elif kind != StoryFormat.LineKind.SET:
			under = depth + 1
		var line := "\t".repeat(under) + said
		_code.insert_text("\n" + line, row, _code.get_line(row).length())
		_code.set_caret_line(row + 1)
		_code.set_caret_column(line.length())
	_code.end_complex_operation()
	_code.grab_focus()


func _insert_flag(flag: String) -> void:
	if not _code.editable:
		return
	_code.insert_text_at_caret(flag)
	_code.grab_focus()


func _moods() -> PackedStringArray:
	var moods := PackedStringArray()
	var person := _errand.customer.person if _errand != null and _errand.customer != null else null
	if person != null:
		for mood: StringName in person.portraits:
			moods.append(mood)
	if moods.is_empty():
		moods = LabUI.resource_names("res://voices/moods/")
	return moods


# --- The left column

func _fill_fields() -> void:
	_filling = true
	_remove_armed = false
	_remove.text = "Remove errand"
	var customer := _errand.customer
	var face := StoryLabBoard.portrait(customer, 72)
	_face_slot.remove_child(_face)
	_face.queue_free()
	_face = face
	_face_slot.add_child(_face)
	_name.text = customer.spoken_name() if customer != null else "No customer"
	_code_label.text = "%s   %s" % [_errand.code, _path.get_file()]
	_brief.text = _errand.brief
	_select_problem()
	for button: BaseButton in _computer.get_buttons():
		button.set_pressed_no_signal(button.get_index() == _errand.brings)  # no_signal bypasses the group
	_computer_hint.text = COMPUTER_HINTS[_errand.brings]
	_when.facts = flags
	_when.edit(_errand.when)
	_when_error.text = ""
	var moods: Dictionary[StringName, bool] = {}
	for mood: String in _moods():
		moods[StringName(mood)] = true
	_highlighter.moods = moods
	_icons.clear()
	_sidebar.show_person(customer)
	_show_problem()
	_filling = false


# Lists every problem of the week, the ones without repair mechanics marked, and selects the errand's.
func _fill_problem_picker() -> void:
	_problem.clear()
	_problem.add_item("No problem: no repair")
	_problem.set_item_metadata(0, &"")
	var ids: Array = problems.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for id: StringName in ids:
		_problem.add_item(String(id) + ("" if StoryProblemPanel.built(problems[id]) else "  (not built yet)"))
		_problem.set_item_metadata(_problem.item_count - 1, id)
	if _errand != null:
		_select_problem()


func _select_problem() -> void:
	_problem.select(0)
	for i: int in _problem.item_count:
		if _errand.problem != null and _problem.get_item_metadata(i) == _errand.problem.short_name:
			_problem.select(i)
	_edit_problem.disabled = _errand.problem == null
	_edit_problem.tooltip_text = "Edit this problem's post-it, symptoms and steps" if _errand.problem != null else "The errand has no problem"


func _show_problem() -> void:
	var problem := _errand.problem
	if problem == null:
		_problem_text.text = "No repair: the visit needs none."
		return
	var lines := PackedStringArray(["Post-it: " + (problem.perceived_issue if problem.perceived_issue != "" else "(empty)")])
	if not problem.symptoms.is_empty():
		lines.append("Symptoms: " + "; ".join(problem.symptoms))
	if not problem.hardware_steps.is_empty():
		lines.append("Hardware: " + "; ".join(problem.hardware_steps))
	if not problem.software_steps.is_empty():
		lines.append("Software: " + "; ".join(problem.software_steps))
	_problem_text.text = "\n".join(lines)


func _show_full_screen() -> void:
	if _full_screen == null:
		return
	_full_screen.text = "Exit full screen" if story_mode else "Full screen"
	_full_screen.icon = load("res://dev/story_lab/icons/%s.svg" % ("exit_full_screen" if story_mode else "full_screen"))
	_full_screen.tooltip_text = "Back to the week board (Esc)" if story_mode else "The errand fills the window, with this customer's other errands beside it. Esc comes back."


func _arm_remove() -> void:
	if not _remove_armed:
		_remove_armed = true
		_remove.text = "Remove: sure?"
		return
	remove_requested.emit(_path)


func _errand_row(errand_path: String, errand: Errand, open: bool) -> Button:
	var row := Button.new()
	row.name = errand_path.get_file().get_basename()
	row.toggle_mode = true
	row.button_pressed = open
	row.theme_type_variation = &"FlatButton"
	row.custom_minimum_size.y = 32
	var highlight := LabUI.box(Color(LabUI.ACCENT, 0.22), 8, 2)
	highlight.border_color = LabUI.ACCENT
	highlight.set_border_width_all(1)
	for state: String in ["pressed", "hover_pressed"]:
		row.add_theme_stylebox_override(state, highlight)
	row.tooltip_text = errand_path.get_file()
	row.pressed.connect(func() -> void:
		row.set_pressed_no_signal(true)
		errand_picked.emit(errand_path))
	var cells := HBoxContainer.new()
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 12
	cells.offset_right = -12
	cells.add_theme_constant_override("separation", 16)
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cells)
	var problem := String(errand.problem.short_name) if errand.problem != null else "no repair"
	for cell: Array in [["Day %d" % errand.day_number(), 56, LabUI.DIM], [errand.code, 44, LabUI.DIM], [problem, 0, LabUI.TEXT]]:
		var label := LabUI.label(cell[0], 14, cell[2])
		label.custom_minimum_size.x = cell[1]
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cells.add_child(label)
	return row


# --- Building

func _build() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_left())
	add_child(_right())
	_settle = Timer.new()
	_settle.one_shot = true
	_settle.wait_time = SETTLE_SECONDS
	_settle.timeout.connect(_apply_section)
	add_child(_settle)
	_field_settle = Timer.new()
	_field_settle.one_shot = true
	_field_settle.wait_time = SETTLE_SECONDS
	_field_settle.timeout.connect(_apply_fields)
	add_child(_field_settle)
	show_view("Graph")


func _left() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 560
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 14)
	scroll.add_child(inset)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	inset.add_child(box)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	box.add_child(who)
	_face_slot = CenterContainer.new()
	who.add_child(_face_slot)
	_face = Control.new()
	_face_slot.add_child(_face)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	who.add_child(names)
	_name = LabUI.label("", 24)
	names.add_child(_name)
	_code_label = LabUI.label("", 13, LabUI.DIM)
	names.add_child(_code_label)
	_remove = LabUI.button("Remove errand", _arm_remove, &"FlatButton")
	_remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(_remove)
	_errand_list = VBoxContainer.new()
	_errand_list.add_theme_constant_override("separation", 2)
	_errand_list.visible = story_mode
	box.add_child(_errand_list)
	box.add_child(LabUI.label("What this visit is for", 14, LabUI.DIM))
	_brief = TextEdit.new()
	_brief.custom_minimum_size.y = 96
	_brief.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_brief.placeholder_text = "The brief: what the visit must get across, in plain words. The game doesn't show it."
	_brief.text_changed.connect(func() -> void: _field_settle.start())
	box.add_child(_brief)
	box.add_child(LabUI.label("Problem", 14, LabUI.DIM))
	var picker := HBoxContainer.new()
	picker.add_theme_constant_override("separation", 8)
	box.add_child(picker)
	_problem = OptionButton.new()
	_problem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_problem.item_selected.connect(func(_i: int) -> void: _apply_fields())
	picker.add_child(_problem)
	_edit_problem = LabUI.button("Edit problem", func() -> void:
		if _errand != null and _errand.problem != null:
			edit_problem_requested.emit(_errand.problem.short_name))
	picker.add_child(_edit_problem)
	_fill_problem_picker()
	_problem_text = LabUI.label("", 13, LabUI.DIM)
	_problem_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_problem_text)
	box.add_child(LabUI.label("Computer", 14, LabUI.DIM))
	_computer = ButtonGroup.new()
	var computer := LabUI.segmented(PackedStringArray(["Leaves it", "None", "Shows it"]), _computer)
	for button: BaseButton in _computer.get_buttons():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggled.connect(func(on: bool) -> void:
			if on:
				_apply_fields())
	box.add_child(computer)
	_computer_hint = LabUI.label("", 13, LabUI.DIM)
	box.add_child(_computer_hint)
	var comes := LabUI.label("Comes when", 14, LabUI.DIM)
	comes.tooltip_text = "The errand comes only on these days, and only while these facts hold. With no fact, on every day, it always comes."
	comes.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(comes)
	_when = StoryConditionEditor.make(flags)
	_when.changed.connect(func(_condition: Condition) -> void:
		if not _filling:
			_apply_fields())
	box.add_child(_when)
	_when_error = LabUI.label("", 13, LabUI.BAD)
	_when_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_when_error)
	_header_error = LabUI.label("", 13, LabUI.BAD)
	_header_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_header_error)
	return panel


func _right() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	box.add_child(bar)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 0)
	_tab_group = ButtonGroup.new()
	bar.add_child(_tabs)
	var add := MenuButton.new()
	add.text = "+"
	add.tooltip_text = "Add a conversation"
	for trigger_name: String in TRIGGER_NAMES.values():
		add.get_popup().add_item(trigger_name)
	add.get_popup().id_pressed.connect(_add_conversation)
	bar.add_child(add)
	_remove_conversation = LabUI.button("Remove", _remove_shown_conversation, &"FlatButton")
	_remove_conversation.tooltip_text = "Remove this conversation from the errand"
	bar.add_child(_remove_conversation)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_views = ButtonGroup.new()
	var views := LabUI.segmented(PackedStringArray(["Graph", "Text"]), _views)
	for button: BaseButton in _views.get_buttons():
		button.custom_minimum_size.x = 80
		button.toggled.connect(func(on: bool) -> void:
			if on:
				show_view((button as Button).text))
	bar.add_child(views)
	_full_screen = LabUI.button("", func() -> void:
		if story_mode:
			timeline_requested.emit()
		else:
			story_requested.emit(_path))
	_show_full_screen()
	bar.add_child(_full_screen)
	_play_here = LabUI.button("Play in editor", func() -> void:
		save_now()
		play_in_editor_requested.emit(_errand, _shown_conversation(), null), &"AccentButton")
	bar.add_child(_play_here)
	_play = LabUI.button("Play in game", func() -> void:
		save_now()
		play_requested.emit(_errand, trigger()), &"AccentButton")
	bar.add_child(_play)
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_text_view = HBoxContainer.new()
	_text_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text_view.add_theme_constant_override("separation", 10)
	body.add_child(_text_view)
	var editor := VBoxContainer.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_view.add_child(editor)
	_code = CodeEdit.new()
	_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code.indent_wrapped_lines = true
	_code.gutters_draw_line_numbers = true
	_code.indent_use_spaces = false
	_code.indent_size = 4
	_code.indent_automatic = true
	_code.code_completion_enabled = true
	_code.code_completion_prefixes = ["(", " ", "[", ","]
	_code.add_theme_constant_override("line_spacing", 6)
	_highlighter = StoryHighlighter.new()
	_code.syntax_highlighter = _highlighter
	_code.text_changed.connect(func() -> void:
		_settle.start()
		_show_said())
	_code.caret_changed.connect(_show_said)
	_code.code_completion_requested.connect(_complete)
	_code.gui_input.connect(_on_code_input)
	editor.add_child(_code)
	_errors = ItemList.new()
	_errors.custom_minimum_size.y = 70
	_errors.add_theme_color_override("font_color", LabUI.BAD)
	_errors.visible = false
	_errors.item_clicked.connect(func(index: int, _at: Vector2, _button: int) -> void:
		var line: int = _errors.get_item_metadata(index)
		if line >= 0:
			_code.set_caret_line(line)
			_code.grab_focus())
	editor.add_child(_errors)
	_sidebar = StoryTextSidebar.new()
	_sidebar.mood_picked.connect(_set_mood)
	_sidebar.flag_picked.connect(_insert_flag)
	_sidebar.play_pressed.connect(_play_from_caret)
	_text_view.add_child(_sidebar)
	_graph_view = VBoxContainer.new()
	_graph_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(_graph_view)
	_header = StoryConversationHeader.make()
	_header.edited.connect(func() -> void:
		_apply(StoryFormat.write_errand(_errand), true)
		_keep_unfinished()
		_fill_tabs()
		for button: BaseButton in _tab_group.get_buttons():
			button.set_pressed_no_signal(button.get_index() == _tab))
	_graph_view.add_child(_header)
	_empty = CenterContainer.new()
	_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(_empty)
	var empty := VBoxContainer.new()
	empty.add_theme_constant_override("separation", 14)
	_empty.add_child(empty)
	var none := LabUI.label("No conversations yet", 20)
	none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_child(none)
	var adds := HBoxContainer.new()
	adds.add_theme_constant_override("separation", 10)
	empty.add_child(adds)
	for i: int in TRIGGER_NAMES.size():
		adds.add_child(LabUI.button("+  " + TRIGGER_NAMES.values()[i], _add_conversation.bind(i)))
	return panel
