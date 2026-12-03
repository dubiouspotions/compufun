class_name OpenCase
extends Node3D
## A job's computer lying on its side (wiki: Hardware Repair): the side panel on with its two screws,
## or the open case with its pieces and the mat and the panel leaning against its back (PanelOff),
## where a click puts it back on. It draws the job from Game on every change and acts through Game.
## What the player can use now has a thin pulsing outline, and a screw or an empty screw hole that
## can turn a beating ring; where the piece in the hand or a screw can go shows a see-through ghost of
## it, and every other empty place a faint one of what belongs there; a piece that won't go in because
## the part under it is missing shows a fading ghost of that part. The screwdriver hovers over a
## screw. An empty screw hole in the closed panel shows dark.
## What lies in the way (Job.blocker), such as a hamster, lies on top of the part that it sits on; a
## misplaced piece (Job.misplaced) lies askew on its wrong place, on top of the place's own piece once
## that is in, else on top of the part that the place sits on.

const HOTSPOT: PackedScene = preload("res://rooms/hotspot.tscn")
const SCREW_MATERIAL: Material = preload("res://materials/metal.tres")
const PULSE_RING: Shader = preload("res://shaders/pulse_ring.gdshader")
const CASE_GHOST: Shader = preload("res://shaders/case_ghost.gdshader")

## The seconds that the screwdriver turns one screw.
@export var screw_seconds: float = 0.45
## The outline and ghost colour of what the player can use now, and of the one under the mouse.
@export var usable_color: Color = Color(1.0, 0.84, 0.35)
@export var hover_color: Color = Color(0.8, 0.95, 1.0)
## The colour of the faint ghost in each empty place that the hand's piece can't go into now, which
## shows through what lies on it but not through the case's walls, unless the mouse is on the place;
## its alpha is how much of it shows.
@export var empty_color: Color = Color(1.0, 1.0, 1.0, 0.25)
## When a piece won't go in because the part under it is missing (Game.put_refused), a ghost of that
## part shows in its place in this colour, then fades out: shown for missing_seconds.x, fading for .y.
@export var missing_color: Color = Color(1.0, 0.84, 0.35, 0.9)
@export var missing_seconds: Vector2 = Vector2(0.6, 1.2)
## Plays when a piece won't go in because the part under it is missing.
@export var refused_sound: SoundSet = preload("res://sounds/part_rattle.tres")
## Its broken_hover_color outlines a broken piece under the mouse.
@export var outline: ClickableOutline = preload("res://rooms/clickable_outline.tres")
## How far the outline stands out from a mesh, in metres.
@export var outline_width: float = 0.0035
## The seconds of one beat of the ring around each screw that the player can turn, and the ring's
## outer diameter in metres.
@export var screw_pulse_seconds: float = 1.6
@export var screw_ring_size: float = 0.08
## How many times the rings of the screws that are out blink when the player tries to stand the
## computer up too early ([method blink_screws]), and the seconds of one blink, off and on.
@export var screw_blinks: int = 3
@export var screw_blink_seconds: float = 0.3
## The colour of an empty screw hole.
@export var hole_color: Color = Color(0.05, 0.04, 0.03)
## How high the screwdriver hovers over a screw under the mouse, and how far it bobs, in metres.
@export var hover_height: float = 0.03
@export var bob: float = 0.006
## The seconds that the screwdriver takes to fade in or out.
@export var fade_seconds: float = 0.15
## How a misplaced piece lies on its wrong place: tilted about its width and turned, in degrees. The
## pieces on every other place lean the other way.
@export var misplaced_tilt: float = 8.0
@export var misplaced_turn: float = 20.0
## How far each piece on a mat pile turns from straight, every other one the other way, in degrees.
@export var mat_jitter: float = 6.0
@export_group("Drop")
## When the side panel comes off, the misplaced pieces drop from this many metres above where they lie
## and tumble into place under physics, for [member drop_seconds]; then they freeze and can be taken.
@export var drop_height: float = 0.06
@export var drop_seconds: float = 1.2
## The most that a dropping piece spins at the start, in radians per second.
@export var drop_spin: float = 4.0
## A piece that ends further than this many metres from where it lies snaps back there.
@export var drop_slack: float = 0.08
## Plays when a dropping piece first hits something.
@export var clunk_sound: SoundSet = preload("res://sounds/part_clunk.tres")
@export_group("")

## The job whose computer this is. Set once, before or after the case enters the tree.
var job: Job:
	set(value):
		job = value
		_was_open = true
		if is_node_ready():
			_sync()
