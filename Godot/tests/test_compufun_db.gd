extends "res://tests/test.gd"
## CompuFunDB: a symptom picked lists its causes' checks and the causes; a ticked no: rules a cause
## out; F prints the picked cause's fix. A click or Enter on a possible cause opens its fix box, whose
## PRINT prints it; a page prints in the background, its progress in the status line. One cause left
## or a ticked check nudges the player to print. The search survives a snapshot and a restore. With
## filter_search, the default, SEARCH lists every symptom and narrows the list as the player types;
## off, it searches on Enter. A click outside SEARCH's field stops the letters typing into it, until
## a click on the field.

## CompuFunDB.Column, which a test can't name: CompuFunDB names the Game autoload.
const CHECKS: int = 1
const CAUSES: int = 2


func run() -> void:
	check("a fresh day, CompuFunDB on", game.restore({"day": 1, "db_day": 1}), "")
	var db: Control = load("res://compufun_db/compufun_db.tscn").instantiate()  # untyped: CompuFunDB names Game
	db.set("hdd_seek", null)
	db.set("search_seconds", Vector2.ZERO)
	db.set("hit_seconds", Vector2.ZERO)
	root.add_child(db)
	await process_frame
	check("the search filters by default", db.get("filter_search"), true)
	db.set("filter_search", false)
	check("a keyword finds its symptom", db.call("_found", "audio"), PackedStringArray(["No sound"]))
	for letter: String in "restarts":
		var key := InputEventKey.new()
		key.unicode = letter.unicode_at(0)
		key.pressed = true
		db.call("_on_key", key)
	_press(db, KEY_ENTER)
	_press(db, KEY_ENTER)
	check("unfiltered, Enter searches, Enter picks", [game.db_search.query, db.get("_column")], ["Restarts by itself", CHECKS])
	check("its causes; the dust and the hamster are one", _texts(db, CAUSES), ["Faulty graphics card", "Bad RAM module", "Failing hard drive", "Faulty CPU fan"])

	game.mark_check("Windows starts", true)
	check("a ticked no: rules out its causes", _possible(db), [true, false, true, true])
	game.mark_check("Freezes with a buzz after the desktop appears", true)
	check("and no others", _possible(db), [false, false, false, true])

	check("restore the snapshot", game.restore(game.snapshot()), "")
	check("the search survives", [game.db_search.query, game.db_search.ticked_checks.size()], ["Restarts by itself", 2])
	check("one cause left nudges the player to print", [db.call("_nudging"), db.call("_status_text")], [true, "F prints the fix"])

	var printer: Node3D = load("res://props/printer.tscn").instantiate()
	printer.add_to_group(&"printer")
	root.add_child(printer)
	_press(db, KEY_RIGHT)
	_press(db, KEY_F)
	var page: PackedStringArray = printer.get("_lines")
	check("F prints the picked cause's fix", [page[5], "\n".join(page).contains("4. Connect it, switch")], ["Faulty CPU fan", true])
	check("printing ends the nudge", db.call("_nudging"), false)

	_click(db, Vector2i(60, 4))  # Faulty graphics card, ruled out
	check("a click on a ruled-out cause opens no fix box", db.get("_fix_box"), null)
	_click(db, Vector2i(60, 7))  # Faulty CPU fan
	var box: Problem = db.get("_fix_box")
	var steps: String = "\n".join(db.call("_fix_box_lines", box)) if box != null else ""
	check("a click on a possible cause opens its fix box", [box.cause_name() if box != null else null, steps.contains("4. Connect it, switch")], ["Faulty CPU fan", true])
	_press(db, KEY_ESCAPE)
	check("Esc closes it", db.get("_fix_box"), null)
	_press(db, KEY_ENTER)
	check("Enter on the cause opens it", db.get("_fix_box") == box, true)
	printer.call("print_page", PackedStringArray(["an old page"]))
	_click(db, db.call("_box_button_cells")[0])
	page = printer.get("_lines")
	check("[ PRINT ] prints its fix and closes the box", [page[5], db.get("_fix_box")], ["Faulty CPU fan", null])
	check("the status line shows how far the page is", (db.call("_status_text") as String).begins_with("Printing on LPT1... "), true)
	_press(db, KEY_LEFT)
	check("the database answers while it prints", [db.get("_column"), printer.call("progress") >= 0.0], [CHECKS, true])
	for i: int in 60 * 60:
		if printer.call("progress") < 0.0:
			break
		await process_frame
	await process_frame
	check("then says it printed", db.call("_status_text"), "Printed.")
	printer.queue_free()

	_click(db, Vector2i(10, 2))  # the field
	db.call("_type", "")
	db.set("filter_search", true)
	var every: Array = _texts(db, 0)
	check("filtering, an empty SEARCH lists every symptom", [every.size(), every.size() > 3], [(db.get("_symptoms") as PackedStringArray).size(), true])
	for letter: String in "audio":
		var key := InputEventKey.new()
		key.unicode = letter.unicode_at(0)
		key.pressed = true
		db.call("_on_key", key)
	check("typing narrows the list at once, and clears the last search", [_texts(db, 0), db.get("_searching"), _texts(db, CAUSES)], [["No sound"], false, []])
	_press(db, KEY_ENTER)
	check("Enter picks", [game.db_search.query, db.get("_column")], ["No sound", CHECKS])
	check("several causes and no ticks: no nudge", [_texts(db, CAUSES).size() > 1, db.call("_nudging")], [true, false])

	for query: String in ["computer doesn't start", "won't start", "doesn't boot"]:
		var found: PackedStringArray = db.call("_found", query)
		check("'%s' finds both start-up symptoms" % query, ["No picture at all", "Stops before Windows starts"].filter(func(s: String) -> bool: return s in found).size(), 2)
	db.set("_column", 0)
	db.call("_type", "")
	for letter: String in "computer doesn't start":
		_letter(db, letter)
	_press(db, KEY_ENTER)
	check("Hat Guy's mixed-up parts are a cause of a computer that doesn't start", "Parts in the wrong places" in _texts(db, CAUSES), true)
	db.set("_column", 0)
	db.call("_type", "")
	for letter: String in "no picture":
		_letter(db, letter)
	_press(db, KEY_ENTER)
	check("a symptom with one cause nudges at once", [_texts(db, CAUSES), db.call("_nudging")], [["Parts in the wrong places"], true])

	db.set("_column", 0)
	db.call("_type", "")
	_click(db, Vector2i(10, 20))  # below the list
	_letter(db, "p")
	check("after a click outside the field, letters don't type", [db.get("_typed"), _texts(db, 0).size()], ["", (db.get("_symptoms") as PackedStringArray).size()])
	_click(db, Vector2i(10, 2))  # the field
	_letter(db, "p")
	check("a click on the field takes the letters again", db.get("_typed"), "p")
	db.queue_free()


func _possible(db: Control) -> Array:
	return db.call("_entries", CAUSES).map(func(entry: Dictionary) -> bool: return entry.pick)


func _texts(db: Control, column: int) -> Array:
	return db.call("_entries", column).map(func(entry: Dictionary) -> String: return entry.text)


func _letter(db: Control, letter: String) -> void:
	var key := InputEventKey.new()
	key.unicode = letter.unicode_at(0)
	key.pressed = true
	db.call("_on_key", key)


func _click(db: Control, cell: Vector2i) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = (Vector2(cell) + Vector2(0.5, 0.5)) * Vector2(8, 16)
	db.call("_on_click", event)


func _press(db: Control, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	db.call("_on_key", event)
