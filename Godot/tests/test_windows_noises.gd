extends "res://tests/test.gd"
## The windows_noises sign plays only short Win95 sounds, never the tada, and seldom.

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
	check("at most one action in ten makes a noise", sign.get(&"chance") <= 0.1, true)
	sign.free()