## True while the player works in this computer: laid down in the Workview. JobComputer sets it.
## Only an active case takes clicks and shows highlights.
var active: bool = false:
	set(value):
		active = value
		if is_node_ready():
			_sync()

var _shown: Dictionary[StringName, Node3D] = {}
# The physics layers of the drop: the case, board and pieces that the dropping pieces land on, and
# the dropping pieces, which pass through each other as they lie overlapping.
const DROP_GROUND: int = 1 << 9
const DROP_PIECES: int = 1 << 10
# The case was open at the last sync; true until a sync saw it closed, so a case that shows open at
# once (a restore) doesn't drop its pieces.
var _was_open: bool = true
# While the misplaced pieces drop: the static bodies that they land on. null otherwise.
var _drop_ground: Node3D
# The pieces on the mat, to the pile that each lies on (an index of %Spots) and its model. A new
# piece goes on the lower pile and stays there.
var _mat_shown: Dictionary[Piece, Array] = {}
# Panel screw index to [screw head, hotspot, pulse ring, empty hole].
var _screws: Array[Array] = []
var _screw_ring: ShaderMaterial
var _blink: Tween
var _outline: StandardMaterial3D
var _outline_hover: StandardMaterial3D
var _outline_broken_hover: StandardMaterial3D
var _ghost: StandardMaterial3D
var _ghost_hover: StandardMaterial3D
var _ghost_empty: ShaderMaterial
var _ghost_empty_hover: ShaderMaterial
var _ghost_missing: ShaderMaterial
var _missing: Node3D  # the ghost of the missing part under a refused piece, while it shows
var _missing_fade: Tween
var _outlined: Array[MeshInstance3D] = []
var _ghosts: Array[Node3D] = []
var _hovered: Hotspot
var _hovered_screw: int = -1
var _turning: Tween
var _bobbing: Tween
var _fading: Tween
var _driver_materials: Array[StandardMaterial3D] = []
# The pieces that lie on a place that isn't theirs (Job.blocker, Job.misplaced), to [model, hotspot,
# the shown piece that it rests on or null].
var _lying: Dictionary[Piece, Array] = {}
# Each place's hotspot as the scene has it: [position, size]. A stand-in's hotspot fits its model.
var _place_hotspots: Dictionary[Part, Array] = {}
# The problem's case dressing (Problem.case_dressing), and the problem that it is for.
var _dressing: Node3D
var _dressing_for: Problem

@onready var _places: Node3D = %Places
@onready var _spots: Node3D = %Spots
# Left and right of the screwdriver's outline, so that no part lies on it, and within the slot.
@onready var _mat_surfaces: Array[Node] = %MatSurfaces.get_children()
@onready var _eye: Marker3D = %Eye
@onready var _panel: MeshInstance3D = %Panel
@onready var _panel_hotspot: Hotspot = %PanelHotspot
@onready var _panel_on: Transform3D = _panel.transform
@onready var _panel_off: Transform3D = (%PanelOff as Node3D).transform
@onready var _panel_screws: Node3D = %PanelScrews
@onready var _driver: Node3D = %Screwdriver
@onready var _outside: Array[MeshInstance3D] = [%Panel as MeshInstance3D, $Shell/Bezel as MeshInstance3D]
@onready var _sticker_faces: Dictionary[Sticker.Face, Node3D] = {Sticker.Face.FRONT: %StickerFront, Sticker.Face.RIGHT: %StickerRight}


