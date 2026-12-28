@tool
extends Node3D
## A room: its floor and ceiling. The node sits at the corner with the lowest x and z.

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


func _enter_tree() -> void:
	add_to_group("rooms")


func _ready() -> void:
	var look := ShaderMaterial.new()
	look.shader = FLOOR
	look.set_shader_parameter("color", floor_color)
	look.set_shader_parameter("pattern", flooring)
	Shapes.box(self, Vector3(size.x, 0.1, size.y), Vector3(size.x / 2, -0.05, size.y / 2), look)
	if not outdoors:
		var ceiling := Shapes.box(self, Vector3(size.x, 0.1, size.y),
			Vector3(size.x / 2, CEILING_HEIGHT + 0.05, size.y / 2), Color("efece4"))
		ceiling.layers = Layers.SEE_CEILINGS


func area() -> Rect2:
	return Rect2(global_position.x, global_position.z, size.x, size.y)


func center() -> Vector3:
	return global_position + Vector3(size.x / 2, 0, size.y / 2)
