extends "res://tests/test.gd"
## Loading in steps (the web build, which has no threads) loads the game scene's dependencies over
## several frames, the outline drawing in with them, before it requests the scene.

const SCENE := "res://props/wall_shelf.tscn"


func run() -> void:
	var screen: CanvasLayer = (load("res://ui/loading_screen.tscn") as PackedScene).instantiate()
	screen.set(&"load_in_steps", true)
	screen.set(&"step_msec", 0)  # one step a frame
	screen.set(&"game_scene", SCENE)
	root.add_child(screen)
	var logo: ShaderMaterial = (screen.get_node("%Logo") as Control).material
	var progress: Array[float] = []
	while not screen.get(&"_requested") and progress.size() < 1000:
		await process_frame
		progress.append(logo.get_shader_parameter("outline_progress"))
	screen.set_process(false)
	var rising := true
	for i in range(1, progress.size()):
		rising = rising and progress[i] > progress[i - 1]
	check("the outline draws in over several frames, rising each frame, to the end", [progress.size() > 2, rising, progress[-1]], [true, true, 1.0])
	while ResourceLoader.load_threaded_get_status(SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await process_frame  # a quit while the load runs crashes Godot (docs/gotchas.md)
	check("the scene loads after its steps", ResourceLoader.load_threaded_get(SCENE) is PackedScene, true)
	screen.queue_free()
	await process_frame
