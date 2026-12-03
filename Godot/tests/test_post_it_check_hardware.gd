extends "res://tests/test.gd"
## The hat guy's empty super computer (Problem.empty_case): once the player has seen its desktop on
## the bench screen, its post-it shows the exclamation mark and "Check hardware" until the side panel
## comes off; then it is gone, and "Needs testing" follows as usual. Other post-its never show it.


func run() -> void:
	var post_it: Node3D = (load("res://props/post_it_3d.tscn") as PackedScene).instantiate()  # untyped: both scripts name Game, which -s scripts can't compile
	var label: Control = (load("res://ui/post_it_label.tscn") as PackedScene).instantiate()
	root.add_child(post_it)
	root.add_child(label)
	var mark: Node3D = post_it.get_node("%Testing")
	var text_3d: Label3D = post_it.get_node("%CheckHardwareText")
	var testing_3d: Label3D = post_it.get_node("%TestingText")
	var check_label: Label = label.get_node("%CheckHardware")
	var testing_label: Label = label.get_node("%Testing")
	var shows := func(job: Job) -> Array:
		post_it.set("job", job)
		label.set("job", job)
		return [mark, text_3d, check_label, testing_3d, testing_label].map(func(node: Node) -> bool: return node.is_visible_in_tree())
	const CHECK := [true, true, true, false, false]
	const NOTHING := [false, false, false, false, false]

	check("restore day 7's super computer", game.restore({"day": 7, "jobs": [{"errand": "0701_hat_guy", "slot": 0}]}), "")
	var job: Job = game.jobs[0]
	check("desktop not seen: no Check hardware", shows.call(job), NOTHING)
	game.set_desktop_seen(job)
	check("desktop seen: the mark and Check hardware", shows.call(job), CHECK)
	check("it reads Check hardware", [text_3d.text, check_label.text.replace("\n", " ")], ["Check hardware", "Check hardware"])
	check("a restore keeps it", game.restore(game.snapshot()), "")
	job = game.jobs[0]
	check("restored: Check hardware", shows.call(job), CHECK)

	game.focus_job(job)
	game.go_to_view(&"Workview")
	game.lay_down(job)
	for i: int in Job.PANEL_SCREWS:
		game.turn_screw(job, i)
	check("open the case", game.open_case(job, true), true)
	check("open: Check hardware is gone", shows.call(job), NOTHING)
	game.open_case(job, false)
	for i: int in Job.PANEL_SCREWS:
		game.turn_screw(job, i)
	check("closed and screwed: Needs testing instead", shows.call(job), [true, false, false, true, true])

	check("restore another computer", game.restore({"day": 1, "jobs": [{"customer": "res://customers/skater_bro.tres", "problem": "dust_overheat", "slot": 0}]}), "")
	game.set_desktop_seen(game.jobs[0])
	check("another problem's post-it never shows it", shows.call(game.jobs[0]), NOTHING)
	post_it.free()
	label.free()
	await _check_bench_screen()


# The bench screen reports the desktop once it is up on the connected computer, and not on another.
func _check_bench_screen() -> void:
	check("restore two running computers, the cable on slot 0", game.restore({"day": 7, "phase": "OPEN", "connected_slot": 0, "jobs": [
		{"errand": "0701_hat_guy", "slot": 0, "powered": true, "skips_boot": true},
		{"customer": "res://customers/skater_bro.tres", "problem": "dust_overheat", "slot": 1, "powered": true, "skips_boot": true}]}), "")
	var bench: Control = (load("res://ui/bench_screen.tscn") as PackedScene).instantiate()
	root.add_child(bench)
	for frame: int in 30:
		await process_frame
	check("the connected computer's desktop is seen, the other's not", [game.jobs[0].desktop_seen, game.jobs[1].desktop_seen], [true, false])
	bench.queue_free()
	await process_frame
