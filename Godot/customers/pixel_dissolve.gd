class_name PixelDissolve
extends MultiMeshInstance3D
## A body that falls apart from the top down: one cube per pixel of it (CustomerBody.pixels), each
## cube dropping to the floor once the sweep reaches its height, then all of them shrinking away.
## Frees itself at the end.

## Every cube has fallen and shrunk away; the node frees itself right after.
signal finished

## How long the sweep takes from the top of the body to its feet, in seconds; it slows near the top
## and speeds up downwards. The whole dissolve lasts about a second longer (3.7 s for a body 1.8 m tall at the defaults).
@export_range(0.0, 5.0) var sweep_seconds: float = 2.8
## The most random extra wait before a cube starts to fall, in seconds, so that the sweep has a ragged edge.
@export_range(0.0, 1.0) var jitter_seconds: float = 0.2
## How fast a falling cube speeds up, in metres per second squared.
@export var gravity: float = 6.0
## The most sideways speed a cube starts with, in metres per second.
@export var scatter: float = 0.35
## How long the cubes lie on the floor before they shrink, and how long the shrink takes, in seconds.
@export_range(0.0, 2.0) var rest_seconds: float = 0.25
@export_range(0.05, 2.0) var shrink_seconds: float = 0.3

var _at: PackedVector3Array  # local
var _speed: PackedVector3Array
var _wait: PackedFloat32Array
var _floor: float
var _time: float = 0.0
var _end: float = 0.0

## How long the dissolve lasts from [method start] until [signal finished], in seconds.
var seconds: float:
	get:
		return _end


func _ready() -> void:
	set_process(false)


## Shows [param pixels] ([code][global position, colour][/code] each, as CustomerBody.pixels gives
## them) as cubes of [param size] metres and lets them fall to [param floor_y] (global), then shrink
## away.
func start(pixels: Array[Array], size: float, floor_y: float) -> void:
	_floor = floor_y + size * 0.5
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = pixels.size()
	var top := -INF
	var bottom := INF
	for each: Array in pixels:
		top = maxf(top, (each[0] as Vector3).y)
		bottom = minf(bottom, (each[0] as Vector3).y)
	var height := maxf(top - bottom, 0.001)
	for i: int in pixels.size():
		var at: Vector3 = to_local(pixels[i][0])
		_at.append(at)
		# sqrt lingers on the head and chest, which show above the counter; the legs behind it go fast.
		var wait := sweep_seconds * sqrt((top - (pixels[i][0] as Vector3).y) / height) + jitter_seconds * randf()
		var speed := Vector3(randf_range(-scatter, scatter), randf_range(0.0, scatter), randf_range(-scatter, scatter))
		_wait.append(wait)
		_speed.append(speed)
		var drop := maxf((pixels[i][0] as Vector3).y - _floor, 0.0)
		_end = maxf(_end, wait + (speed.y + sqrt(speed.y * speed.y + 2.0 * gravity * drop)) / gravity)
		var colour: Color = pixels[i][1]
		colour.a = 0.0  # psx_world's vertex_color_fade shows the colour alone
		multimesh.set_instance_color(i, colour)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	_end += rest_seconds + shrink_seconds
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	var shrink := clampf((_end - _time) / shrink_seconds, 0.0, 1.0)
	var floor_local := to_local(Vector3(0.0, _floor, 0.0)).y
	var shrunk := Basis.IDENTITY.scaled(Vector3.ONE * shrink)
	for i: int in _at.size():
		var at := _at[i]
		if _time >= _wait[i] and at.y > floor_local:
			_speed[i] += Vector3.DOWN * gravity * delta
			at += _speed[i] * delta
			at.y = maxf(at.y, floor_local)
			_at[i] = at
		multimesh.set_instance_transform(i, Transform3D(shrunk, at))
	if _time >= _end:
		set_process(false)
		finished.emit()
		queue_free()
