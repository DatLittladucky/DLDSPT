@tool
extends Node3D
## The world outside the house: the clock, the sun, the sky and the weather.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const GROUND := preload("res://shaders/ground.gdshader")

## How much sun gets through, how grey the sky is, and how much colder it gets.
const WEATHERS := {
	"clear": {"sun": 1.0, "grey": 0.0, "colder": 0.0},
	"cloudy": {"sun": 0.3, "grey": 0.8, "colder": 3.0},
	"rain": {"sun": 0.15, "grey": 1.0, "colder": 6.0},
	"storm": {"sun": 0.05, "grey": 1.0, "colder": 8.0},
	"snow": {"sun": 0.25, "grey": 0.9, "colder": 26.0},
	"fog": {"sun": 0.2, "grey": 1.0, "colder": 5.0},
}
const FREEZING := 32.0
const DAY := 86400.0

@export_enum("clear", "cloudy", "rain", "storm", "snow", "fog") var weather := "clear"

## Local time in seconds, as if this time zone were UTC. Runs with the game clock.
var now := 0.0

var _sun: DirectionalLight3D
var _world: Environment
var _sky := ProceduralSkyMaterial.new()
var _ground := ShaderMaterial.new()
var _falling := {}  # weather -> its particle emitters
var _sunny := 1.0
var _grey := 0.0
var _snow := 0.0
var _wet := 0.0
var _flash := 0.0
var _next_flash := 5.0
var _until_repaint := 0.0


func _ready() -> void:
	now = Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())
	_build_ground()
	_build_sky()
	set_weather(weather)
	_sunny = WEATHERS[weather].sun
	_grey = WEATHERS[weather].grey
	_repaint()


func hour() -> float:
	return fposmod(now, DAY) / 3600.0


## Move the clock forward to this hour of the day, today or tomorrow.
func set_hour(wanted: float) -> void:
	now += fposmod(wanted * 3600.0 - fposmod(now, DAY), DAY)
	_repaint()


func time_text() -> String:
	return Time.get_datetime_string_from_unix_time(int(now), true)


## 0 at night, 1 in full daylight.
func daylight() -> float:
	return smoothstep(-0.12, 0.25, _sun_height())


func _sun_height() -> float:
	return sin((hour() - 6.0) / 24.0 * TAU)


func temperature() -> float:
	var usual := 52.0 + 8.0 * cos((hour() - 15.0) / 24.0 * TAU) - float(WEATHERS[weather].colder)
	return minf(usual, FREEZING - 2.0) if weather == "snow" else usual


func set_weather(wanted: String) -> void:
	weather = wanted
	for kind: String in ["rain", "storm", "snow"]:
		if kind == weather and not _falling.has(kind):
			_falling[kind] = _make_it_fall(kind)
		for emitter in _falling.get(kind, []):
			emitter.emitting = kind == weather


# ---------- building ----------
func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	_ground.shader = GROUND
	Shapes.add(self, plane, Vector3(4, -0.06, 6), _ground)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.STRUCTURE
	Shapes.collide(body, Vector3(80, 1, 80), Vector3(4, -0.5, 6))
	add_child(body)


func _build_sky() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 45.0
	add_child(_sun)
	_world = Environment.new()
	_world.background_mode = Environment.BG_SKY
	_world.sky = Sky.new()
	_world.sky.sky_material = _sky
	_world.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_world.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world.tonemap_white = 4.0
	_world.fog_mode = Environment.FOG_MODE_DEPTH
	_world.fog_density = 1.0
	_world.fog_enabled = true
	var holder := WorldEnvironment.new()
	holder.environment = _world
	add_child(holder)


