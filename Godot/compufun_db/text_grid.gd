class_name TextGrid
extends RefCounted
## A text-mode screen: a character, a foreground and a background colour per cell, which CompuFunDB
## draws in its VGA font; and the palette that the work computer's programs paint with, which
## CompuFunDB sets from its exports.

var columns: int
var rows: int
var chars: PackedStringArray = []
var fg: PackedColorArray = []
var bg: PackedColorArray = []
var background: Color = Color.BLACK
var text_color: Color = Color(0.667, 0.667, 0.667)
var bright_color: Color = Color.WHITE
var dim_color: Color = Color(0.333, 0.333, 0.333)
## The CompuFun red of the bars, the headers and the selection.
var bar_color: Color = Color(0.89, 0, 0)


func _init(width: int, height: int) -> void:
	columns = width
	rows = height
	clear()


## Blanks every cell: a space in [member text_color] on [member background].
func clear() -> void:
	chars.resize(columns * rows)
	chars.fill(" ")
	fg.resize(columns * rows)
	fg.fill(text_color)
	bg.resize(columns * rows)
	bg.fill(background)


## Writes [param text] from cell ([param x], [param y]) rightwards, cut at the right edge; a row
## outside the screen writes nothing.
func put(x: int, y: int, text: String, color: Color, back: Color = background) -> void:
	if y < 0 or y >= rows:
		return
	for i: int in text.length():
		if x + i >= columns:
			return
		if x + i < 0:
			continue
		var cell := y * columns + x + i
		chars[cell] = text[i]
		fg[cell] = color
		bg[cell] = back


## Fills row [param y] in [param color], [param left] at its start and [param right] at its end.
func bar(y: int, left: String, right: String, color: Color) -> void:
	put(0, y, left.rpad(columns - right.length()) + right, bright_color, color)


## The characters of row [param y].
func row_text(y: int) -> String:
	return "".join(chars.slice(y * columns, (y + 1) * columns))