func _ready() -> void:
	_outline = Hotspot.outline_material(usable_color, outline_width)
	_outline_hover = Hotspot.outline_material(hover_color, outline_width)
	_outline_broken_hover = Hotspot.outline_material(outline.broken_hover_color, outline_width)
	_ghost = Hotspot.ghost_material(usable_color)
	_ghost_hover = Hotspot.ghost_material(hover_color)
	_ghost_empty = _case_ghost(empty_color)
	_ghost_empty_hover = _case_ghost(empty_color, false)
	_ghost_missing = _case_ghost(missing_color)
	_ghost_missing.render_priority = 1  # over the faint ghosts in the same places
	Game.put_refused.connect(_on_put_refused)
	_screw_ring = ShaderMaterial.new()
	_screw_ring.shader = PULSE_RING
	_screw_ring.set_shader_parameter(&"color", usable_color)
	_screw_ring.set_shader_parameter(&"period", screw_pulse_seconds)
	var pulse := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	pulse.tween_method(_pulse, 0.0, 1.0, 0.7)
	pulse.tween_method(_pulse, 1.0, 0.0, 0.7)
	for mesh: MeshInstance3D in _driver.find_children("*", "MeshInstance3D"):
		var own := (mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mesh.material_override = own
		_driver_materials.append(own)
	for part: Part in Part.every():
		var place := _place(part)
		if place != null:
			var hotspot := place.get_node("Hotspot") as Hotspot
			_place_hotspots[part] = [hotspot.position, hotspot.size]
			hotspot.clicked.connect(_on_place_clicked.bind(part).unbind(1))
			_watch(hotspot)
	for i: int in _spots.get_child_count():
		var spot := _spots.get_child(i).get_node("Hotspot") as Hotspot
		spot.clicked.connect(_on_spot_clicked.bind(i).unbind(1))
		_watch(spot)
	for surface: Hotspot in _mat_surfaces:
		surface.clicked.connect(func(_h: Hotspot) -> void: Game.put_on_mat(job))
		_watch(surface)
	_panel_hotspot.clicked.connect(func(_h: Hotspot) -> void: Game.open_case(job, not job.case_open))
	_watch(_panel_hotspot)
	if _panel_screws.get_child_count() != Job.PANEL_SCREWS:
		push_error("OpenCase: %d panel screw markers, but Job.PANEL_SCREWS is %d" % [_panel_screws.get_child_count(), Job.PANEL_SCREWS])
	for i: int in _panel_screws.get_child_count():
		_add_screw(_panel_screws.get_child(i) as Node3D, i)
	Game.changed.connect(_sync)
	_sync()


## Gives the outside of the case (the side panel and the front) the case material, the case front
## and the stickers of [param computer], as PcTower.dress does for the upright tower; null keeps plain
## beige plastic and the classic front. The left side lies on the mat, so its stickers don't show.
func dress(computer: Computer) -> void:
	var case_material: Material = computer.case_material if computer != null else null
	if case_material != null:
		for part: MeshInstance3D in _outside:
			part.material_override = case_material
	Computer.mount_front(computer, %Front)
	Sticker.stick(computer.stickers if computer != null else ([] as Array[Sticker]), _sticker_faces)


## Where the Workview camera looks from at this lying computer, in world space: high enough for the
## case and the mat to both show.
func eye_transform() -> Transform3D:
	return _eye.global_transform


func _place(part: Part) -> Node3D:
	var place := _places.get_node_or_null(String(part.id())) as Node3D
	if place == null:
		push_error("OpenCase: no place named %s under %s" % [part.id(), _places.get_path()])
	return place


# Converges the panel, the models, the screws and the hotspots on the job and the hand.
func _sync() -> void:
	if job == null:
		return
	var closed := not job.case_open
	_panel.transform = _panel_on if closed else _panel_off
	_panel_hotspot.set_enabled(active and (not closed or (not job.powered and not job.panel_screws.has(true))))
	for i: int in _screws.size():
		(_screws[i][0] as Node3D).visible = closed and job.panel_screws[i]
		(_screws[i][3] as Node3D).visible = closed and not job.panel_screws[i]
		(_screws[i][1] as Hotspot).set_enabled(active and Game.can_turn(job, i))
	for part: Part in Part.every():
		var place := _place(part)
		if place == null:
			continue
		var piece := job.piece(part)
		var shown: Node3D = _shown.get(part.id())
		if shown != null and (piece == null or shown.get_meta(&"piece") != piece):
			shown.queue_free()
			_shown.erase(part.id())
			shown = null
		if piece != null and shown == null:
			shown = _show_model(piece, place)
			_shown[part.id()] = shown
			_fit_hotspot(part, shown if piece.part.poses_as != null else null)
		elif piece == null:
			_fit_hotspot(part, null)
		(place.get_node("Hotspot") as Hotspot).set_enabled(active and (Game.can_take(job, part, true) or Game.can_put(job, part) or Game.needs_under(job, part)))
	_sync_lying()
	if job.case_open and not _was_open and active:
		_drop()
		_sync_lying()  # no piece can be taken while it drops
	_was_open = job.case_open
	_sync_mat()
	for surface: Hotspot in _mat_surfaces:
		surface.set_enabled(active and Game.hand != null)
	_sync_dressing()
	if _hovered != null and not _hovered.input_ray_pickable:
		_on_hover(_hovered, -1, false)
	_sync_highlights()


# Shows each piece that lies on a place that isn't its own, with a hotspot that lifts it.
func _sync_lying() -> void:
	var wanted: Dictionary[Piece, Part] = {}
	if job.blocker != null:
		wanted[job.blocker] = job.blocker.part.sits_on
	for place: Part in job.misplaced:
		wanted[job.misplaced[place]] = place
	for piece: Piece in _lying.keys():
		if not wanted.has(piece):
			(_lying[piece][0] as Node3D).queue_free()
			_lying.erase(piece)
	for piece: Piece in wanted:
		if _lying.has(piece) and _lying[piece][2] != _rest_of(piece, wanted[piece]):  # its place filled or emptied under it
			(_lying[piece][0] as Node3D).queue_free()
			_lying.erase(piece)
		if not _lying.has(piece):
			var laid := _lay(piece, wanted[piece])
			if laid.is_empty():
				continue
			_lying[piece] = laid
		(_lying[piece][1] as Hotspot).set_enabled(active and _drop_ground == null and _can_lift(piece, wanted[piece], true))


# The model of [param piece] lying on [param place], and its hotspot; [] when it can't show.
func _lay(piece: Piece, place: Part) -> Array:
	var marker := _place(place)
	if marker == null:
		return []
	var model := piece.make_model()
	if model == null:
		return []
	model.set_meta(&"piece", piece)
	var under := _rest_of(piece, place)
	if piece == job.blocker:
		model.position.y = Part.bounds(under).end.y if under != null else 0.0
		marker.add_child(model)
	else:
		# Flat in the case, not in the marker's frame: the RAM slots' markers stand the RAM up.
		var lean := 1.0 if Part.IDS.find(place.id()) % 2 == 0 else -1.0
		model.position = marker.position
		if under != null:
			model.position.y = (_places.global_transform.affine_inverse() * under.global_transform * Part.bounds(under)).end.y
		model.rotation_degrees = Vector3(misplaced_tilt * lean, misplaced_turn * lean, 0.0)
		_places.add_child(model)
	var box := Part.bounds(model)
	var hotspot := HOTSPOT.instantiate() as Hotspot
	hotspot.size = box.size + Vector3.ONE * 0.01
	hotspot.position = box.get_center()
	model.add_child(hotspot)
	hotspot.clicked.connect(func(_h: Hotspot) -> void: _lift(piece, place))
	_watch(hotspot)
	return [model, hotspot, under]


# The shown piece that [param piece], lying on [param place], rests on: the blocker on the part that
# it sits on; a misplaced piece on the place's own piece, else on the part that the place sits on.
func _rest_of(piece: Piece, place: Part) -> Node3D:
	if piece == job.blocker or _shown.has(place.id()):
		return _shown.get(place.id())
	return _shown.get(place.sits_on.id()) if place.sits_on != null else null


# The misplaced pieces fall from above where they lie onto the case, the board and the pieces in it,
# each a rigid body with a box around its model; then they freeze where they landed.
func _drop() -> void:
	var pieces := _lying.keys().filter(func(piece: Piece) -> bool: return piece != job.blocker)
	if pieces.is_empty():
		return
	if _drop_ground != null:
		_drop_ground.queue_free()
	_drop_ground = Node3D.new()
	add_child(_drop_ground)
	for mesh: Node in $Shell.find_children("*", "MeshInstance3D", true, false):
		_add_box(StaticBody3D.new(), mesh as MeshInstance3D, _drop_ground, DROP_GROUND)
	for shown: Node3D in _shown.values():
		_add_box(StaticBody3D.new(), shown, _drop_ground, DROP_GROUND)
	var bodies: Array[RigidBody3D] = []
	var rest: Array[Transform3D] = []
	for piece: Piece in pieces:
		var model := _lying[piece][0] as Node3D
		var body := RigidBody3D.new()
		_add_box(body, model, _places, DROP_PIECES)
		model.reparent(body)
		_lying[piece][0] = body
		rest.append(body.transform)
		body.position.y += drop_height
		body.angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * drop_spin
		body.contact_monitor = true
		body.max_contacts_reported = 1
		body.body_entered.connect(func(_other: Node) -> void:
			if not body.has_meta(&"landed"):
				body.set_meta(&"landed", true)
				clunk_sound.play_at(body), CONNECT_ONE_SHOT)
		bodies.append(body)
	var settle := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	settle.tween_interval(drop_seconds)
	settle.tween_callback(_settle.bind(bodies, rest))


# Freezes the dropped pieces where they landed, or where they lie if they landed too far off.
func _settle(bodies: Array[RigidBody3D], rest: Array[Transform3D]) -> void:
	for i: int in bodies.size():
		var body := bodies[i]
		if not is_instance_valid(body):
			continue
		body.freeze = true
		if body.position.distance_to(rest[i].origin) > drop_slack:
			body.transform = rest[i]
	if is_instance_valid(_drop_ground):
		_drop_ground.queue_free()
	_drop_ground = null
	_sync()


# Gives [param body] a box around [param around], where [param around] is, on the drop's
# [param layer], and adds it to [param parent]. The mouse doesn't hit it.
func _add_box(body: PhysicsBody3D, around: Node3D, parent: Node3D, layer: int) -> void:
	var box := Part.bounds(around) if around is not MeshInstance3D else (around as MeshInstance3D).get_aabb()
	var shape := CollisionShape3D.new()
	var cube := BoxShape3D.new()
	cube.size = box.size.max(Vector3.ONE * 0.004)
	shape.shape = cube
	shape.position = box.get_center()
	body.add_child(shape)
	body.collision_layer = layer
	body.collision_mask = DROP_GROUND
	body.input_ray_pickable = false
	parent.add_child(body)
	body.global_transform = around.global_transform


func _can_lift(piece: Piece, place: Part, ignore_hand: bool = false) -> bool:
	return Game.can_take_blocker(job, ignore_hand) if piece == job.blocker else Game.can_take_misplaced(job, place, ignore_hand)


func _lift(piece: Piece, place: Part) -> void:
	if Game.can_put(job, place):  # the hand's piece goes in under the piece that lies on its place
		Game.put_part(job, place)
	elif piece == job.blocker:
		Game.take_blocker(job)
	else:
		Game.take_misplaced(job, place)


# Piles the mat's pieces, each on the one below, and lets a click on a pile take its top piece.
func _sync_mat() -> void:
	for piece: Piece in _mat_shown.keys():
		if piece not in job.mat:
			(_mat_shown[piece][1] as Node3D).queue_free()
			_mat_shown.erase(piece)
	var heights: Array[float] = []
	heights.resize(_spots.get_child_count())
	heights.fill(0.0)
	for piece: Piece in job.mat:
		if not _mat_shown.has(piece):
			var next := _next_pile()
			_mat_shown[piece] = [next, _show_model(piece, _spots.get_child(next))]
		var pile: int = _mat_shown[piece][0]
		heights[pile] = _lay_flat(_mat_shown[piece][1], heights[pile], job.mat.find(piece))
	for pile: int in _spots.get_child_count():
		(_spots.get_child(pile).get_node("Hotspot") as Hotspot).set_enabled(active and Game.hand == null and _top(pile) >= 0)


# The pile with the fewest pieces, the first on a tie.
func _next_pile() -> int:
	var counts: Array[int] = []
	counts.resize(_spots.get_child_count())
	counts.fill(0)
	for shown: Array in _mat_shown.values():
		counts[shown[0]] += 1
	return counts.find(counts.min())


# The index in Job.mat of the top piece on [param pile]; -1 for an empty pile.
func _top(pile: int) -> int:
	for i: int in range(job.mat.size() - 1, -1, -1):
		var shown: Array = _mat_shown.get(job.mat[i], [])
		if not shown.is_empty() and shown[0] == pile:
			return i
	return -1


# The height of the top of [param pile].
func _pile_height(pile: int) -> float:
	var height := 0.0
	for shown: Array in _mat_shown.values():
		var model := shown[1] as Node3D
		if shown[0] == pile and model != null:
			height = maxf(height, model.position.y + Part.bounds(model).end.y)
	return height


# Lays [param model] on its pile at [param height], its long side from front to back so that it stays
# within the slot, turned a little by [param index]; returns the height of its top.
func _lay_flat(model: Node3D, height: float, index: int) -> float:
	if model == null:
		return height
	model.rotation = Vector3.ZERO
	model.position = Vector3.ZERO
	var box := Part.bounds(model)
	var yaw := (PI / 2.0 if box.size.x > box.size.z else 0.0) + deg_to_rad(mat_jitter * (1.0 if index % 2 == 0 else -1.0))
	model.rotation.y = yaw
	var centre := Basis(Vector3.UP, yaw) * box.get_center()
	model.position = Vector3(-centre.x, height - box.position.y, -centre.z)
	return height + box.size.y


# Fits the hotspot of the place [param part] around [param model], a stand-in that lies elsewhere
# than the part it poses as; null puts the hotspot back as the scene has it.
func _fit_hotspot(part: Part, model: Node3D) -> void:
	var hotspot := _place(part).get_node("Hotspot") as Hotspot
	var home: Array = _place_hotspots[part]
	var box := Part.bounds(model) if model != null else AABB(home[0] - home[1] / 2.0, home[1])
	hotspot.size = box.size
	hotspot.position = box.get_center()


func _sync_dressing() -> void:
	var problem := job.problem
	if problem == _dressing_for:
		return
	_dressing_for = problem
	if _dressing != null:
		_dressing.queue_free()
		_dressing = null
	if problem != null and problem.case_dressing != null:
		_dressing = problem.case_dressing.instantiate() as Node3D
		if _dressing == null:
			push_error("OpenCase: the case dressing of %s is not a Node3D scene" % problem.resource_path)
			return
		add_child(_dressing)


func _show_model(piece: Piece, where: Node3D) -> Node3D:
	var model := piece.make_model()
	if model == null:
		return null
	model.set_meta(&"piece", piece)
	where.add_child(model)
	return model


func _add_screw(marker: Node3D, index: int) -> void:
	var head := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.008
	mesh.bottom_radius = 0.008
	mesh.height = 0.005
	mesh.radial_segments = 6
	mesh.rings = 1
	head.mesh = mesh
	head.material_override = SCREW_MATERIAL
	head.position = Vector3(0, 0.002, 0)
	marker.add_child(head)
	var hotspot := HOTSPOT.instantiate() as Hotspot
	hotspot.size = Vector3(0.04, 0.02, 0.04)
	hotspot.position = Vector3(0, 0.006, 0)
	marker.add_child(hotspot)
	hotspot.clicked.connect(func(_h: Hotspot) -> void: _turn(index, head.global_position))
	var ring := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * screw_ring_size
	ring.mesh = quad
	ring.material_override = _screw_ring
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = head.position
	ring.visible = false
	marker.add_child(ring)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.0055
	disc.bottom_radius = 0.0055
	disc.height = 0.004
	disc.radial_segments = 8
	disc.rings = 1
	hole.mesh = disc
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = hole_color
	hole.material_override = dark
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.visible = false
	marker.add_child(hole)
	_screws.append([head, hotspot, ring, hole])
	_watch(hotspot, index)


func _turn(index: int, at: Vector3) -> void:
	var was_in: bool = job.panel_screws[index]
	if Game.turn_screw(job, index):
		_screw(at, was_in)


# --- Highlights ----------------------------------------------------------------------------------

## Blinks the rings of the side panel's screws that are out, [member screw_blinks] times: they keep
## the computer lying. Their rings show only while the case is [member active] and closed.
func blink_screws() -> void:
	if _blink != null:
		_blink.kill()
	var blink := _screw_ring.duplicate() as ShaderMaterial
	blink.set_shader_parameter(&"flash", 1.0)
	var rings: Array[MeshInstance3D] = []
	for i: int in _screws.size():
		if not job.panel_screws[i]:
			rings.append(_screws[i][2])
			rings.back().material_override = blink
	_blink = create_tween()
	for n: int in screw_blinks:
		_blink.tween_callback(blink.set_shader_parameter.bind(&"color", Color(usable_color, 0.0)))
		_blink.tween_interval(screw_blink_seconds / 2.0)
		_blink.tween_callback(blink.set_shader_parameter.bind(&"color", usable_color))
		_blink.tween_interval(screw_blink_seconds / 2.0)
	_blink.tween_callback(func() -> void:
		for ring: MeshInstance3D in rings:
			ring.material_override = _screw_ring)


func _pulse(t: float) -> void:
	_outline.albedo_color = usable_color.lerp(Color.WHITE, 0.35 * t)
	_ghost.albedo_color.a = 0.25 + 0.2 * t


# Outlines what can be taken, turned or lifted; shows a ghost where the hand's piece can go.
func _sync_highlights() -> void:
	if not is_instance_valid(_hovered):  # freed under the mouse, so no mouse_exited came
		_hovered = null
	for mesh: MeshInstance3D in _outlined:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	_outlined.clear()
	for ghost: Node3D in _ghosts:
		ghost.queue_free()
	_ghosts.clear()
	_place_case_ghosts()
	for screw: Array in _screws:
		(screw[2] as Node3D).visible = false
	if not active:
		return
	for part: Part in Part.every():
		var place := _place(part)
		var hotspot := place.get_node("Hotspot") as Hotspot if place != null else null
		if hotspot == null:
			continue
		var usable := hotspot.input_ray_pickable
		if job.piece(part) != null:
			if usable and Game.hand == null:  # with a full hand a click only shakes it
				_highlight(_shown.get(part.id()), hotspot, job.piece(part).broken)
		elif usable and Game.can_put(job, part):
			var lying: Array = _lying.get(job.misplaced.get(part), [])
			var hovered: bool = _hovered == hotspot or (not lying.is_empty() and _hovered == lying[1])
			_add_ghost(part.piece_part().model, place, _ghost_hover if hovered else _ghost)  # the hardware that belongs there, whatever the hand holds
		elif job.case_open:
			_add_ghost(part.piece_part().model, place, _ghost_empty_hover if _hovered == hotspot else _ghost_empty)
	for piece: Piece in _lying:
		var laid: Array = _lying[piece]
		if (laid[1] as Hotspot).input_ray_pickable and Game.hand == null:
			_highlight(laid[0], laid[1], piece.broken)
	for pile: int in _spots.get_child_count():
		var spot_hotspot := _spots.get_child(pile).get_node("Hotspot") as Hotspot
		var top := _top(pile)
		if spot_hotspot.input_ray_pickable and top >= 0:
			_highlight(_mat_shown[job.mat[top]][1], spot_hotspot, job.mat[top].broken)
	if _hovered in _mat_surfaces and Game.hand != null:  # the mat is wide: a ghost only where the player points
		var pile := _next_pile()
		_add_ghost(Game.hand.part.model, _spots.get_child(pile), _ghost_hover)
		if not _ghosts.is_empty():
			_lay_flat(_ghosts.back(), _pile_height(pile), job.mat.size())
	if _panel_hotspot.input_ray_pickable:
		_highlight(_panel, _panel_hotspot)
	if job.powered and job.case_open:  # nothing comes out of a running computer: the button that stops it
		_highlight($Shell/PowerButton as MeshInstance3D, null)
	for i: int in _screws.size():
		var head := _screws[i][0] as MeshInstance3D
		var hotspot := _screws[i][1] as Hotspot
		if not hotspot.input_ray_pickable:
			continue
		(_screws[i][2] as Node3D).visible = hotspot != _hovered
		if head.visible:
			_highlight(head, hotspot)
		else:
			var ghost := MeshInstance3D.new()
			ghost.mesh = head.mesh
			ghost.position = head.position
			ghost.material_override = _ghost_hover if hotspot == _hovered else _ghost
			head.get_parent().add_child(ghost)
			_ghosts.append(ghost)


# Outlines [param node]; under the mouse in the hover colour, or red when it is a [param broken] piece.
func _highlight(node: Node3D, hotspot: Hotspot, broken: bool = false) -> void:
	if node == null:
		return
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	var hover := _outline_broken_hover if broken else _outline_hover
	for mesh: MeshInstance3D in meshes:
		mesh.material_overlay = hover if hotspot == _hovered else _outline
		_outlined.append(mesh)


# A ghost in [param color] that shows through the pieces in the case, and through its walls unless [param behind_walls].
func _case_ghost(color: Color, behind_walls: bool = true) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = CASE_GHOST
	material.set_shader_parameter(&"color", color)
	material.set_shader_parameter(&"behind_walls", behind_walls)
	var inside := _inside()
	material.set_shader_parameter(&"inside_min", inside.position)
	material.set_shader_parameter(&"inside_max", inside.end)
	return material


# The inside of the case in the Shell's space: between the walls' inner faces, up to their rim.
func _inside() -> AABB:
	var box := func(wall: NodePath) -> AABB:
		var mesh := get_node(wall) as MeshInstance3D
		return mesh.transform * mesh.get_aabb()
	var left: AABB = box.call(^"Shell/TopWall")
	var right: AABB = box.call(^"Shell/BottomWall")
	var back: AABB = box.call(^"Shell/Back")
	var front: AABB = box.call(^"Shell/Bezel")
	var from := Vector3(left.end.x, 0.0, back.end.z)
	return AABB(from, Vector3(right.position.x, back.end.y, front.position.z) - from)


# Tells the case ghosts where the case is now.
func _place_case_ghosts() -> void:
	var to_case := Projection(($Shell as Node3D).global_transform.affine_inverse())
	for material: ShaderMaterial in [_ghost_empty, _ghost_empty_hover, _ghost_missing]:
		material.set_shader_parameter(&"world_to_case", to_case)


func _add_ghost(model: PackedScene, where: Node3D, material: Material) -> void:
	var ghost := _make_ghost(model, where, material)
	if ghost != null:
		_ghosts.append(ghost)


func _make_ghost(model: PackedScene, where: Node3D, material: Material) -> Node3D:
	if model == null or where == null:
		return null
	var ghost := model.instantiate() as Node3D
	for mesh: MeshInstance3D in ghost.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material
	for smoke: CPUParticles3D in ghost.find_children("*", "CPUParticles3D", true, false):
		smoke.emitting = false
	where.add_child(ghost)
	return ghost


# The piece in the hand won't go into [param place]: a rattle, and a ghost of the missing part under it that fades.
func _on_put_refused(refused_job: Job, place: Part) -> void:
	if refused_job != job or not active:
		return
	refused_sound.play_at(self)
	if _missing_fade != null:
		_missing_fade.kill()
	if is_instance_valid(_missing):
		_missing.queue_free()
	_missing = _make_ghost(place.sits_on.piece_part().model, _place(place.sits_on), _ghost_missing)
	if _missing == null:
		return
	_place_case_ghosts()
	var fade := func(alpha: float) -> void: _ghost_missing.set_shader_parameter(&"color", Color(missing_color, alpha))
	fade.call(missing_color.a)
	_missing_fade = create_tween()
	_missing_fade.tween_interval(missing_seconds.x)
	_missing_fade.tween_method(fade, missing_color.a, 0.0, missing_seconds.y)
	_missing_fade.tween_callback(_missing.queue_free)


# Follows the mouse over [param hotspot]; [param screw] is its panel screw index, or -1.
func _watch(hotspot: Hotspot, screw: int = -1) -> void:
	hotspot.mouse_entered.connect(_on_hover.bind(hotspot, screw, true))
	hotspot.mouse_exited.connect(_on_hover.bind(hotspot, screw, false))


func _on_hover(hotspot: Hotspot, screw: int, entered: bool) -> void:
	if entered:
		_hovered = hotspot
	elif _hovered == hotspot:
		_hovered = null
	_sync_highlights()
	if screw < 0:
		return
	if entered:
		_hovered_screw = screw
		if _turning == null:
			_hover_over(screw)
	elif _hovered_screw == screw:
		_hovered_screw = -1
		if _turning == null:
			_fade(false)


# --- The screwdriver -----------------------------------------------------------------------------

# The screwdriver fades in over the screw and bobs until the player clicks.
func _hover_over(screw: int) -> void:
	var head: Node3D = _screws[screw][0]
	var top := head.global_position + Vector3(0, hover_height, 0)
	_driver.global_position = top
	_driver.rotation = Vector3.ZERO
	_fade(true)
	if _bobbing != null:
		_bobbing.kill()
	_bobbing = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_bobbing.tween_property(_driver, "global_position", top + Vector3(0, bob, 0), 0.3)
	_bobbing.tween_property(_driver, "global_position", top - Vector3(0, bob, 0), 0.3)


# The screwdriver comes down and turns twice, lifting the screw out or bringing it down. Only a look:
# Game has turned the screw already. Then it hovers again, or fades out.
func _screw(at: Vector3, unscrewing: bool) -> void:
	if _bobbing != null:
		_bobbing.kill()
	if _turning != null:
		_turning.kill()
	var lift := Vector3(0, 0.02, 0)
	if not _driver.visible:
		_driver.global_position = at + Vector3(0, hover_height, 0)
	_fade(true)
	_turning = create_tween()
	_turning.tween_property(_driver, "global_position", at if unscrewing else at + lift, 0.08)
	_turning.tween_property(_driver, "rotation:y", TAU * (2.0 if unscrewing else -2.0), screw_seconds)
	_turning.parallel().tween_property(_driver, "global_position", at + lift if unscrewing else at, screw_seconds)
	_turning.tween_callback(func() -> void:
		_turning = null
		if _hovered_screw >= 0 and (_screws[_hovered_screw][1] as Hotspot).input_ray_pickable:
			_hover_over(_hovered_screw)
		else:
			_fade(false))


# Fades the screwdriver in (true) or out (false); faded out, it is gone.
func _fade(shown: bool) -> void:
	if _fading != null:
		_fading.kill()
	if shown and not _driver.visible:
		_set_driver_alpha(0.0)
		_driver.visible = true
	_fading = create_tween()
	_fading.tween_method(_set_driver_alpha, _driver_materials[0].albedo_color.a, 1.0 if shown else 0.0, fade_seconds)
	if not shown:
		_fading.tween_callback(func() -> void:
			_driver.visible = false
			if _bobbing != null:
				_bobbing.kill())


func _set_driver_alpha(alpha: float) -> void:
	for material: StandardMaterial3D in _driver_materials:
		material.albedo_color.a = alpha


func _on_place_clicked(part: Part) -> void:
	if Game.can_take(job, part, true):
		Game.take_part(job, part)
	else:
		Game.put_part(job, part)


func _on_spot_clicked(pile: int) -> void:
	var top := _top(pile)
	if top >= 0:
		Game.take_from_mat(job, top)
