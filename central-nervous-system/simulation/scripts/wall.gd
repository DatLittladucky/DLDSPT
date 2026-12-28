@tool
extends StaticBody3D
## A straight wall with openings. It runs along its own +X; its front faces +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const LOOK := preload("res://shaders/wall.gdshader")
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
	Shapes.weld(self)


func _piece(from: float, to: float, bottom: float, top: float) -> void:
	if to - from < 0.01 or top - bottom < 0.01:
		return
	var size := Vector3(to - from, top - bottom, THICKNESS)
	var at := Vector3((from + to) / 2, (bottom + top) / 2, 0)
	Shapes.box(self, size, at, _look)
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
	var glass := Shapes.box(self, pane, Vector3(middle, (gap.z + gap.w) / 2, 0), Color(0.7, 0.85, 1.0, 0.1))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Shapes.collide(self, pane, glass.position)
