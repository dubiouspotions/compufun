class_name Outside
extends Node3D
## The world outside the shop windows: the back alley, the sky, the sun (moonlight at night), the
## lamps, the fog and the rain. It shows the time of day of Game.daypart (before dawn while the shop
## is CLOSED in the morning), and the weather. The colour gradients go over one day: the left end is
## midnight, the middle is noon. While it rains, two loops of the same rain play: RainShut on the Shop
## bus, muffled and faint, as heard through the shut door and windows, and RainOpen on the Street bus,
## which the door opens up as it swings (ShopDoor).

## The time of day in hours, 0 to 24. Setting it stops a running ease to the next daypart.
@export_range(0.0, 24.0, 0.01) var hour: float = 13.0:
	set(value):
		if _easing != null and not _easing_step:
			_easing.kill()
			_easing = null
		hour = fposmod(value, 24.0)
		if is_node_ready():
			_apply()
## Real minutes for one full day, for the debug menu. 0 stops the clock; the game keeps it at 0.
@export_range(0.0, 120.0, 0.5) var day_minutes: float = 0.0
## The [member hour] that each Game.Daypart shows. Before the first day, [member hour] stays.
@export_range(0.0, 24.0, 0.01) var morning_hour: float = 9.0
## The [member hour] of the morning while the shop is still CLOSED: before dawn, so the shop looks shut.
@export_range(0.0, 24.0, 0.01) var closed_hour: float = 5.5
@export_range(0.0, 24.0, 0.01) var midday_hour: float = 13.0
@export_range(0.0, 24.0, 0.01) var afternoon_hour: float = 19.0
@export_range(0.0, 24.0, 0.01) var evening_hour: float = 20.0
@export_range(0.0, 24.0, 0.01) var night_hour: float = 23.0
## The real seconds that the sky, the light and the lamps take to run forward to the next daypart's
## hour within a day, easing in and out. A new day, or a jump of the game state (Game.jump), shows
## its hour at once, and so does 0.
@export_range(0.0, 30.0, 0.5) var daypart_seconds: float = 6.0
## The real seconds that the sky, the light and the lamps take to run from [member closed_hour] to
## [member morning_hour] as the player opens the shop. 0 jumps.
@export_range(0.0, 10.0, 0.1) var opening_seconds: float = 1.5
## Whether it rains now. Day.rain sets it whenever the day or the daypart changes; the debug menu can
## change it in between.
@export var raining: bool = false:
	set(value):
		raining = value
		if is_node_ready():
			_apply()
@export var sky_top: Gradient
@export var sky_horizon: Gradient
@export var sun_color: Gradient
## The ambient light everywhere, the shop's inside too. The outside gets the skylight on top.
@export var ambient_color: Gradient
@export var ambient_energy: Curve
## The energy at full daylight of the skylight: light from the sky that reaches only the outside,
## so that the outside looks brighter than the shop by day. Its colour is the sky's horizon colour.
@export var skylight_energy: float = 4.0
## How much rain greys and darkens the sky and the light, 0 to 1.
@export_range(0.0, 1.0) var rain_gloom: float = 0.55
## The fog density without rain and with rain. More fog makes the distance softer.
@export var fog_clear: float = 0.012
@export var fog_rain: float = 0.04
@export var moon_color: Color = Color(0.6, 0.7, 1.0)
@export var moon_energy: float = 0.15
## A factor on the night brightness of every lamp (the lights in the group "lamp"). Each light keeps
## its own energy from the scene; the lamps fade in at dusk.
@export var lamp_brightness: float = 1.0

var _lamps: Array[Light3D] = []
var _lamp_energy: Array[float] = []
var _glows: Array[Node3D] = []
var _shown_daypart: int = -1
var _shown_closed: bool = false
var _shown_day: Day
var _shown_jump: int = -1
var _easing: Tween
var _easing_seconds: float = 0.0
var _easing_step: bool = false

@onready var _sun: DirectionalLight3D = %Sun
@onready var _skylight: DirectionalLight3D = %Skylight
@onready var _environment: WorldEnvironment = %Environment
@onready var _rain: CPUParticles3D = %Rain
@onready var _rain_open: AudioStreamPlayer = %RainOpen
@onready var _rain_shut: AudioStreamPlayer = %RainShut


func _ready() -> void:
	add_to_group(&"outside")
	for node: Node in find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).layers |= _skylight.light_cull_mask
	# The groups reach into instanced props too, such as the lights of each lamp post.
	for node: Node in get_tree().get_nodes_in_group(&"lamp"):
		if is_ancestor_of(node) and node is Light3D:
			_lamps.append(node as Light3D)
			_lamp_energy.append((node as Light3D).light_energy)
	for node: Node in get_tree().get_nodes_in_group(&"lamp_glow"):
		if is_ancestor_of(node) and node is Node3D:
			_glows.append(node as Node3D)
	_apply()
	Game.changed.connect(_follow_game)
	_follow_game()


