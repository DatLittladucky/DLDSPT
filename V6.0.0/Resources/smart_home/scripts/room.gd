@tool
extends Node3D
## A room: its floor and ceiling. The node sits at the corner with the lowest x and z.

const PLASTER := 4

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const FLOOR := preload("res://shaders/floor.gdshader")
const CEILING_HEIGHT := 2.6

@export var id := ""
@export var size := Vector2(4, 4)
@export_enum("planks", "tiles", "carpet", "concrete") var flooring := 0
@export var floor_color := Color("9b7653")
## A porch or yard: no ceiling, and weather gets in.
@export var outdoors := false
## Just a named stretch of ground, with nothing to draw.
@export var bare := false

var _surfaces: Array[ShaderMaterial] = []


func _enter_tree() -> void:
	add_to_group("rooms")


func _ready() -> void:
	if bare:
		return
	_surface(-0.05, flooring, floor_color)
	if not outdoors:
		_surface(CEILING_HEIGHT + 0.05, PLASTER, Color("e6e2d8")).layers = Layers.SEE_CEILINGS
		_darken_corners.call_deferred()


func _surface(height: float, pattern: int, color: Color) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = FLOOR
	look.set_shader_parameter("color", color)
	look.set_shader_parameter("pattern", pattern)
	_surfaces.append(look)
	return Shapes.slab(self, Vector3(size.x, 0.1, size.y), Vector3(size.x / 2, height, size.y / 2), look)


## Tell the floor and ceiling where the walls are, and the floor where the ways through them are.
func _darken_corners() -> void:
	var ways := PackedVector4Array()
	for wall in get_tree().get_nodes_in_group("walls"):
		for gap: Vector4 in wall.openings:
			var from: Vector3 = wall.to_global(Vector3(gap.x, 0, 0))
			var to: Vector3 = wall.to_global(Vector3(gap.y, 0, 0))
			if gap.z <= 0.0 and area().grow(0.1).has_point(Vector2(from.x + to.x, from.z + to.z) / 2) and ways.size() < 8:
				ways.append(Vector4(from.x, from.z, to.x, to.z))
	var here := area()
	for look in _surfaces:
		look.set_shader_parameter("walls", Vector4(here.position.x, here.position.y, here.end.x, here.end.y))
	_surfaces[0].set_shader_parameter("way_count", ways.size())
	ways.resize(8)
	_surfaces[0].set_shader_parameter("ways", ways)


func area() -> Rect2:
	return Rect2(global_position.x, global_position.z, size.x, size.y)


func center() -> Vector3:
	return global_position + Vector3(size.x / 2, 0, size.y / 2)
