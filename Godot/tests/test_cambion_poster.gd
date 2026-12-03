extends "res://tests/test.gd"
## The TRASH poster on the counter shows its pictogram until the sign logo_cambion starts, then the
## Cambion symbol, at the moment that the logo signs read CambIon, and across a restore.


func run() -> void:
	var shop: Node = load("res://rooms/shop/shop.tscn").instantiate()
	root.add_child(shop)
	await process_frame
	var poster: Poster = shop.get_node("Room/TrashPoster")
	var sheet := poster.get_node("Sheet") as MeshInstance3D
	var logo: Node = shop.get_node("Room/Sign")
	var plain := poster.texture
	var cambion := poster.cambion_texture
	check("the poster has a Cambion picture", cambion != null and cambion != plain, true)
	var shows := func() -> Array:
		var picture: Texture2D = (sheet.material_override as ShaderMaterial).get_shader_parameter(&"albedo_texture")
		return [picture == cambion, logo.get(&"cambion")]

	check("restore on day 6", game.restore({"day": 6, "arrivals": game.day_of(6).codes().size()}), "")
	check("before the sign: the pictogram", shows.call(), [false, false])
	check("before the sign: the pictogram's texture", (sheet.material_override as ShaderMaterial).get_shader_parameter(&"albedo_texture"), plain)

	game.close_shop()
	check("closing day 6 starts the sign", game.flag(&"sign_logo_cambion"), 1)
	for frame: int in 120:
		var now_shows: Array = shows.call()
		if now_shows[0] != now_shows[1]:
			check("the poster and the logo change together, frame %d" % frame, now_shows, [now_shows[1], now_shows[1]])
		await process_frame
	check("after the sign: the Cambion symbol, with the logo", shows.call(), [true, true])

	check("restore with the sign", game.restore({"day": 7, "phase": "OPEN", "flags": {"sign_logo_cambion": 1}}), "")
	check("after a restore with the sign: the Cambion symbol", shows.call(), [true, true])
	check("restore without it", game.restore({"day": 7, "phase": "OPEN"}), "")
	check("after a restore without it: the pictogram", shows.call(), [false, false])
	shop.queue_free()
	await process_frame
