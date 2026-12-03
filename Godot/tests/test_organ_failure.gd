extends "res://tests/test.gd"
## Organ Failure: Skater Bro's organs stand in for his computer's parts. It works as he brings it,
## bleeds onto the counter, and the player may swap the organs for real parts; the problem's flag
## says whether they did.

const ORGANS := {&"motherboard": &"heart", &"cpu": &"spleen", &"fan": &"lungs", &"ram_1": &"kidney_left", &"ram_2": &"kidney_right", &"gpu": &"liver", &"hard_drive": &"brain"}
const REPLACED := &"skater_organs_replaced"
const ERRAND := "res://story/errands/0703_skater_bro.errand"
const LAST_WORDS := "I've updated my OS. I'm it. It's me. It's so fast now."


func run() -> void:
	var organs: Problem = load("res://problems/organ_failure.tres")
	var heart := Part.named(&"heart")
	var board := Part.named(&"motherboard")
	check("CompuFunDB leaves it out", organs.in_compufun_db, false)
	check("the heart poses as the motherboard and beats", [heart.poses_as, heart.sound != null, heart.fits(board), heart.fits(Part.named(&"cpu"))], [board, true, true, false])

	# He sets it down in slot 1, beside another computer: the blood seeps out under slot 1.
	var bro: Customer = load("res://customers/skater_bro.tres")
	var other: Customer = load("res://customers/hat_guy.tres")
	game.start_day(make_day(7, [[other, load("res://problems/dust_overheat.tres")], [bro, organs]]))
	game.open_shop()
	for i: int in 2:
		tick(100.0)
		game.customer_arrived()
		game.dialogue_finished()
		game.customer_left()
	var job: Job = game.jobs.filter(func(j: Job) -> bool: return j.problem == organs)[0]
	check("in slot 1, the puddle under it", [job.slot, game.flag(&"sign_blood_puddle")], [1, 2])
	var inside := {}
	for place: Part in job.places:
		inside[place.id()] = job.places[place].part.id()
	check("an organ in every place", inside, ORGANS)
	check("it works as he brings it: fixed, the memory test passes", [job.hardware_fixed, job.fixed, job.memory_fails(), game.can_power_on(job)], [true, true, false, true])
	check("not replaced", game.flag(REPLACED), 0)

	# The heart beats and the lungs wheeze only while it runs.
	await process_frame  # the root enters the tree
	var computer: Node3D = (load("res://rooms/shop/job_computer.tscn") as PackedScene).instantiate()
	computer.set(&"job", job)
	root.add_child(computer)
	await process_frame
	var beat: Hum = computer.get_node(^"%PartSound")
	var wheeze: Hum = computer.get_node(^"%RunningSound")
	check("off: no heartbeat, no wheeze", [beat.on, wheeze.on], [false, false])
	game.set_powered(job, true)
	computer.set(&"powered", job.powered)
	check("on: the heart beats and the lungs wheeze", [beat.on, beat.stream, wheeze.on, wheeze.stream], [true, heart.sound, true, Part.named(&"lungs").running_sound])
	game.set_powered(job, false)
	computer.set(&"powered", job.powered)
	check("off again: both stop", [beat.on, beat.playing, wheeze.on, wheeze.playing], [false, false, false, false])
	computer.free()
	game.set_tested(job)
	check("tested is done: the player can call him", job.done, true)

	# The organs come out like parts and go in the trash; the flag waits for the last one.
	game.focus_job(job)
	game.go_to_view(&"Workview")
	game.lay_down(job)
	game.turn_screw(job, 0)
	game.turn_screw(job, 1)
	game.open_case(job, true)
	check("open: not fixed, not done", [job.hardware_fixed, job.done], [false, false])
	check("the spleen is under the lungs", game.take_part(job, Part.named(&"cpu")), false)
	var order: Array[StringName] = [&"fan", &"cpu", &"ram_1", &"ram_2", &"gpu", &"hard_drive", &"motherboard"]
	for id: StringName in order:
		check("the %s comes out" % ORGANS[id], [game.take_part(job, Part.named(id)), game.hand.part.id()], [true, ORGANS[id]])
		if id != &"motherboard":
			check("still an organ in it", game.flag(REPLACED), 0)
			game.trash_part()
	check("the last organ out: replaced", game.flag(REPLACED), 1)
	check("the heart goes back where it was", [game.put_part(job), job.piece(board).part, game.flag(REPLACED)], [true, heart, 0])
	check("a restore keeps the heart in", game.restore(game.snapshot()), "")
	job = game.jobs.filter(func(j: Job) -> bool: return j.problem == organs)[0]
	check("restored: the heart, the organs in the trash", [job.piece(board).part, Job.pieces_data(game.trashed).slice(-2)], [heart, ["liver", "brain"]])
	game.take_part(job, board)
	game.trash_part()
	check("the kidneys don't come back out of the RAM boxes", game.return_part(Part.named(&"ram")), false)

	# New parts from the storage: fixed again, and the organs stay replaced.
	order.reverse()
	for id: StringName in order:
		var place := Part.named(id)
		check("a new %s goes in" % id, [game.take_new_part(place.piece_part()), game.put_part(job, place)], [true, true])
	game.open_case(job, false)
	game.turn_screw(job, 0)
	game.turn_screw(job, 1)
	check("closed with real parts: fixed, replaced", [job.hardware_fixed, game.flag(REPLACED)], [true, 1])
	check("the trash holds his organs", Job.pieces_data(game.trashed).slice(-7), ["lungs", "spleen", "kidney_left", "kidney_right", "liver", "brain", "heart"])

	await _his_last_call()
	_he_talks_over_a_draft_that_main_changed()