## Four emitters around the house, so nothing falls through the roof.
func _make_it_fall(kind: String) -> Array[CPUParticles3D]:
	var emitters: Array[CPUParticles3D] = []
	for strip: Rect2 in [Rect2(-14, -8, 34, 7.6), Rect2(-14, 12.2, 34, 7.6), Rect2(-14, -0.4, 13.6, 12.6), Rect2(14.4, -0.4, 5.6, 12.6)]:
		var emitter := CPUParticles3D.new()
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		emitter.emission_box_extents = Vector3(strip.size.x / 2, 0.5, strip.size.y / 2)
		emitter.position = Vector3(strip.get_center().x, 7.0, strip.get_center().y)
		emitter.direction = Vector3.DOWN
		emitter.gravity = Vector3.ZERO
		var mesh := BoxMesh.new()
		if kind == "snow":
			mesh.size = Vector3(0.02, 0.02, 0.02)
			mesh.material = Shapes.paint(Color(1, 1, 1, 0.9))
			emitter.spread = 25.0
			emitter.initial_velocity_min = 0.9
			emitter.initial_velocity_max = 1.4
			emitter.lifetime = 7.0
			emitter.amount = int(strip.get_area() * 5.0)
		else:
			mesh.size = Vector3(0.008, 0.45, 0.008)
			mesh.material = Shapes.paint(Color(0.75, 0.82, 0.95, 0.35))
			emitter.spread = 2.0
			emitter.initial_velocity_min = 9.0
			emitter.initial_velocity_max = 11.0
			emitter.lifetime = 0.75
			emitter.amount = int(strip.get_area() * (3.5 if kind == "storm" else 1.8))
		emitter.mesh = mesh
		emitter.preprocess = emitter.lifetime
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(emitter)
		emitters.append(emitter)
	return emitters


# ---------- passing time ----------
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	now += delta
	var goal: Dictionary = WEATHERS[weather]
	_sunny = move_toward(_sunny, goal.sun, delta * 0.3)
	_grey = move_toward(_grey, goal.grey, delta * 0.3)
	_snow = move_toward(_snow, 1.0 if weather == "snow" else 0.0, delta / (25.0 if weather == "snow" else 90.0))
	_wet = move_toward(_wet, 1.0 if weather in ["rain", "storm"] else 0.0, delta / 15.0)
	if weather == "storm":
		_next_flash -= delta
		if _next_flash <= 0.0:
			_flash = 1.0
			_next_flash = 0.15 if randf() < 0.4 else randf_range(4.0, 14.0)
	_until_repaint -= delta
	if _flash > 0.0 or _until_repaint <= 0.0:
		_until_repaint = 0.2
		_repaint()
	_flash = maxf(0.0, _flash - delta * 6.0)


func _repaint() -> void:
	if _sun == null:
		return
	var height := _sun_height()
	var day := daylight()
	var golden := smoothstep(0.0, 0.12, day) * (1.0 - smoothstep(0.1, 0.45, height)) * (1.0 - _grey)
	if height > -0.06:
		var turn := (hour() - 6.0) / 24.0 * TAU
		_sun.look_at_from_position(Vector3(cos(turn), maxf(height, 0.04), 0.45) * 50.0, Vector3.ZERO)
		_sun.light_color = Color("fff4e3").lerp(Color("ff9d52"), golden)
		_sun.light_energy = 1.3 * smoothstep(-0.05, 0.2, height) * _sunny
	else:
		_sun.look_at_from_position(Vector3(-20, 40, 15), Vector3.ZERO)
		_sun.light_color = Color("9db8ff")
		_sun.light_energy = 0.07 * (1.0 - 0.7 * _grey)
	_sun.light_energy += _flash * 2.5

	var top := Color("03050d").lerp(Color("2f6db5"), day)
	var horizon := Color("0a0f1e").lerp(Color("a9cbe6"), day).lerp(Color("f0a261"), golden)
	var cloud := Color("0c0e13").lerp(Color("8f979f"), day)
	top = top.lerp(cloud, _grey).lightened(_flash * 0.5)
	horizon = horizon.lerp(cloud.lightened(0.1), _grey).lightened(_flash * 0.5)
	_sky.sky_top_color = top
	_sky.sky_horizon_color = horizon
	_sky.ground_horizon_color = horizon
	_sky.ground_bottom_color = horizon.darkened(0.5)

	_world.ambient_light_color = Color("7f95d6").lerp(Color("dfe9f5"), day).lerp(Color("ffd9b8"), golden * 0.5)
	_world.ambient_light_energy = lerpf(0.028, 0.4, day) * lerpf(1.0, 0.75, _grey) + _flash * 0.25
	# There is always a little haze, so the ground melts into the horizon.
	var foggy := weather == "fog"
	_world.fog_depth_begin = 5.0 if foggy else 25.0
	_world.fog_depth_end = 26.0 if foggy else 170.0
	_world.fog_light_color = cloud.lightened(0.15 * day) if foggy else horizon
	_world.fog_sky_affect = 1.0 if foggy else 0.0
	if is_inside_tree():
		get_tree().call_group("walls", "let_in", horizon.lerp(Color.WHITE, 0.45), 0.85 * day * lerpf(1.0, 0.6, _grey) + _flash)
	_ground.set_shader_parameter("snow", _snow)
	_ground.set_shader_parameter("wet", _wet)
