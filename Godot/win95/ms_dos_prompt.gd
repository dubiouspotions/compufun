extends "res://win95/window.gd"
## The MS-DOS Prompt: type a command and press Enter. A DosShell runs it on the computer's drive C
## (drive_c here when the window isn't on a computer's desktop); EXIT closes the window. While it is
## the active window, the prompt has the focus with a blinking cursor and takes every key, so typing
## never reaches the game; Esc clears the line, as in DOS.

const BANNER: String = "Microsoft(R) Windows 95\n   (C)Copyright Microsoft Corp 1981-1995.\n\n"

## The top folder of drive C when the window isn't on a computer's desktop, as in a scene preview.
@export var drive_c: Array[Win95File] = []

## Everything on the screen above the prompt.
var _log: String = ""
var _shell := DosShell.new()

@onready var _output: Label = %Output
@onready var _prompt: Label = %Prompt
@onready var _command: LineEdit = %Command
@onready var _scroll: ScrollContainer = %Scroll


func _ready() -> void:
	super()
	_log = BANNER
	_shell.path = ["WINDOWS"]
	_shell.version = "Windows 95. [Version 4.00.950]"
	_shell.more_help = ["EXIT     Closes the MS-DOS Prompt."]
	_shell.cleared.connect(func() -> void: _log = "")
	_shell.exited.connect(close)
	_command.text_submitted.connect(_on_submitted)
	# The range changes once the new text is laid out, which can be a frame or more after _sync.
	_scroll.get_v_scroll_bar().changed.connect(_scroll_to_end)
	# Tab would move the focus out of the prompt.
	_command.focus_next = NodePath(".")
	_command.focus_previous = NodePath(".")
	# The field would swallow Esc before _unhandled_key_input sees it.
	_command.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"ui_cancel"):
			_command.clear()
			_command.accept_event())
	var desktop := get_parent() as Win95Desktop
	if desktop != null:
		desktop.windows_changed.connect(_sync_focus)
	_sync()
	_sync_focus.call_deferred()


func _unhandled_key_input(_event: InputEvent) -> void:
	if not _is_active():
		return
	get_viewport().set_input_as_handled()


## Runs [param line] as if the player typed it, and returns what it printed.
func run(line: String) -> String:
	_shell.drive = _drive()
	return _shell.run(line)


func _on_submitted(line: String) -> void:
	var said := "%s%s\n" % [_prompt.text, line]
	_command.clear()
	_log += said
	var printed := run(line)
	if printed != "":
		_log += printed + "\n"
	_sync()


# The top folder of drive C: the computer's, or drive_c off a desktop.
func _drive() -> Array:
	var desktop := get_parent() as Win95Desktop
	var computer := desktop.computer if desktop != null else null
	return computer.setup.drive_c if computer != null and computer.setup != null else drive_c


## The prompt has the focus exactly while this is the desktop's active window.
func _sync_focus() -> void:
	if _is_active():
		if not _command.has_focus():
			_command.grab_focus()
	elif _command.has_focus():
		_command.release_focus()


func _is_active() -> bool:
	var desktop := get_parent() as Win95Desktop
	return is_visible_in_tree() and (desktop == null or desktop.active_window() == self)


func _sync() -> void:
	_output.text = _log.trim_suffix("\n")
	_output.visible = _output.text != ""
	_shell.drive = _drive()
	_prompt.text = _shell.prompt()


func _scroll_to_end() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
