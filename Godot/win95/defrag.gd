extends "res://win95/window.gd"
## Disk Defragmenter: Start runs it for run_seconds, the block map sorts itself, finished fires, and
## a box says that it is complete.
## On a fragmented drive C (Win95Setup.fragmented) the run is the computer's (ComputerState.start_defrag)
## and takes until a later day, also across a power-off: the window shows Game.defrag_progress, which
## follows the game's time from the start to the finish, and Pause stops the run, so the next one
## starts over. Under the progress bar it estimates when, which Win95 never did. Once the run is done,
## the box's OK defragments drive C (ComputerState.confirm_defrag); until then, each time the window
## opens, it shows the box again.

## Defragmenting is done.
signal finished

const _MESSAGE := preload("res://win95/message_box.tscn")

## How long a run takes, in seconds, on a drive that isn't fragmented.
@export var run_seconds: float = 10.0
## The share of blocks that start out fragmented, 0 to 1.
@export_range(0.0, 1.0) var fragmented: float = 0.34
@export var block_count: int = 400
@export var used_color: Color = Color(0, 0, 0.502)
@export var fragment_color: Color = Color(1, 0, 0)
@export var free_color: Color = Color(1, 1, 1)
## The estimate under the progress bar while a fragmented drive defragments: %s is the daypart
## (Win95Setup.defrag_daypart, capitalised) and the day from [member estimate_days].
@export var estimate_text: String = "Estimated time finished: %s %s"
## The day in [member estimate_text], by how many days away the run finishes; a later day says
## [member estimate_later], with %d for the days.
@export var estimate_days: Dictionary[int, String] = {0: "today", 1: "tomorrow"}
@export var estimate_later: String = "in %d days"
## The status line and the box's text once the run is done.
@export var complete_text: String = "Defragmentation of drive C is complete."
## The icon of the box that says the run is complete.
@export var complete_icon: Texture2D

## The share of the run that is done, 0 to 1.
var _done: float = 0.0
## A short run, on a drive that isn't fragmented, is going.
var _running: bool = false
## The window shows the computer's run on a fragmented drive.
var _watching: bool = false
var _computer: ComputerState
## Per block: 0 free, 1 in place, 2 fragmented. Shuffled once, then sorted as the run goes.
var _blocks: PackedByteArray = PackedByteArray()
## The box that says the run is complete, while it is open.
var _box: Control

@onready var _map: Control = %Map
@onready var _progress: ProgressBar = %Progress
@onready var _status: Label = %Status
@onready var _start: Button = %Start
@onready var _estimate: Label = %Estimate


func _ready() -> void:
	super()
	var rng := RandomNumberGenerator.new()
	_blocks.resize(block_count)
	for i in block_count:
		var roll := rng.randf()
		_blocks[i] = 0 if roll < 0.3 else (2 if roll < 0.3 + 0.7 * fragmented else 1)
	_map.draw.connect(_draw_map)
	var desktop := get_parent() as Win95Desktop
	_computer = desktop.computer if desktop != null else null
	if _computer != null:
		_computer.changed.connect(_sync_computer)
		Game.changed.connect(_sync_computer)
		_sync_computer()
	_start.pressed.connect(_on_start_pressed)
	%CloseButton.pressed.connect(close)
	closed.connect(_drop_box)
	set_process(false)
	_sync()


func _on_start_pressed() -> void:
	if _fragmented():
		if _computer.setup.defragmenting:
			_computer.stop_defrag()
		else:
			_watching = false
			_done = 0.0
			_computer.start_defrag()
			_running = _computer.setup.defrag_complete  # a run that is due already finishes at once: show it as the short run
		_sync_computer()
		return
	_running = not _running
	_sync()


# Runs the short run on a drive that isn't fragmented.
func _process(delta: float) -> void:
	_done = minf(1.0, _done + delta / run_seconds)
	if _done >= 1.0:
		_running = false
		finished.emit()
		_open_box.call_deferred()
	_sync()


func _fragmented() -> bool:
	return _computer != null and _computer.setup != null and _computer.setup.fragmented


# Follows the computer's run: its progress while it lasts, complete with the box once it is done,
# and back to the start when it stopped.
func _sync_computer() -> void:
	var setup := _computer.setup
	if setup == null:
		return
	if setup.defragmenting:
		_watching = true
		_done = Game.defrag_progress(setup)
	elif setup.defrag_complete:
		if not _running:
			_watching = false
			if _done < 1.0:
				_done = 1.0
				finished.emit()
			_open_box.call_deferred()  # once the window is laid out, for belong_to
	elif _watching:
		_watching = false
		_done = 0.0 if setup.fragmented else 1.0
	_sync()


func _open_box() -> void:
	var desktop := get_parent() as Win95Desktop
	if is_instance_valid(_box) or desktop == null or is_queued_for_deletion():
		return
	_box = desktop.open(_MESSAGE, false)
	_box.closed.connect(_box.queue_free)
	_box.call(&"inform", %TitleBar.title, complete_text, complete_icon)
	_box.connect(&"answered", _on_box_answered)
	_box.call(&"belong_to", self)


func _on_box_answered(_button: String) -> void:
	_box = null
	if _computer != null:
		_computer.confirm_defrag()


# Closing Disk Defragmenter, also by a power cut or End Task, takes its box along, unanswered.
func _drop_box() -> void:
	if is_instance_valid(_box):
		_box.disconnect(&"answered", _on_box_answered)
		_box.hide()  # so that Win95Desktop.close_all doesn't close it, which answers OK
		_box.queue_free()
	_box = null


func _sync() -> void:
	set_process(_running)
	_start.disabled = _done >= 1.0
	_start.text = "Pause" if _running or _watching else "Start"
	_progress.value = _done * 100.0
	if _done >= 1.0:
		_status.text = complete_text
	elif _running or _watching:
		_status.text = "Defragmenting file system..."
	var setup := _computer.setup if _computer != null else null
	_estimate.visible = setup != null and setup.defragmenting
	if _estimate.visible:
		var days := Game.defrag_day(setup) - Game.day_number
		var day_text := estimate_days[days] if estimate_days.has(days) else estimate_later % days
		_estimate.text = estimate_text % [String(setup.defrag_daypart).capitalize(), day_text]
	_map.queue_redraw()


func _draw_map() -> void:
	var used := 0
	for b in _blocks:
		used += 1 if b != 0 else 0
	var sorted := int(used * _done)
	var columns := 40
	var cell := Vector2(_map.size.x / columns, _map.size.y / ceilf(float(block_count) / columns))
	var drawn := 0  # used blocks so far: the sorted ones moved to the front, so as many blocks are free further on
	for i in block_count:
		var color := free_color
		if i < sorted:
			color = used_color
			drawn += 1
		elif _blocks[i] != 0 and drawn < used:
			color = fragment_color if _blocks[i] == 2 else used_color
			drawn += 1
		@warning_ignore("integer_division")
		var at := Vector2(i % columns, i / columns) * cell
		_map.draw_rect(Rect2(at + Vector2.ONE, cell - Vector2(2, 2)), color)
