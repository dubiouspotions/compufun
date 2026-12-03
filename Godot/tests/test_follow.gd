extends "res://tests/test.gd"
## A conversation tagged [follow] (the Young Entrepreneur's day-7 visit, 0702): the view never turns by
## itself; when the player turns left or right, a copy of the visitor stands in front of them there,
## and the conversation goes on in the dialogue box. When it ends, the view turns back to Main, every
## copy goes, and the visitor leaves.

var _main: Node
var _shop: Node
var _box: Control


func run() -> void:
	_the_format()
	var errand := _young_entrepreneur()
	check("his day-7 drop-off follows the player, and none of its lines looks away", [errand.conversations[0].follow,
			errand.conversations[0].all_lines().filter(func(l: DialogueLine) -> bool: return l.look != &"").size()], [true, 0])

	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	_shop = _main.get_node("%Shop")
	_box = _main.get_node("%DialogueOverlay")
	check("no copy stands before anyone comes", (_shop.call(&"followers") as Array).size(), 0)
	var day := make_day(7, [[errand.customer, errand.problem, errand.conversations]])
	day.errands[0].brings = errand.brings
	game.start_day(day)
	game.open_shop()
	tick(1.0)
	await process_frame
	_shop.call(&"skip_walk")
	await process_frame
	check("he talks in the box, facing the player", [game.visitor_state, game.view, _box.visible], [game.VisitorState.TALKING, &"Main", true])

	for view: StringName in _shop.call(&"follow_views"):
		game.go_to_view(view)
		await process_frame
		check("turned to %s, the box stays" % view, [game.view, _box.visible], [view, true])
		check("a copy of him stands in front of the player in %s, facing them, as far away as at the counter" % view, _stands_in(view), true)
	game.go_to_view(&"Main")
	await process_frame

	await _click_until_choices()
	_pick("My Os?")
	await _click_until_choices()
	_pick("Are you ok?")
	await _click_until_choices()
	check("the line that once looked left keeps the view", [game.view, _box.visible], [&"Main", true])

	game.go_to_view(&"Left")
	await process_frame
	_pick("Are you alright?")
	await create_timer(1.0).timeout
	check("when it ends, the view turns back to Main, the copies go and he leaves", [game.view, (_shop.call(&"followers") as Array).size(),
			game.visitor_state in [game.VisitorState.WALKING_OUT, game.VisitorState.OUTSIDE], _box.visible], [&"Main", 0, true, false])
	_main.queue_free()


func _the_format() -> void:
	var text := "customer: young_entrepreneur\n\n== drop-off [effect cambion_glitch] [follow]\n(neutral) Hi.\n"
	var parsed := StoryFormat.parse_errand(text, "res://story/errands/0702_young_entrepreneur.errand")
	check("[follow] parses", [parsed.errors, (parsed.value as Errand).conversations[0].follow], [PackedStringArray(), true])
	check("and writes back the same", StoryFormat.write_errand(parsed.value as Errand), text)


func _young_entrepreneur() -> Errand:
	for errand: Errand in game.day_of(7).errands:
		if errand.code == "0702" and errand.customer.resource_path.ends_with("young_entrepreneur.tres"):
			return errand
	push_error("test_follow: day 7 has no errand 0702 of young_entrepreneur.tres")
	return null


# True when a visible copy stands in [param view] where the visitor stands from the Main view: in
# front of the eye at the same distance, facing it.
func _stands_in(view: StringName) -> bool:
	var marker: Node3D = _shop.call(&"view_marker", view)
	var main: Node3D = _shop.call(&"view_marker", &"Main")
	var at_counter := (_body().global_position - main.global_position) * Vector3(1, 0, 1)
	for copy: Node3D in _shop.call(&"followers"):
		var to_copy := (copy.global_position - marker.global_position) * Vector3(1, 0, 1)
		var ahead := to_copy.normalized().dot((-marker.global_basis.z * Vector3(1, 0, 1)).normalized())
		var facing := (-copy.global_basis.z).dot(-to_copy.normalized())
		if ahead > 0.95 and facing > 0.95 and is_equal_approx(to_copy.length(), at_counter.length()):
			return true
	return false


func _body() -> Node3D:
	return _shop.get_node("%CustomerBody")


# Clicks through the box, a line at a time, until the choices show.
func _click_until_choices() -> void:
	for i: int in 40:
		if not _choices().is_empty():
			return
		(_box.get_node("%LineLabel") as TypedLabel).finish()
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		_box.call(&"_on_click", click)
		await process_frame
	check("the box reaches its choices", _choices().size() > 0, true)


# Picks the choice whose text starts with [param text], at once.
func _pick(text: String) -> void:
	for button: Button in _choices():
		if button.text.begins_with("> " + text):
			_box.set(&"choice_fade_seconds", 0.0)
			button.pressed.emit()
			return
	check("a choice starts with \"%s\"" % text, _choices().map(func(b: Button) -> String: return b.text), [])


func _choices() -> Array[Button]:
	var found: Array[Button] = []
	for node: Node in _box.get_node("%Choices").get_children():
		if node is Button and not node.is_queued_for_deletion():
			found.append(node)
	return found
