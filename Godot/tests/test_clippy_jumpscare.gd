extends "res://tests/test.gd"
## The Clippy scare waits until Clippy is gone from every computer. Then a look left flickers the
## storage lamp, shows the silhouette in one flash, and holds the player out of the storage room, but
## not from turning, until the lamp stays on; then it is done and the door opens again.

var _main: Node


func run() -> void:
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	var shop: Node = _main.get_node("%Shop")
	var lamp: OmniLight3D = shop.find_child("Storage", true, false).find_child("Light", false, false).get_node(^"Light")
	var silhouette: Sprite3D = _scare().get_node("%Silhouette")
	var door: Hotspot = shop.find_child("StorageDoor", true, false)
	game.restore({"day": 6, "phase": "CLOSED", "view": "Main", "flags": {"sign_clippy_jumpscare": 1}})
	await process_frame

	game.go_to_view(&"Left")
	await create_timer(3.0).timeout
	check("with Clippy still on the computers, a look left starts nothing", [_scare().call(&"busy"), lamp.visible, game.flag(&"sign_clippy_jumpscare")], [false, true, 1])

	game.go_to_view(&"Main")
	game.set_flag(&"sign_no_clippy")
	game.go_to_view(&"Left")
	await process_frame
	check("once Clippy is gone, a look left starts it", _scare().call(&"busy"), true)
	_press(&"look_up")
	door.clicked.emit(door)
	check("Up and the door don't enter the storage room", game.view, &"Left")

	var flickered := false
	var seen := false
	while _scare().call(&"busy") and not flickered:
		await process_frame
		flickered = not lamp.visible
	_press(&"turn_right")
	check("turning works during it", game.view, &"Main")
	_press(&"turn_left")
	check("and back", game.view, &"Left")
	while _scare().call(&"busy"):
		seen = seen or silhouette.visible
		await process_frame
	check("the lamp flickered and the silhouette showed", [flickered, seen], [true, true])
	check("then the lamp stays on, the silhouette is gone, and it is done", [lamp.visible, silhouette.visible, game.flag(&"sign_clippy_jumpscare")], [true, false, 2])
	door.clicked.emit(door)
	check("the door opens again", game.view, &"Storage")


# Typed Node: the test can't name CorruptionSign, whose script reaches the Game autoload.
func _scare() -> Node:
	for node: Node in get_nodes_in_group(&"corruption_signs"):
		if node.call(&"id") == &"clippy_jumpscare":
			return node
	return null


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
