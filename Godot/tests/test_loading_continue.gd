extends "res://tests/test.gd"
## With a checkpoint there, the loading screen waits under the logo for Continue or New game;
## Continue starts main.tscn on the checkpoint's day instead of day 1. A checkpoint that doesn't load
## says why, and only New game stays.

const SAVE_GAME_PATH := "res://save_game.gd"  # loaded at run time: it names the Game autoload


func run() -> void:
	var save_game: GDScript = load(SAVE_GAME_PATH)
	check("day 3's morning restores", game.restore({"day": 3, "phase": "CLOSED"}), "")
	check("its checkpoint writes", save_game.call(&"write"), "")
	game.reboot()

	var script := GDScript.new()
	script.source_code = "extends Node\nvar resumed: bool = false\n"
	if script.reload() != OK:
		check("the stand-in game's script compiles", false, true)
		return
	var stand_in := Node.new()
	stand_in.set_script(script)
	var packed := PackedScene.new()
	packed.pack(stand_in)
	var screen: CanvasLayer = (load("res://ui/loading_screen.tscn") as PackedScene).instantiate()
	screen.set(&"reveal_game", false)  # main.tscn doesn't load on a thread under -s; the test reveals a stand-in
	root.add_child(screen)
	await process_frame
	var choice: Control = screen.get_node("%Choice")
	var go_on: Button = screen.get_node("%Continue")
	screen.call(&"_ask_continue")
	check("the screen asks", [choice.visible, go_on.visible, go_on.text, screen.get(&"_picked")], [true, true, "Continue (day 3)", false])
	go_on.pressed.emit()
	check("Continue puts day 3 into Game", [game.day_number, screen.get(&"_picked"), choice.visible], [3, true, false])
	screen.call(&"_reveal", packed)
	check("and tells the game that it goes on", current_scene.get(&"resumed"), true)
	current_scene.queue_free()
	screen.queue_free()
	await process_frame

	var main: Node = load("res://main.tscn").instantiate()
	main.set(&"resumed", true)
	root.add_child(main)
	for i in 10:
		await process_frame
	check("Main goes on from the checkpoint's day", game.day_number, 3)
	main.queue_free()
	await process_frame

	var bad := FileAccess.open(save_game.get(&"path"), FileAccess.WRITE)
	bad.store_string("not a checkpoint")
	bad.close()
	var broken: CanvasLayer = (load("res://ui/loading_screen.tscn") as PackedScene).instantiate()
	broken.set(&"reveal_game", false)
	root.add_child(broken)
	await process_frame
	broken.call(&"_ask_continue")
	check("a checkpoint that doesn't load says why, and leaves New game", [broken.get_node("%Continue").visible, broken.get_node("%NewGame").visible,
			(broken.get_node("%Status") as Label).text.contains("not a saved game")], [false, true, true])
	broken.queue_free()
	await process_frame
