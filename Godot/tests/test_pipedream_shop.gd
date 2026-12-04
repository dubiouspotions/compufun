extends "res://tests/test.gd"
## The Pipedream in the shop: its pipes start in the trash can and grow mostly where the Right view
## sees them. No segment shows in front of a hotspot that the Right or the Main view sees (but the
## pipes' own way out of the can), or in front of the middle of the bin and the work computer, which
## the pipes may cover in part: a click there, with all pipes grown, still reaches them. While the sign
## shows, an empty-handed click on the can doesn't look into it, while a part still goes in. Each
## colour has a fair share of the pipe that the Right view shows in front.

const CLEAR: float = 0.33
## The least share of the Right view's front-most pipe that each colour has; a fair share is 1 / colours.
const MIN_SHARE: float = 0.15


func run() -> void:
	var shop: Node3D = load("res://rooms/shop/shop.tscn").instantiate()
	root.add_child(shop)
	await process_frame
	var pipes: Node3D = shop.get_node("%Pipedream")
	var can: Node3D = shop.get_node("Room/TrashCan")
	var can_box := _box(can.get_node("%Hotspot"))
	var paths: Array = (pipes.get("_pipes") as Array).map(func(pipe: Array) -> Array: return pipe[3])
	var cell: float = pipes.get("cell")
	var starts := paths.map(func(path: Array) -> bool: return can_box.has_point(pipes.global_transform * (Vector3(path[0]) * cell)))
	check("every pipe starts in the trash can", starts, paths.map(func(_path: Array) -> bool: return true))
	check("and grows far", paths.any(func(path: Array) -> bool: return path.size() > 300), true)

	var coverable: Array = pipes.get("coverable")
	check("the middle third of each stays clear", pipes.get("coverable_gap") >= CLEAR, true)
	check("the bin and the work computer may be covered in part", coverable, [can.get_node("%Hotspot"), shop.get_node("Room/WorkComputer")])
	var hotspots: Array[Area3D] = []
	for area: Node in shop.get_node("Room").find_children("*", "Area3D", true, false):
		if area is Hotspot:
			hotspots.append(area)
	for view_name: String in ["Right", "Main"]:
		var camera := Camera3D.new()
		shop.add_child(camera)
		var marker: Node3D = shop.get_node("Views/" + view_name)
		camera.global_transform = marker.global_transform
		camera.fov = marker.get("fov")
		camera.make_current()
		var covered: Array[String] = []
		var seen := 0
		var segments := 0
		for path: Array in paths:
			for k: int in range(1, path.size()):
				var middle := pipes.global_transform * ((Vector3(path[k - 1]) + Vector3(path[k])) * 0.5 * cell)
				segments += 1
				seen += 1 if camera.is_position_in_frustum(middle) else 0
				if absf(middle.x - can_box.get_center().x) < 0.15 and absf(middle.z - can_box.get_center().z) < 0.15:
					continue  # the way straight up out of the can
				for hotspot: Area3D in hotspots:
					var clear := CLEAR if hotspot in coverable else 1.0
					if _on_screen(camera, _box(hotspot)) and _in_front(camera, middle, _box(hotspot), clear):
						covered.append("%s at %s" % [shop.get_path_to(hotspot), middle])
		check("from the %s view, no segment in front of a hotspot or the middle of a coverable one" % view_name, covered.slice(0, 3), [])
		if view_name == "Right":
			check("the Right view sees most of the pipes (%d of %d segments)" % [seen, segments], seen > segments * 0.8, true)
			var shares := _front_shares(camera, pipes, paths)
			check("from the Right view, each colour is at least %d%% of the pipe in front: %s" % [roundi(MIN_SHARE * 100.0), shares],
				shares.all(func(share: float) -> bool: return share >= MIN_SHARE), true)
			pipes.call("_show_all", 1.0)
			await physics_frame
			await physics_frame
			for hotspot: Area3D in coverable:
				var at := camera.unproject_position(_box(hotspot).get_center())
				var ray := PhysicsRayQueryParameters3D.create(camera.project_ray_origin(at), camera.project_ray_origin(at) + camera.project_ray_normal(at) * 20.0)
				ray.collide_with_areas = true
				var hit := shop.get_world_3d().direct_space_state.intersect_ray(ray)
				check("all pipes grown: a click on the middle of %s reaches it" % shop.get_path_to(hotspot), hit.get("collider"), hotspot)
			pipes.call("_show_all", 0.0)
		camera.queue_free()

	var hotspot: Node = can.get_node("%Hotspot")
	game.set_flag(&"sign_pipedream", 1)
	check("the sign takes the look into the can away", can.get("looks_in"), false)
	game.go_to_view(&"Right")
	hotspot.emit_signal(&"clicked", hotspot)
	check("an empty hand: the can takes no click, and the view stays", [hotspot.get("input_ray_pickable"), game.view], [false, &"Right"])
	game.take_new_part(Part.named(&"fan"))
	check("a part in the hand: it takes the click", hotspot.get("input_ray_pickable"), true)
	var thrown: int = game.trashed.size()
	hotspot.emit_signal(&"clicked", hotspot)
	check("and throws the part in", [game.hand, game.trashed.size()], [null, thrown + 1])
	game.set_flag(&"sign_pipedream", 0)
	hotspot.emit_signal(&"clicked", hotspot)
	check("the sign off: an empty hand looks into the can again", game.view, &"Trash")
	shop.queue_free()
	await process_frame


