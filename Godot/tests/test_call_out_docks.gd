extends "res://tests/test.gd"
## In a view whose middle is a monitor (the Screen View, the Workview, CompuFunDB), a waiting
## customer's call-out docks along the bottom edge, in one row and clear of the open screen and the
## Back button; in a room view it stands at the edge toward the customer, the name above the line.

const STATE := {"day": 1, "arrivals": 3, "view": "Screen", "focus_slot": 0, "connected_slot": 0,
	"visitor": "res://customers/retired_accountant.tres", "visit": "DROP_OFF", "visitor_state": "TALKING",
	"jobs": [{"errand": "0102_skater_bro", "slot": 0, "powered": true}]}

var _calling: Control


func run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	_calling = main.get_node("%CustomerCalling")
	var rows: BoxContainer = _calling.get_node("Text")
	var back: Control = main.get_node("%ViewNav").get("_back")
	check("restore the old dude waiting while the player is at the bench screen", game.restore(STATE), "")
	await _until_calling()
	var screen_view: Control = main.get_node("%ScreenView")
	var box := _calling.get_global_rect()
	var bottom := _calling.get_viewport_rect().size.y
	check("in the Screen View it docks at the bottom, in one row", [box.end.y > bottom - 20.0, rows.vertical], [true, false])
	check("clear of the open screen and the Back button", [screen_view.call(&"open_rect").has_area(), box.intersects(screen_view.call(&"open_rect")), box.intersects(back.get_global_rect())], [true, false, false])

	for view: StringName in [&"Workview", &"CompuFunDB"]:
		game.go_to_view(view)
		await _until_calling()
		box = _calling.get_global_rect()
		check("in %s it docks at the bottom, clear of the Back button" % view, [box.end.y > bottom - 20.0, rows.vertical, box.intersects(back.get_global_rect())], [true, false, false])

	game.go_to_view(&"Left")
	await _until_calling()
	check("in the Left view the name is above the line again, away from the bottom", [rows.vertical, _calling.get_global_rect().end.y < bottom - 100.0], [true, true])
	main.queue_free()
	await process_frame


# Waits for the box to show a call-out in the current view: the next line, at most 15 s.
func _until_calling() -> void:
	await create_timer(0.5).timeout
	var waited := 0.0
	while not _calling.visible and waited < 15.0:
		await create_timer(0.25).timeout
		waited += 0.25
	await process_frame