# He said his last words at the drop-off: with his organs in or in the trash, a call rings out, and he never comes for it.
func _his_last_call() -> void:
	for replaced: int in [0, 1]:
		check("restore day 7, his computer done", game.restore({"day": 7, "phase": "OPEN", "arrivals": 3, "flags": {REPLACED: replaced},
				"jobs": [{"errand": "0703_skater_bro", "slot": 0, "hardware_fixed": true, "software_fixed": true, "tested": true}]}), "")
		var job: Job = game.jobs[0]
		check("he said his last words at the drop-off", game.matching_conversation(job.errand, Conversation.Trigger.ARRIVE).lines[0].text, "I've updated my OS. I'm it. It's me. It's so fast now.")
		check("replaced %d: he doesn't answer" % replaced, [game.can_call(), game.answers(job)], [true, false])
		game.call_customer(job)
		check("replaced %d: the call rings out" % replaced, game.rings_out(), true)
		game.hang_up()
		check("replaced %d: nobody comes, and the phone doesn't call again" % replaced, [game.visitor, job.unanswered, game.can_call()], [null, true, false])
		check("replaced %d: the day can close" % replaced, game.can_close(), true)


# A writer's draft from before main moved his lines to the drop-off has none: main's plays, so he talks as he walks in.
func _he_talks_over_a_draft_that_main_changed() -> void:
	var drafts := StoryDrafts.new(user_dir() + "drafts/")
	var main_text := drafts.checkout_text(ERRAND)
	var head := ["before"]  # an Array: a lambda captures a String by value
	drafts.git = func(arguments: PackedStringArray) -> Dictionary:
		match arguments[0]:
			"rev-parse":
				return {"code": 0, "out": head[0] + "\n"}
			"cat-file":
				return {"code": 0, "out": ""}
			"show":
				return {"code": 0, "out": "customer: skater_bro\nproblem: organ_failure\n\n== phone\n" if arguments[1].begins_with("before:") else main_text}
		return {"code": 1, "out": ""}
	var dev_menu: GDScript = load("res://dev/dev_menu.gd")  # loaded, not named: it names the Game autoload, which a -s script can't
	var old_draft := main_text.replace("== drop-off", "== phone [if %s]" % REPLACED).trim_suffix("\n== phone\n")
	check("the old draft saves, without a drop-off", [drafts.put(ERRAND, old_draft), old_draft.contains("== drop-off")], ["", false])
	check("main changed his errand since the draft started", drafts.main_changed(ERRAND), true)
	check("the game plays main's", [dev_menu.call(&"play_drafts", drafts), game.story_drafts], [PackedStringArray(), {}])
	check("he walks in on day 7 and talks", _walk_in(), [game.VisitorState.TALKING, LAST_WORDS])
	head[0] = "now"
	check("Keep mine", drafts.keep_mine(ERRAND), "")
	check("the kept draft plays", [dev_menu.call(&"play_drafts", drafts), game.story_drafts.keys()], [PackedStringArray(), [ERRAND]])
	check("and with nothing to say at the drop-off, he goes at once", _walk_in(), [game.VisitorState.WALKING_OUT, ""])
	check("main's week again", game.load_story(), PackedStringArray())


# Skater Bro walks in on day 7 and reaches the counter: [visitor state, the first line he says or ""].
func _walk_in() -> Array:
	var refused: String = game.restore({"day": 7, "phase": "OPEN", "arrivals": 3, "daypart": "AFTERNOON", "jobs": [{"errand": "0701_hat_guy", "slot": 0}],
			"visitor": "res://customers/skater_bro.tres", "visit": "DROP_OFF", "visitor_state": "WALKING_IN"})
	if refused != "":
		return [refused]
	game.customer_arrived()
	var talk: Conversation = game.conversation
	return [game.visitor_state, talk.lines[0].text if talk != null else ""]
