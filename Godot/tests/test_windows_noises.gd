extends "res://tests/test.gd"
## The windows_noises sign plays only short Win95 sounds, never the tada, and seldom: by chance, and
## never again within its minimum gap.

## The longest noise in seconds: the tada (1.25 s) and the startup sounds are longer.
const LONGEST: float = 1.2


func run() -> void:
	var sign: Node = (load("res://corruption/windows_noises.tscn") as PackedScene).instantiate()
	var noises: SoundSet = sign.get(&"noises")
	check("the sign has noises", noises != null and not noises.sounds.is_empty(), true)
	if noises == null:
		sign.free()
		return
	for sound: AudioStream in noises.sounds:
		var file := sound.resource_path.get_file()
		check("%s is not the tada" % file, file.begins_with("tada"), false)
		var seconds := sound.get_length() / noises.pitch_range.x
		check("%s plays %.2f s, at most %.1f s" % [file, seconds, LONGEST], seconds <= LONGEST, true)
	check("at most one action in twenty makes a noise", sign.get(&"chance") <= 0.05, true)
	check("at most one noise a minute", sign.get(&"min_gap_seconds") >= 60.0, true)
	await _gap(sign)


# With every action rolling a noise, the second of two quick actions is quiet; one after the gap is not.
func _gap(sign: Node) -> void:
	sign.set(&"chance", 1.0)
	sign.set(&"min_gap_seconds", 0.3)
	var shop := Node.new()
	var signs := Node.new()
	shop.add_child(signs)
	signs.add_child(sign)
	root.add_child(shop)
	var played := [0]
	sign.child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer:
			played[0] += 1)
	game.set_flag(sign.call(&"flag"))
	game.take_new_part(Part.named(&"fan"))
	check("an action plays a noise", played[0], 1)
	await process_frame
	game.trash_part()
	check("the next action, within the gap, plays none", played[0], 1)
	await create_timer(0.4).timeout
	game.take_new_part(Part.named(&"fan"))
	check("an action after the gap plays one again", played[0], 2)
	shop.free()
