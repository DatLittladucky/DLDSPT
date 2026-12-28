@tool
extends Node3D
## The world outside the house: the clock, the sun, the sky and the weather.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const Manchester := preload("res://scripts/manchester.gd")
const GROUND := preload("res://shaders/ground.gdshader")
const GRASS := preload("res://shaders/grass.gdshader")
const SKY := preload("res://shaders/sky.gdshader")

## How much sun gets through, how grey the sky is, and how much colder it gets.
const WEATHERS := {
	"clear": {"sun": 1.0, "grey": 0.0, "colder": 0.0},
	"cloudy": {"sun": 0.3, "grey": 0.8, "colder": 1.5},
	"rain": {"sun": 0.15, "grey": 1.0, "colder": 3.0},
	"storm": {"sun": 0.05, "grey": 1.0, "colder": 4.0},
	"snow": {"sun": 0.25, "grey": 0.9, "colder": 8.0},
	"fog": {"sun": 0.2, "grey": 1.0, "colder": 2.0},
}
const FREEZING := 0.0
## A little below the floors, or the two would flicker where they overlap.
const GROUND_LEVEL := -0.04
const DAY := 86400.0

@export_enum("clear", "cloudy", "rain", "storm", "snow", "fog") var weather := "clear"

## Local time in seconds, as if this time zone were UTC. Runs with the game clock.
var now := 0.0

## Somebody chose the weather, so it stays.
var _picked := false
var _until_change := randf_range(1200.0, 3600.0)

var _sun: DirectionalLight3D
var _world: Environment
var _sky := ShaderMaterial.new()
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
	var utc := Time.get_unix_time_from_system()
	now = utc + Manchester.hours_from_utc(utc) * 3600.0
	_build_ground()
	_build_sky()
	_show_weather(weather)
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
	return smoothstep(-0.12, 0.25, sun().y)


## The direction of the sun.
func sun() -> Vector3:
	return Manchester.sun(now)


## Today's, as "HH:MM".
func sunrise_and_sunset() -> Array:
	return Manchester.sunrise_and_sunset(now).map(func(t: float) -> String: return Time.get_time_string_from_unix_time(int(t + 30.0)).left(5))


func temperature() -> float:
	var usual := Manchester.temperature(now) - float(WEATHERS[weather].colder)
	if weather == "snow":
		return minf(usual, FREEZING - 1.0)
	return maxf(usual, FREEZING + 1.0) if weather in ["rain", "storm"] else usual  # colder than that, and it would not be rain


## Choose the weather, which then stays until leave_weather_alone().
func set_weather(wanted: String) -> void:
	_picked = true
	_show_weather(wanted)


## Go back to whatever the weather does around here.
func leave_weather_alone() -> void:
	_picked = false


## Seconds until the local weather turns again.
func wait_for_change(seconds: float) -> void:
	_until_change = seconds


func _change_weather() -> void:
	var odds: Dictionary = Manchester.odds(now)
	var pick := randf() * float(odds.values().reduce(func(a: float, b: float) -> float: return a + b))
	for kind: String in odds:
		pick -= odds[kind]
		if pick <= 0.0:
			_show_weather(kind)
			break


func _show_weather(wanted: String) -> void:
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
	var floor_of_the_woods := _leaf_litter() if wild else null
	Shapes.add(self, plane, Vector3(4, GROUND_LEVEL, 6), floor_of_the_woods if wild else _ground)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.STRUCTURE
	Shapes.collide(body, Vector3(80, 1, 80), Vector3(4, -0.5, 6))
	add_child(body)
	if wild:
		_tree_line()
		return
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = _grass()
	grass.material_override = ShaderMaterial.new()
	grass.material_override.shader = GRASS
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	_tree_line()


static var _tufts: MultiMesh
static var _horizon: Mesh

## Open country: bare earth and no garden, street or lawn.
@export var wild := false

var _window_shadows := true


static func forget() -> void:
	_tufts = null
	_horizon = null


## Brown and green patches, for ground nobody looks after.
func _leaf_litter() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	var colours := Gradient.new()
	colours.offsets = [0.25, 0.5, 0.75]
	colours.colors = [Color("241c12"), Color("3a2f1d"), Color("2c3820")]
	var picture := NoiseTexture2D.new()
	picture.noise = noise
	picture.color_ramp = colours
	picture.seamless = true
	var look := StandardMaterial3D.new()
	look.albedo_texture = picture
	look.uv1_scale = Vector3(30, 30, 30)
	look.roughness = 1.0
	return look


