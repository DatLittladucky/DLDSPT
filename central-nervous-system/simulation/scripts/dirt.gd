extends Node3D
## Some crumbs or mud on the floor, waiting for a roomba.

const Shapes := preload("res://scripts/shapes.gd")


func _enter_tree() -> void:
	add_to_group("dirt")


func _ready() -> void:
	var brown := Color("4a3826").lerp(Color("2c2119"), randf())
	for i in randi_range(3, 6):
		var bit := Shapes.tube(self, randf_range(0.012, 0.035), 0.006,
			Vector3(randf_range(-0.07, 0.07), 0.003, randf_range(-0.07, 0.07)), brown)
		bit.scale.x = randf_range(0.6, 1.5)
		bit.rotation.y = randf() * TAU
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
