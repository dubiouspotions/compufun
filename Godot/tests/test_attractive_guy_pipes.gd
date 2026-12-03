extends "res://tests/test.gd"
## Attractive Guy's errand (0402, problem screensaver): on his computer, Display > Screen Saver
## previews 3D Pipes, and only applying 3D Pipes fixes his problem.

const STATE := {"day": 4, "view": "Screen", "focus_slot": 0, "connected_slot": 0,
	"jobs": [{"errand": "0402_attractive_guy", "slot": 0, "powered": true}]}


func run() -> void:
	var bench: Control = load("res://ui/bench_screen.tscn").instantiate()
	root.add_child(bench)
	await process_frame
	check("restore his computer on the bench", game.restore(STATE), "")
	var job: Job = game.jobs[0]
	await process_frame
	var win95: Control = bench._desktops.get(job)
	(win95.get("_boot") as Node).finished.emit()
	var setup: Win95Setup = game.running_setup(job)
	check("his problem is the screensaver, and broken", [job.problem.short_name, job.software_fixed], [&"screensaver", false])

	var sheet: Control = (load("res://win95/applets/display.tres") as Applet).sheet.instantiate()
	win95.get_node("Desktop").add_child(sheet)
	var page: Node = sheet.find_child("Screen Saver", true, false)
	var apply_button: Button = sheet.get_node("%Apply")
	choose(page, "Mystify Your Mind")
	apply_button.pressed.emit()
	check("another screensaver leaves it broken", [setup.screensaver, job.software_fixed], ["Mystify Your Mind", false])

	choose(page, "3D Pipes")
	(page.get_node("Preview") as Button).pressed.emit()
	var saver: Control = win95.get_child(win95.get_child_count() - 1)
	check("Preview plays 3D Pipes over his screen", saver.get_script(), load("res://win95/savers/3d_pipes.gd"))
	await create_timer(1.0).timeout
	check("and pipes grow", saver.call(&"segment_count") > 0, true)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	saver.call(&"_gui_input", key)
	await process_frame
	check("a key ends the preview", is_instance_valid(saver), false)

	apply_button.pressed.emit()
	check("Apply sets 3D Pipes and his problem reads fixed", [setup.screensaver, job.software_fixed, job.fixed], ["3D Pipes", true, true])
	bench.queue_free()
	await process_frame


func choose(page: Node, saver_name: String) -> void:
	var list: OptionButton = page.get_node("Saver")
	var row: int = Array(page.get("savers")).find(saver_name) + 1
	if row == 0:
		push_error("no %s in the screensaver list" % saver_name)
	list.select(row)
	list.item_selected.emit(row)
