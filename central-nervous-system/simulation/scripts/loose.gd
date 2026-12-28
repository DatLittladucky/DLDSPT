@tool
extends RigidBody3D
## A small thing that can be pushed, carried and dropped.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")

@export_enum("ball", "sock", "parcel", "bone") var kind := "ball"
## Whether it gets tangled in a roomba's brush.
var jams := false


func _enter_tree() -> void:
	add_to_group("loose")


func _ready() -> void:
	collision_layer = Layers.LOOSE
	collision_mask = Layers.STRUCTURE | Layers.FURNITURE | Layers.DOORS | Layers.LOOSE
	continuous_cd = true
	call("_build_" + kind)


func _build_ball() -> void:
	mass = 0.2
	collision_mask |= Layers.LIVING | Layers.ROOMBAS
	linear_damp = 0.4
	angular_damp = 0.8
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.5
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.1
	add_child(shape)
	Shapes.ball(self, 0.1, Vector3.ZERO, Color("e0b22c"))
	Shapes.tube(self, 0.1005, 0.03, Vector3.ZERO, Color("c0392b"))


## Thin enough for a roomba to drive over, which is the trouble with socks.
func _build_sock() -> void:
	mass = 0.05
	jams = true
	collision_layer = Layers.TOUCHABLE
	var wool := Color("d9477f")
	Shapes.box(self, Vector3(0.09, 0.03, 0.2), Vector3(0, 0, -0.02), wool)
	Shapes.box(self, Vector3(0.17, 0.03, 0.09), Vector3(0.04, 0, 0.1), wool)
	Shapes.box(self, Vector3(0.092, 0.032, 0.04), Vector3(0, 0, -0.1), Color.WHITE)
	Shapes.collide(self, Vector3(0.17, 0.03, 0.28), Vector3(0.03, 0, 0))


func _build_parcel() -> void:
	mass = 4.0
	Shapes.box(self, Vector3(0.38, 0.26, 0.3), Vector3.ZERO, Color("b98a56"))
	Shapes.box(self, Vector3(0.06, 0.262, 0.302), Vector3.ZERO, Color("d8c39a"))
	Shapes.box(self, Vector3(0.12, 0.002, 0.09), Vector3(0.11, 0.131, 0.06), Color.WHITE)
	Shapes.collide(self, Vector3(0.38, 0.26, 0.3), Vector3.ZERO)


func _build_bone() -> void:
	mass = 0.1
	collision_mask |= Layers.LIVING | Layers.ROOMBAS
	linear_damp = 1.0
	Shapes.tube(self, 0.02, 0.14, Vector3.ZERO, Color("eee3c8")).rotation.z = PI / 2
	for x in [-0.075, 0.075]:
		for z in [-0.022, 0.022]:
			Shapes.ball(self, 0.028, Vector3(x, 0, z), Color("eee3c8"))
	Shapes.collide(self, Vector3(0.2, 0.05, 0.09), Vector3.ZERO)
