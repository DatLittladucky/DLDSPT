@tool
extends StaticBody3D
## A straight wall with openings. It runs along its own +X; its front faces +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const LOOK := preload("res://shaders/wall.gdshader")
const WINDOW := preload("res://shaders/window.gdshader")
const HEIGHT := 2.6
const THICKNESS := 0.14

@export var length := 4.0
## Each opening is (from, to, bottom, top). One that starts above the floor is a window.
@export var openings: Array[Vector4] = []
@export var front := Color("d8d2c4")
@export var back := Color("d8d2c4")
@export var front_outdoors := false
@export var back_outdoors := false

## Parts that block the way on foot, as [from, to] along the wall.
var solid_spans: Array[Vector2] = []
var _look: ShaderMaterial
var _glass: ShaderMaterial
var _daylight: Array[SpotLight3D] = []


func _enter_tree() -> void:
	add_to_group("walls")


func _ready() -> void:
	collision_layer = Layers.STRUCTURE
	collision_mask = 0
	_look = ShaderMaterial.new()
	_look.shader = LOOK
	_look.set_shader_parameter("front", front)
	_look.set_shader_parameter("back", back)
	_look.set_shader_parameter("front_outdoors", front_outdoors)
	_look.set_shader_parameter("back_outdoors", back_outdoors)
	var from := 0.0
	for gap in openings:
		_piece(from, gap.x, 0.0, HEIGHT)
		_piece(gap.x, gap.y, 0.0, gap.z)
		_piece(gap.x, gap.y, gap.w, HEIGHT)
		_frame(gap)
		from = gap.y
	_piece(from, length, 0.0, HEIGHT)
	_fittings()
	Shapes.weld(self)
	_find_corners.call_deferred()


func _piece(from: float, to: float, bottom: float, top: float) -> void:
	if to - from < 0.01 or top - bottom < 0.01:
		return
	var size := Vector3(to - from, top - bottom, THICKNESS)
	var at := Vector3((from + to) / 2, (bottom + top) / 2, 0)
	Shapes.slab(self, size, at, _look)
	Shapes.collide(self, size, at)
	if bottom < 0.5:
		solid_spans.append(Vector2(from, to))


func _frame(gap: Vector4) -> void:
	var white := Color("f4f1ea")
	var deep := THICKNESS + 0.04
	var middle := (gap.x + gap.y) / 2
	var wide := gap.y - gap.x
	for x in [gap.x, gap.y]:
		Shapes.box(self, Vector3(0.05, gap.w - gap.z, deep), Vector3(x, (gap.z + gap.w) / 2, 0), white)
	Shapes.box(self, Vector3(wide + 0.05, 0.05, deep), Vector3(middle, gap.w, 0), white)
	if gap.z <= 0.0:
		return
	Shapes.box(self, Vector3(wide + 0.1, 0.05, deep + 0.08), Vector3(middle, gap.z, 0), white)
	Shapes.box(self, Vector3(0.03, gap.w - gap.z, 0.04), Vector3(middle, (gap.z + gap.w) / 2, 0), white)
	var pane := Vector3(wide, gap.w - gap.z, 0.02)
	var at := Vector3(middle, (gap.z + gap.w) / 2, 0)
	Shapes.collide(self, pane, at)
	if front_outdoors == back_outdoors:
		Shapes.slab(self, pane, at, Color(0.7, 0.85, 1.0, 0.1)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = WINDOW
		_glass.set_shader_parameter("outside", 1.0 if front_outdoors else -1.0)
	Shapes.slab(self, pane, at, _glass)
	_light_from(at, pane.x * pane.y)


## The sky lights a room through its windows, so it gets darker further in. The sun itself comes on top of that.
func _light_from(window: Vector3, area: float) -> void:
	var beam := SpotLight3D.new()
	# From a step outside, so the wall right next to the window doesn't get it all.
	beam.position = window + Vector3(0, 0.35, -1.1 if back_outdoors else 1.1)
	beam.rotation = Vector3(deg_to_rad(-14), PI if back_outdoors else 0.0, 0)
	beam.spot_range = 8.5
	beam.spot_angle = 62.0
	beam.spot_angle_attenuation = 0.45
	beam.spot_attenuation = 0.9
	beam.light_specular = 0.25
	beam.visible = false
	beam.set_meta("area", area)
	add_child(beam)
	_daylight.append(beam)


func let_in(color: Color, strength: float) -> void:
	for beam in _daylight:
		beam.visible = strength > 0.01
		beam.light_color = color
		beam.light_energy = strength * sqrt(beam.get_meta("area"))
	if _glass:
		_glass.set_shader_parameter("sky", color)
		_glass.set_shader_parameter("daylight", clampf(strength * 1.15, 0.0, 1.0))


## A light switch beside every way through, and sockets near the floor.
func _fittings() -> void:
	for side: float in [1.0, -1.0]:
		if front_outdoors if side > 0.0 else back_outdoors:
			continue
		for gap in openings:
			if gap.z <= 0.0:
				var after := solid_spans.any(func(span: Vector2) -> bool: return span.x < gap.y + 0.05 and span.y > gap.y + 0.35)
				_plate(gap.y + 0.2 if after else gap.x - 0.2, 1.12, side, true)
		for span in solid_spans:
			if span.y - span.x > 1.6:
				_plate(lerpf(span.x, span.y, 0.3 if side > 0.0 else 0.62), 0.3, side, false)


func _plate(x: float, y: float, side: float, is_switch: bool) -> void:
	var z := side * THICKNESS / 2
	Shapes.box(self, Vector3(0.08, 0.12, 0.012), Vector3(x, y, z), Shapes.finish(Color("dcd8cc"), Shapes.GLOSS))
	if is_switch:
		Shapes.box(self, Vector3(0.034, 0.066, 0.02), Vector3(x, y, z), Shapes.finish(Color("f1eee4"), Shapes.GLOSS)).rotation.x = side * 0.09
	else:
		for up: float in [-0.028, 0.028]:
			Shapes.box(self, Vector3(0.034, 0.03, 0.015), Vector3(x, y + up, z), Color("8d897e"))


## Work out where other walls run into this one, so the shader can darken those corners.
func _find_corners() -> void:
	var front_ones := Vector4.ONE * -1000.0
	var back_ones := front_ones
	var in_front := 0
	var behind := 0
	for other in get_tree().get_nodes_in_group("walls"):
		var from := to_local(other.to_global(Vector3.ZERO))
		var to := to_local(other.to_global(Vector3(other.length, 0, 0)))
		if other == self or absf(from.x - to.x) > 0.1 or from.x < -0.3 or from.x > length + 0.3 or minf(absf(from.z), absf(to.z)) > 0.3:
			continue
		if maxf(from.z, to.z) > 0.5 and in_front < 4:
			front_ones[in_front] = from.x
			in_front += 1
		if minf(from.z, to.z) < -0.5 and behind < 4:
			back_ones[behind] = from.x
			behind += 1
	_look.set_shader_parameter("front_corners", front_ones)
	_look.set_shader_parameter("back_corners", back_ones)