# Each pipe's share of the screen that the pipes cover in [param camera]'s view, each screen cell
# going to the nearest pipe: a coarse depth buffer, about a pipe wide per cell.
func _front_shares(camera: Camera3D, pipes: Node3D, paths: Array) -> Array:
	const GRID := Vector2(64.0, 36.0)
	var cell: float = pipes.get("cell")
	var screen := camera.get_viewport().get_visible_rect().size
	var nearest: Dictionary[Vector2i, Vector2] = {}  # screen cell: (depth, pipe)
	for i: int in paths.size():
		var path: Array = paths[i]
		for k: int in range(1, path.size()):
			for t: float in [0.25, 0.5, 0.75]:
				var at := pipes.global_transform * (Vector3(path[k - 1]).lerp(Vector3(path[k]), t) * cell)
				if not camera.is_position_in_frustum(at):
					continue
				var key := Vector2i(camera.unproject_position(at) / screen * GRID)
				var depth := camera.global_position.distance_to(at)
				if not nearest.has(key) or depth < nearest[key].x:
					nearest[key] = Vector2(depth, i)
	var counts: Array[int] = []
	counts.resize(paths.size())
	counts.fill(0)
	for front: Vector2 in nearest.values():
		counts[int(front.y)] += 1
	return counts.map(func(count: int) -> float: return snappedf(float(count) / maxi(nearest.size(), 1), 0.01))


func _box(hotspot: Node) -> AABB:
	var size: Vector3 = hotspot.get("size")
	return (hotspot as Node3D).global_transform * AABB(-size * 0.5, size)


# True when [param point] shows on [param camera]'s screen inside the middle [param share] of
# [param box]'s outline, nearer than its far side.
func _in_front(camera: Camera3D, point: Vector3, box: AABB, share: float) -> bool:
	if camera.is_position_behind(point):
		return false
	var rect := Rect2()
	var far := 0.0
	for i: int in 8:
		var corner := box.get_endpoint(i)
		if camera.is_position_behind(corner):
			return false
		var at := camera.unproject_position(corner)
		rect = Rect2(at, Vector2.ZERO) if i == 0 else rect.expand(at)
		far = maxf(far, camera.global_position.distance_to(corner))
	rect = Rect2(rect.get_center() - rect.size * share * 0.5, rect.size * share)
	return rect.has_point(camera.unproject_position(point)) and camera.global_position.distance_to(point) < far


func _on_screen(camera: Camera3D, box: AABB) -> bool:
	for i: int in 8:
		if camera.is_position_in_frustum(box.get_endpoint(i)):
			return true
	return false
