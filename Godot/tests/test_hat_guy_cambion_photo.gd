extends "res://tests/test.gd"
## On day 7 (0701) the hat guy's me_and_my_hat.bmp shows the Cambion symbol instead of his photo.

const PHOTO := "Desktop\\me_and_my_hat.bmp"


func run() -> void:
	check("the week loads", game.load_story(), PackedStringArray())
	var hat_guy: Customer = load("res://customers/hat_guy.tres")
	var day_7: Errand = game.week.errands().filter(func(e: Errand) -> bool: return e.code == "0701")[0]
	var before := SetupPatch.arriving(hat_guy, day_7, false, game.week.errands(), game.week.patches)
	var on_day_7 := SetupPatch.arriving(hat_guy, day_7, true, game.week.errands(), game.week.patches)
	check("before day 7 it is his photo", before.file_at(PHOTO).picture.resource_path, "res://people/hat_guy/portrait_happy.png")
	check("on day 7 it is the Cambion symbol", on_day_7.file_at(PHOTO).picture.resource_path, "res://customers/hat_guy/cambion_pixel.png")
