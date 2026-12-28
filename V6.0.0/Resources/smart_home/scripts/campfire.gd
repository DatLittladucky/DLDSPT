extends Node3D
## A small fire in a ring of stones. Somebody lights it when it gets dark; the rest of the time it smoulders.

const Shapes := preload("res://scripts/shapes.gd")
const FLAME := preload("res://shaders/flame.gdshader")

var _flames := MeshInstance3D.new()
var _embers: StandardMaterial3D
var _glow := OmniLight3D.new()
var _smoke := CPUParticles3D.new()
var _time := randf() * 100.0
var _wet := 0.0  # seconds before anybody can light it again
var _how_much := 0.0


func _ready() -> void:
	# What is left of the logs, leaning on each other.
	for i in 5:
		var turn := i * TAU / 5 + 0.3
		var log_ := Shapes.tube(self, 0.032, 0.42, Vector3(cos(turn) * 0.1, 0.13, sin(turn) * 0.1), Color("15110e"), 0.024)
		log_.basis = Basis(Vector3(-sin(turn), 0, cos(turn)), 0.95 + 0.1 * sin(i * 2.4))
	_embers = Shapes.paint(Color("1c120d"), 1.0)
	_embers.emission = Color("ff4a10")
	var bed := Shapes.ball(self, 0.15, Vector3(0, 0.035, 0), _embers)
	bed.scale = Vector3(1, 0.3, 1)
	# Three upright cards that cross each other.
	var points := PackedVector3Array()
	var places := PackedVector2Array()
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3) * 0.24
		for corner: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			points.append(side * corner[0] + Vector3.UP * (0.02 + 0.62 * corner[1]))
			places.append(Vector2(corner[0] * 0.5 + 0.5 + i * 3.0, 1.0 - corner[1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = places
	_flames.mesh = ArrayMesh.new()
	_flames.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_flames.material_override = ShaderMaterial.new()
	_flames.material_override.shader = FLAME
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flames)
	_glow.position = Vector3(0, 0.55, 0)
	_glow.light_color = Color("ff8a3a")
	_glow.omni_range = 8.0
	_glow.omni_attenuation = 1.4
	add_child(_glow)
	_build_smoke()
	burn(0.0)


func _build_smoke() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0))
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var look := Shapes.paint(Color(0.62, 0.64, 0.67, 0.99))
	look.albedo_texture = soft
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	quad.material = look
	var coming_and_going := Gradient.new()
	coming_and_going.offsets = [0.0, 0.15, 0.5, 1.0]
	coming_and_going.colors = [Color(1, 1, 1, 0), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.09), Color(1, 1, 1, 0)]
	var growing := Curve.new()
	growing.add_point(Vector2(0, 0.14))
	growing.add_point(Vector2(1, 1.6))
	growing.max_value = 2.0
	_smoke.mesh = quad
	_smoke.amount = 34
	_smoke.lifetime = 7.0
	_smoke.preprocess = 7.0
	_smoke.position.y = 0.2
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.08
	_smoke.direction = Vector3(0.25, 1, 0.1)
	_smoke.spread = 9.0
	_smoke.gravity = Vector3(0.05, 0.02, 0.02)
	_smoke.initial_velocity_min = 0.45
	_smoke.initial_velocity_max = 0.75
	_smoke.color_ramp = coming_and_going
	_smoke.scale_amount_curve = growing
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)


func is_lit() -> bool:
	return _how_much > 0.05


func put_out() -> void:
	_wet = 3600.0 * 6.0


## From 0, a few embers and a wisp of smoke, to 1, a proper fire.
func burn(how_much: float) -> void:
	_how_much = how_much
	_flames.visible = how_much > 0.05
	_flames.scale = Vector3.ONE * lerpf(0.5, 1.0, how_much)
	_embers.emission_energy_multiplier = lerpf(0.35, 2.6, how_much)
	_glow.light_energy = 1.7 * how_much + 0.08


func _process(delta: float) -> void:
	_time += delta
	_wet = maxf(0.0, _wet - delta)
	_smoke.emitting = _wet <= 0.0
	var outdoors: Node3D = get_parent().outdoors
	if outdoors == null:
		return
	var hour: float = outdoors.hour()
	var lit := 1.0 if outdoors.daylight() < 0.4 and (hour > 15.0 or hour < 1.5) and _wet <= 0.0 else 0.0
	var damp := 0.35 if outdoors.weather in ["rain", "storm"] else 1.0
	burn(lit * damp * (0.86 + 0.09 * sin(_time * 11.0) + 0.07 * sin(_time * 17.3 + 1.0)))
