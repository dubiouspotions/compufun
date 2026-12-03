extends TextureRect
## The monitor picture at the top of Display Properties, in the scheme's 3D colours. Its screen
## shows a 640 x 480 desktop scaled down, a fixed picture, or a screensaver's miniature.

static var _palette: Win95Palette = preload("res://win95/theme/palette.tres")
const _WIN95 := preload("res://win95/win95.gd")

## A picture of the whole screen, shown 1:1 instead of the desktop; null shows the desktop.
@export var picture: Texture2D:
	set(value):
		picture = value
		if is_node_ready():
			_sync()

var _saver: Saver

@onready var _desktop: Control = %Desktop
@onready var _wallpaper: TextureRect = %Wallpaper
@onready var _picture: TextureRect = %Picture


func _ready() -> void:
	_palette.changed.connect(_recolour)
	_recolour()
	var screen: Control = %Screen
	_desktop.scale = screen.size / _desktop.size
	_sync()


## Shows the desktop with [param wallpaper], tiled or centred as the real desktop shows it; null
## shows the bare desktop. Returns true when the wallpaper tiles.
func show_wallpaper(wallpaper: Texture2D) -> bool:
	_wallpaper.texture = wallpaper
	if wallpaper == null:
		return false
	_wallpaper.stretch_mode = _WIN95.wallpaper_stretch(wallpaper, _desktop.size.x)
	return _wallpaper.stretch_mode == TextureRect.STRETCH_TILE


## Plays [param saver] on the screen as a miniature, over the desktop and the picture, and frees the
## saver that played before; null frees it and shows what was under it again. Sets the saver's
## [member Saver.preview_scale] to the screen's size over the desktop's.
func play(saver: Saver) -> void:
	if is_instance_valid(_saver):
		_saver.queue_free()
	_saver = saver
	if saver != null:
		var screen: Control = %Screen
		saver.preview_scale = screen.size.x / _desktop.size.x
		saver.set_anchors_preset(Control.PRESET_FULL_RECT)
		screen.add_child(saver)
	_sync()


## The saver that plays on the screen, or null.
func playing() -> Saver:
	return _saver if is_instance_valid(_saver) else null


func _sync() -> void:
	var playing_saver := playing() != null
	_picture.texture = picture
	_picture.visible = picture != null and not playing_saver
	_desktop.visible = picture == null and not playing_saver


func _recolour() -> void:
	var shader := material as ShaderMaterial
	for colour: StringName in [&"face_color", &"shadow_color", &"highlight_color", &"dark_shadow_color"]:
		shader.set_shader_parameter(colour, _palette.get(colour))
