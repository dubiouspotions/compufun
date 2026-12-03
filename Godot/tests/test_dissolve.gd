extends "res://tests/test.gd"
## A conversation tagged [dissolve] (the Young Entrepreneur's day-7 visit, 0702): when it ends, the
## visitor falls apart into cubes where he stands instead of walking out, and is gone once they are.
## On another day he walks out.

var _main: Node
var _shop: Node


func run() -> void:
	var text := "customer: young_entrepreneur\n\n== drop-off [dissolve]\n(neutral) Hi.\n"
	var parsed := StoryFormat.parse_errand(text, "res://story/errands/0702_young_entrepreneur.errand")
	check("[dissolve] parses", [parsed.errors, (parsed.value as Errand).conversations[0].dissolve], [PackedStringArray(), true])
	check("and writes back the same", StoryFormat.write_errand(parsed.value as Errand), text)

	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	_shop = _main.get_node("%Shop")

	await _visit(_errand(7, "0702"))
	check("on day 7 his conversation dissolves", game.conversation.dissolve, true)
	game.dialogue_finished()
	await create_timer(0.2).timeout
	check("he falls apart where he stands, without walking: hidden, cubes in his place, out of the door", [_body().visible, _cubes().size(),
			(_shop.get_node("%CustomerFollow") as PathFollow3D).progress_ratio, game.visitor_state], [false, 1, 1.0, game.VisitorState.OUTSIDE])
	check("the cubes are many, as many as his pixels", (_cubes()[0] as MultiMeshInstance3D).multimesh.instance_count > 200, true)
	await create_timer(3.0).timeout
	check("once the cubes are gone, so is he", [_cubes().size(), game.visitor_state, game.visitor], [0, game.VisitorState.NONE, null])

	await _visit(_errand(6, "0601"))
	check("on day 6 his conversation doesn't dissolve", game.conversation.dissolve, false)
	game.dialogue_finished()
	await create_timer(1.0).timeout
	check("he walks out", [_body().visible, _cubes().size(), game.visitor_state, (_shop.get_node("%CustomerFollow") as PathFollow3D).progress_ratio < 1.0],
			[true, 0, game.VisitorState.WALKING_OUT, true])
	_main.queue_free()


# Brings in the customer of [param errand] on its day, at the counter and talking.
func _visit(errand: Errand) -> void:
	var day := make_day(int(errand.code.substr(0, 2)), [[errand.customer, errand.problem, errand.conversations]])
	day.errands[0].brings = errand.brings
	game.start_day(day)
	game.open_shop()
	tick(1.0)
	await process_frame
	_shop.call(&"skip_walk")
	await process_frame
	check("%s talks" % errand.code, [game.visitor_state, game.view], [game.VisitorState.TALKING, &"Main"])


func _errand(day: int, code: String) -> Errand:
	for errand: Errand in game.day_of(day).errands:
		if errand.code == code and errand.customer.resource_path.ends_with("young_entrepreneur.tres"):
			return errand
	push_error("test_dissolve: day %d has no errand %s of young_entrepreneur.tres" % [day, code])
	return null


func _body() -> Node3D:
	return _shop.get_node("%CustomerBody")


func _cubes() -> Array[Node]:
	return _shop.find_children("*", "MultiMeshInstance3D", false, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