## The hour that [param daypart] (a Game.Daypart) shows, or [member hour] for NONE. With
## [param closed], the morning shows [member closed_hour].
func hour_of(daypart: int, closed: bool = false) -> float:
	match daypart:
		Game.Daypart.MORNING:
			return closed_hour if closed else morning_hour
		Game.Daypart.MIDDAY:
			return midday_hour
		Game.Daypart.AFTERNOON:
			return afternoon_hour
		Game.Daypart.EVENING:
			return evening_hour
		Game.Daypart.NIGHT:
			return night_hour
		_:
			return hour


# Only on a change of day, daypart or opening, so the debug menu can set another hour or weather until the next one.
func _follow_game() -> void:
	var closed := Game.phase == Game.Phase.CLOSED
	if Game.daypart == _shown_daypart and closed == _shown_closed and Game.day == _shown_day and Game.jump == _shown_jump:
		return
	var stepped := _shown_day != null and Game.day == _shown_day and Game.jump == _shown_jump
	var opened := stepped and _shown_closed and not closed
	_shown_daypart = Game.daypart
	_shown_closed = closed
	_shown_day = Game.day
	_shown_jump = Game.jump
	var target := hour_of(Game.daypart, closed)
	var ahead := fposmod(target - hour, 24.0)
	var seconds := opening_seconds if opened else daypart_seconds
	if stepped and seconds > 0.0 and ahead > 0.0 and ahead <= 12.0:
		_ease_hour(hour + ahead, seconds)
	else:
		hour = target
	if Game.day != null:
		raining = Game.day.rain


## The real seconds until [member hour] reaches the daypart's hour, while it runs forward to it; 0
## when it shows it.
func seconds_to_daypart() -> float:
	return maxf(_easing_seconds - _easing.get_total_elapsed_time(), 0.0) if _easing != null else 0.0


func _ease_hour(to: float, seconds: float) -> void:
	if _easing != null:
		_easing.kill()
	_easing_seconds = seconds
	_easing = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_easing.tween_method(_ease_step, hour, to, seconds)
	_easing.tween_callback(func() -> void: _easing = null)


func _ease_step(value: float) -> void:
	_easing_step = true
	hour = value
	_easing_step = false


func _process(delta: float) -> void:
	if day_minutes > 0.0:
		hour = hour + delta * 24.0 / (day_minutes * 60.0)


func _apply() -> void:
	var t := hour / 24.0
	var gloom := rain_gloom if raining else 0.0
	var horizon := _grey(sky_horizon.sample(t), gloom)
	var environment := _environment.environment
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = _grey(sky_top.sample(t), gloom)
	sky.sky_horizon_color = horizon
	sky.ground_horizon_color = horizon.darkened(0.1)
	sky.ground_bottom_color = horizon.darkened(0.5)
	environment.fog_light_color = horizon
	environment.fog_density = fog_rain if raining else fog_clear
	environment.ambient_light_color = _grey(ambient_color.sample(t), gloom)
	environment.ambient_light_energy = ambient_energy.sample(t) * (1.0 - 0.3 * gloom)
	# Daylight is 1 at noon, 0 at 6 and 18, below 0 at night (then the light is the moon).
	var daylight := sin((hour - 6.0) / 12.0 * PI)
	var elevation := absf(daylight) * 60.0 + 4.0
	var azimuth := lerpf(-60.0, 60.0, fposmod(hour - 6.0, 12.0) / 12.0)
	# Rotated 180 degrees, the light falls in through the windows; the sun shows outside them.
	_sun.rotation_degrees = Vector3(-elevation, 180.0 + azimuth, 0.0)
	if daylight > 0.0:
		_sun.light_color = sun_color.sample(t)
		_sun.light_energy = clampf(daylight * 3.0, 0.0, 1.0) * (1.0 - 0.7 * gloom)
	else:
		_sun.light_color = moon_color
		_sun.light_energy = moon_energy * clampf(-daylight * 3.0, 0.0, 1.0) * (1.0 - 0.7 * gloom)
	_skylight.light_color = horizon
	_skylight.light_energy = skylight_energy * clampf(daylight * 3.0, 0.0, 1.0) * (1.0 - 0.7 * gloom)
	# The lamps: off in daylight, rain or shine; on from dusk to dawn.
	var dark := 1.0 - clampf(daylight * 4.0, 0.0, 1.0)
	for i: int in _lamps.size():
		_lamps[i].light_energy = _lamp_energy[i] * lamp_brightness * dark
		_lamps[i].visible = dark > 0.01
	for glow: Node3D in _glows:
		glow.visible = dark > 0.25
	_rain.emitting = raining
	for loop: AudioStreamPlayer in [_rain_open, _rain_shut]:  # started together, so they stay in step
		if loop.playing != raining:
			if raining:
				loop.play()
			else:
				loop.stop()


static func _grey(color: Color, amount: float) -> Color:
	var luminance := color.get_luminance() * 0.8
	return color.lerp(Color(luminance, luminance, luminance), amount)
