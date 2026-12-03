class_name DosScreen
extends RefCounted
## The work computer's DOS prompt in text mode, which Ctrl+C in CompuFunDB drops to: what DOS printed,
## the prompt, and the line that the player types; its DosShell runs the line on Enter.

## The most lines that the screen keeps above the prompt.
const KEPT_LINES: int = 200
## The longest line that DOS takes.
const LINE_LENGTH: int = 127

var shell := DosShell.new()
## What DOS printed, line by line, above the prompt.
var lines: PackedStringArray = []
## What the player typed at the prompt.
var typed: String = ""


func _init(drive: Array) -> void:
	shell.drive = drive
	shell.cleared.connect(func() -> void: lines.clear())


## Adds [param text] to the screen, line by line.
func print_text(text: String) -> void:
	lines.append_array(text.split("\n"))
	if lines.size() > KEPT_LINES:
		lines = lines.slice(lines.size() - KEPT_LINES)


## Handles [param key] as DOS does: letters type, Backspace erases, Enter runs the line, Ctrl+C
## drops it, Esc clears it. False only for Esc on an empty line, which leaves the screen to the game.
func key(event: InputEventKey) -> bool:
	if event.keycode == KEY_C and event.ctrl_pressed:
		print_text(shell.prompt() + typed + "^C")
		typed = ""
		return true
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			var line := typed
			typed = ""
			print_text(shell.prompt() + line)
			var printed := shell.run(line)
			if printed != "":
				print_text("\n" + printed + "\n")
		KEY_BACKSPACE:
			typed = typed.left(-1)
		KEY_ESCAPE:
			if typed == "":
				return false
			typed = ""
		_:
			if event.unicode >= 32 and event.unicode < 127 and not event.is_command_or_control_pressed() and not event.alt_pressed:
				typed = (typed + char(event.unicode)).left(LINE_LENGTH)
	return true


## Paints the screen's last rows on [param grid], with the cursor after the typed line while
## [param cursor_on].
func paint(grid: TextGrid, cursor_on: bool) -> void:
	var screen: PackedStringArray = []
	for line: String in lines + PackedStringArray([shell.prompt() + typed + ("_" if cursor_on else "")]):
		while line.length() > grid.columns:
			screen.append(line.left(grid.columns))
			line = line.substr(grid.columns)
		screen.append(line)
	var first := maxi(screen.size() - grid.rows, 0)
	for i: int in range(first, screen.size()):
		grid.put(0, i - first, screen[i], grid.text_color)
