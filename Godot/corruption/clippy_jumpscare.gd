extends CorruptionSign
## The storage lamp fails, seen through the doorway from the Left View. Armed at stage 1, and only once
## Clippy is gone from every computer (the sign no_clippy): the next time the player looks left, the
## storage bulb flickers off and on, and in one flash a glitched, faceless silhouette of a human-sized
## paper clip stands just inside the doorway. More flickers follow without it, then the lamp stays on:
## stage 2, done. The player can turn while it plays, but can't go into the storage room.

const LEFT_VIEW: StringName = &"Left"
## The sign that takes Clippy from every computer; the scare waits for its flag.
const CLIPPY_GONE_SIGN: StringName = &"no_clippy"

## The seconds in the Left View before the lamp starts to fail. Turning away before then calls it off
## until the next look left.
@export var arrive_seconds: float = 0.8
## How the lamp flickers: seconds off, then on, then off and so on, from the first off. After the last
## entry the lamp stays on.
@export var flicker_seconds: PackedFloat32Array = [0.07, 0.05, 0.11, 0.08, 0.06, 0.12, 0.14, 0.04, 0.09, 0.06, 0.05]
## The "on" of flicker_seconds that shows the silhouette, counted from 0; its glitch frames
## (the sprite's hframes) share that "on" evenly.
@export var silhouette_flash: int = 2
## The storage lamp: its path from the node in the group storage_room.
@export var lamp_path: NodePath = ^"Light"

var _scare: Tween
var _lamp: HangingBulb
var _held: bool = false

@onready var _silhouette: Sprite3D = %Silhouette


func _ready() -> void:
	var room := get_tree().get_first_node_in_group(&"storage_room") as Node3D
	if room == null:
		push_error("clippy_jumpscare: no Node3D in the group storage_room")
	else:
		_silhouette.global_transform = room.global_transform * _silhouette.transform  # the scene places it in the room's space
		_lamp = room.get_node_or_null(lamp_path) as HangingBulb
		if _lamp == null:
			push_error("clippy_jumpscare: no HangingBulb at %s from %s" % [lamp_path, room.get_path()])
	super()


func busy() -> bool:
	return _scare != null and _scare.is_running()


func warm_up_nodes() -> Array[Node3D]:
	var copy := _silhouette.duplicate() as Sprite3D
	copy.visible = true
	add_child(copy)
	return [copy]


func _apply(shown_stage: int) -> void:
	if shown_stage != 1 or Game.flag(Game.sign_flag(CLIPPY_GONE_SIGN)) == 0:
		_stop()
	elif not busy() and Game.view == LEFT_VIEW:
		_start()
	elif busy() and Game.view != LEFT_VIEW and _scare.get_total_elapsed_time() < arrive_seconds:
		_stop()


func _start() -> void:
	if _lamp == null:
		return
	_scare = create_tween()
	_scare.tween_callback(_hold.bind(true))  # in the tween: Shop's view markers aren't ready during our _ready
	_scare.tween_interval(arrive_seconds)
	var frames := _silhouette.hframes
	var ons := 0
	for i: int in flicker_seconds.size():
		var on := i % 2 == 1
		_scare.tween_callback(func() -> void: _lamp.flickered_off = not on)
		if on:
			ons += 1
		if on and ons - 1 == silhouette_flash:
			for frame: int in frames:
				_scare.tween_callback(_show_silhouette.bind(frame))
				_scare.tween_interval(flicker_seconds[i] / frames)
			_scare.tween_callback(_show_silhouette.bind(-1))
		else:
			_scare.tween_interval(flicker_seconds[i])
	_scare.tween_callback(_finish)


func _finish() -> void:
	_scare = null  # done: the stage change below must not kill the tween that calls this
	_stop()
	set_stage(2)


func _stop() -> void:
	if _scare != null:
		_scare.kill()
		_scare = null
	_show_silhouette(-1)
	if _lamp != null:
		_lamp.flickered_off = false
	_hold(false)


# Holds the player out of the storage room while [param on].
func _hold(on: bool) -> void:
	if on == _held:
		return
	_held = on
	var room := shop()
	if room == null:
		push_error("clippy_jumpscare: %s is not inside a Shop" % get_path())
		return
	var marker := room.view_marker(Shop.STORAGE)
	if marker != null:
		marker.held = on


# Shows glitch frame [param frame] of the silhouette; -1 hides it.
func _show_silhouette(frame: int) -> void:
	_silhouette.visible = frame >= 0
	_silhouette.frame = maxi(frame, 0)
