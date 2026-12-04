extends "res://tests/test.gd"
## Day 1's tutorial (the middle manager, who comes before opening): main holds his talk while
## talk_held is set, as the loading screen does until its zoom is part way; then the box starts with
## his first line and the Skip tutorial button shows. Skip plays his skip conversation, which asks
## whether the player is sure: "No" goes back to the line where they clicked Skip, "I'm sure" jumps to
## where the tutorial leaves the player: nobody in, the shop CLOSED and ready to open, no walk out. A
## visitor without a skip conversation is skipped at once.

const FIRST_LINE: String = "...so as mentioned I'm off for vacation. I'll need you to mind the store for me until I'm back."
const LOOK_RIGHT_LINE: String = "You find it over there on your right, in the office area."
const ASK_LINE: String = "You think you're special and don't need my instructions? Suit yourself.."
const SURE: String = "> I'm sure - I've got this."
const NOT_SURE: String = "> No, I changed my mind: Please teach me all you know, Sensei!"

var _box: Control


func run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.set(&"talk_held", true)
	root.add_child(main)
	await process_frame
	_box = main.get_node("%DialogueOverlay")
	var calling: Control = main.get_node("%CustomerCalling")
	var skip: Button = main.get_node("%SkipTutorial")
	check("held: he is in and talking, but no box, no call-out and no Skip yet",
		[game.phase, game.visitor_state, game.can_skip_before_opening(), _box.visible, calling.visible, skip.visible],
		[game.Phase.CLOSED, game.VisitorState.TALKING, true, false, false, false])

	main.set(&"talk_held", false)
	await process_frame
	check("let go: the box starts at his first line, and Skip shows", [_box.visible, _said(), skip.visible], [true, FIRST_LINE, true])

	for i: int in 40:
		if (calling.get_node("%Line") as Label).text == LOOK_RIGHT_LINE and calling.visible:
			break
		(_box.get_node("%LineLabel") as TypedLabel).finish()
		_box.call(&"_on_click", _left_click())
		await process_frame
	check("a look has turned the player to the work computer", [game.view, _box.visible], [&"Right", false])

	var jump: int = game.jump
	skip.pressed.emit()
	await process_frame
	check("Skip turns the player to him, and he asks in the box whether they are sure; Skip hides",
		[game.view, _box.visible, _said(), skip.visible, game.conversation.trigger, game.interrupted.id, game.jump],
		[&"Main", true, ASK_LINE, false, Conversation.Trigger.SKIP, &"0101/drop-off/1", jump])
	await _click_to_choices()
	check("the player can say they're sure, or not", _choices().map(func(b: Button) -> String: return b.text), [SURE, NOT_SURE])

	_choices()[1].pressed.emit()
	await create_timer(0.5).timeout
	check("not sure: the tutorial goes on at the line where they clicked Skip, with its look",
		[game.conversation.id, game.interrupted, game.visitor_state, game.view, _box.call(&"place").text, skip.visible],
		[&"0101/drop-off/1", null, game.VisitorState.TALKING, &"Right", LOOK_RIGHT_LINE, true])

	skip.pressed.emit()
	await process_frame
	check("Skip asks again", [_said(), game.conversation.trigger], [ASK_LINE, Conversation.Trigger.SKIP])
	await _click_to_choices()
	_choices()[0].pressed.emit()
	await create_timer(0.5).timeout
	check("sure: nobody in, the shop ready to open, by a jump", [game.visitor, game.visitor_state, game.phase, game.can_open(), game.jump == jump + 1, game.interrupted],
		[null, game.VisitorState.NONE, game.Phase.CLOSED, true, true, null])
	check("the box and Skip are gone; the tutorial counts as seen", [_box.visible, skip.visible, game.seen.has("0101/drop-off/1"), game.arrivals], [false, false, true, 1])
	check("nothing to skip any more", game.can_skip_before_opening(), false)
	game.skip_before_opening()
	check("a second skip changes nothing", game.jump, jump + 1)

	game.open_shop()
	tick(game.day.first_wait_seconds.y + 0.1)
	check("after opening, the day's second errand comes", [game.phase, game.arrivals, game.errand.code], [game.Phase.OPEN, 2, "0102"])
	check("Skip stays hidden on a drop-off after opening", skip.visible, false)
	main.queue_free()
	await process_frame

	var plain := make_day(1, [[load("res://customers/skater_bro.tres"), null]])
	plain.errands[0].before_opening = true
	plain.errands[0].brings = Errand.Brings.NOTHING
	game.start_day(plain)
	jump = game.jump
	check("a visitor before opening without a skip conversation talks, and can be skipped", [game.visitor_state, game.can_skip_before_opening()], [game.VisitorState.TALKING, true])
	game.skip_before_opening()
	check("without a skip conversation, Skip skips at once", [game.visitor, game.interrupted, game.jump, game.can_open()], [null, null, jump + 1, true])


func _click_to_choices() -> void:
	for i: int in 10:
		if not _choices().is_empty():
			return
		(_box.get_node("%LineLabel") as TypedLabel).finish()
		_box.call(&"_on_click", _left_click())
		await process_frame
	check("the choices show", _choices().is_empty(), false)


func _said() -> String:
	var line: DialogueLine = _box.call(&"shown_line")
	return line.text if line != null else ""


func _choices() -> Array[Button]:
	var found: Array[Button] = []
	for node: Node in _box.get_node("%Choices").get_children():
		if node is Button and not node.is_queued_for_deletion():
			found.append(node)
	return found


func _left_click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click