## Tufts all over the lawn, and longer ones where no mower gets: along walls and fences, and around the trees.
func _grass() -> MultiMesh:
	if _tufts:
		return _tufts
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var places: Array[Transform3D] = []
	for lawn: Array in [[Rect2(-7.5, -3.0, 6.4, 7.7), 1500], [Rect2(-7.5, 6.1, 6.4, 1.9), 420], [Rect2(-7.5, 11.6, 6.4, 6.0), 900], [Rect2(0.3, 12.9, 13.7, 2.5), 700],
			[Rect2(14.1, -2.4, 6.3, 8.9), 1700], [Rect2(18.6, 6.6, 1.8, 4.7), 260], [Rect2(14.1, 11.4, 6.3, 4.0), 700], [Rect2(1.0, -2.4, 13.0, 2.2), 700], [Rect2(-9.0, -3.0, 0.16, 20.0), 90]]:
		for i: int in lawn[1]:
			var area: Rect2 = lawn[0]
			_tuft(places, dice, area.position + area.size * Vector2(dice.randf(), dice.randf()), dice.randf_range(0.6, 1.25))
	for edge: Array in [[Vector2(-7.5, 4.72), Vector2(-2.3, 4.72)], [Vector2(-7.5, 6.08), Vector2(-2.3, 6.08)], [Vector2(-7.5, 8.05), Vector2(-1.1, 8.05)], [Vector2(-7.5, 11.55), Vector2(-1.1, 11.55)],
			[Vector2(14.15, 6.5), Vector2(18.5, 6.5)], [Vector2(18.55, 6.6), Vector2(18.55, 11.2)], [Vector2(14.15, 11.3), Vector2(18.5, 11.3)], [Vector2(20.35, -2.4), Vector2(20.35, 15.4)], [Vector2(14.15, -0.1), Vector2(14.15, 6.4)]]:
		for i in int(edge[0].distance_to(edge[1]) * 14.0):
			_tuft(places, dice, edge[0].lerp(edge[1], dice.randf()) + Vector2(dice.randf_range(-0.06, 0.06), dice.randf_range(-0.06, 0.06)), dice.randf_range(1.2, 2.4))
	_tufts = MultiMesh.new()
	_tufts.transform_format = MultiMesh.TRANSFORM_3D
	_tufts.mesh = _blades(dice)
	_tufts.instance_count = places.size()
	for i in places.size():
		_tufts.set_instance_transform(i, places[i])
	return _tufts


func _tuft(places: Array[Transform3D], dice: RandomNumberGenerator, at: Vector2, long: float) -> void:
	places.append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(1.0, long, 1.0)), Vector3(at.x, GROUND_LEVEL, at.y)))


## One tuft: nine blades that lean every which way.
func _blades(dice: RandomNumberGenerator) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var heights := PackedVector2Array()
	for i in 9:
		var root := Vector3(dice.randf_range(-0.09, 0.09), 0, dice.randf_range(-0.09, 0.09))
		var across := Vector3.RIGHT.rotated(Vector3.UP, dice.randf() * TAU) * 0.011  # St. Augustine grass is broad
		var tip := root + Vector3(dice.randf_range(-0.045, 0.045), dice.randf_range(0.05, 0.085), dice.randf_range(-0.045, 0.045))
		points.append_array([root - across, root + across, tip])
		normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
		heights.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.DOWN])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = heights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Trees all around, so far off that they are one uneven edge between the land and the sky.
func _tree_line() -> void:
	if _horizon:
		Shapes.add(self, _horizon, Vector3.ZERO, Shapes.leaf_look()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var clumps := []
	for i in 150:
		var turn := TAU * i / 150.0
		var tall := dice.randf_range(4.0, 7.5) + 3.0 * sin(turn * 3.0 + 1.0)
		clumps.append([Vector3(cos(turn), 0, sin(turn)) * dice.randf_range(82, 104) + Vector3(4, tall * 0.45, 6), Vector3(4.6, tall * 0.55, 4.6), 16])
	var line := Shapes.leaves(self, clumps, Color("39482f"), 7.0, dice)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_horizon = line.mesh


func _build_sky() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = _window_shadows
	add_to_group("sunlit")
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 26.0
	add_child(_sun)
	_world = Environment.new()
	_world.background_mode = Environment.BG_SKY
	_sky.shader = SKY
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
	_until_change -= delta
	if _until_change <= 0.0:
		_until_change = randf_range(1200.0, 3600.0)
		if not _picked:
			_change_weather()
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
	var toward := sun()
	var height := toward.y
	var day := daylight()
	var golden := smoothstep(0.0, 0.12, day) * (1.0 - smoothstep(0.1, 0.45, height)) * (1.0 - _grey)
	if height > -0.06:
		_sun.look_at_from_position(Vector3(toward.x, maxf(height, 0.04), toward.z) * 50.0, Vector3.ZERO)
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
	_sky.set_shader_parameter("top", top)
	_sky.set_shader_parameter("horizon", horizon)
	_sky.set_shader_parameter("cloud", cloud.lightened(0.08 * day + _flash * 0.5))
	_sky.set_shader_parameter("grey", _grey)
	_sky.set_shader_parameter("day", day)
	_sky.set_shader_parameter("drift", fposmod(now, DAY) * 0.0006)

	_world.ambient_light_color = Color("7f95d6").lerp(Color("dfe9f5"), day).lerp(Color("ffd9b8"), golden * 0.5)
	_world.ambient_light_energy = lerpf(0.028, 0.4, day) * lerpf(1.0, 0.75, _grey) + _flash * 0.25
	# There is always a little haze, so whatever is far away gets paler.
	var foggy := weather == "fog"
	_world.fog_depth_begin = 5.0 if foggy else 40.0
	_world.fog_depth_end = 26.0 if foggy else 420.0
	_world.fog_light_color = cloud.lightened(0.15 * day) if foggy else horizon
	_world.fog_sky_affect = 1.0 if foggy else 0.0
	if is_inside_tree():
		get_tree().call_group("dusk", "dusk", 1.0 - smoothstep(0.1, 0.55, day), hour() < 6.0 or hour() > 23.0)
		get_tree().call_group("walls", "let_in", horizon.lerp(Color.WHITE, 0.45), 0.85 * day * lerpf(1.0, 0.6, _grey) + _flash)
	RenderingServer.global_shader_parameter_set("snow", _snow)
	_ground.set_shader_parameter("wet", _wet)


## The sun's shadow is one setting for the window and the cameras alike, and it is costly.
func set_window_shadows(on: bool) -> void:
	_window_shadows = on
	_sun.shadow_enabled = on


func for_picture(taking: bool, _only := "") -> void:
	_sun.shadow_enabled = taking or _window_shadows
