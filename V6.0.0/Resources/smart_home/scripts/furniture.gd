@tool
extends StaticBody3D
## A piece of furniture. `kind` picks the model. The node sits on the floor at its middle, facing +Z.
## `spots` are places somebody can sit, lie or stand: {pose, at, yaw}, relative to the piece.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const FOLIAGE := preload("res://shaders/foliage.gdshader")

const WOOD := Color("7a5233")
const DARK_WOOD := Color("4f3524")
const WHITE := Color("eeece6")
const METAL := Color("b9bec4")
const BLACK := Color("191a1e")

@export var kind := "table"
## Main colour. Leave it fully transparent for the model's own.
@export var color := Color.TRANSPARENT

var size := Vector3.ONE
var spots: Array[Dictionary] = []
## Rugs, pictures and the like don't get in anyone's way.
var in_the_way := true


func _enter_tree() -> void:
	add_to_group("furniture")


func _ready() -> void:
	collision_layer = Layers.FURNITURE
	collision_mask = 0
	if not has_method("_build_" + kind):
		push_error("%s: there is no furniture of kind '%s'" % [name, kind])
		return
	call("_build_" + kind)
	Shapes.weld(self)
	if in_the_way:
		Shapes.collide(self, size, Vector3(0, size.y / 2, 0))


func _main(fallback: Color) -> Color:
	return color if color.a > 0.0 else fallback


func _box(w: float, h: float, d: float, x: float, y: float, z: float, look: Variant) -> MeshInstance3D:
	return Shapes.box(self, Vector3(w, h, d), Vector3(x, y, z), look)


func _tube(radius: float, h: float, x: float, y: float, z: float, look: Variant, top := -1.0) -> MeshInstance3D:
	return Shapes.tube(self, radius, h, Vector3(x, y, z), look, top)


func _ball(radius: float, x: float, y: float, z: float, look: Variant) -> MeshInstance3D:
	return Shapes.ball(self, radius, Vector3(x, y, z), look)


func _spot(pose: String, x: float, y: float, z: float, yaw := 0.0) -> void:
	spots.append({"pose": pose, "at": Vector3(x, y, z), "yaw": deg_to_rad(yaw)})


## A table top on four legs.
func _table(w: float, h: float, d: float, wood: Color) -> void:
	size = Vector3(w, h, d)
	_box(w, 0.05, d, 0, h - 0.025, 0, wood)
	for x in [-1, 1]:
		for z in [-1, 1]:
			_box(0.06, h - 0.05, 0.06, x * (w / 2 - 0.06), (h - 0.05) / 2, z * (d / 2 - 0.06), wood.darkened(0.2))


## Rows of drawer fronts with knobs, on the +Z face.
func _drawers(w: float, bottom: float, h: float, z: float, columns: int, rows: int, wood: Color) -> void:
	for column in columns:
		for row in rows:
			var x := (column + 0.5) * w / columns - w / 2
			var y := bottom + (row + 0.5) * h / rows
			_box(w / columns - 0.04, h / rows - 0.04, 0.02, x, y, z, wood)
			_ball(0.017, x, y, z + 0.02, METAL)


# ---------- bedroom ----------
func _build_bed() -> void:
	size = Vector3(1.6, 0.5, 2.1)
	_box(1.6, 0.28, 2.1, 0, 0.16, 0, DARK_WOOD)
	_box(1.52, 0.2, 2.02, 0, 0.38, 0, WHITE)
	_box(1.6, 0.09, 1.35, 0, 0.47, 0.36, _main(Color("3f5f96")))
	_box(1.6, 0.1, 0.25, 0, 0.48, -0.36, _main(Color("3f5f96")).lightened(0.35))
	for x in [-0.38, 0.38]:
		_box(0.6, 0.13, 0.38, x, 0.53, -0.76, WHITE)
		_spot("lie", x, 0.52, 0.0)
	_box(1.7, 1.05, 0.08, 0, 0.52, -1.06, DARK_WOOD)


func _build_dresser() -> void:
	size = Vector3(1.2, 0.85, 0.48)
	_box(1.2, 0.85, 0.46, 0, 0.425, 0, _main(WOOD))
	_drawers(1.2, 0.06, 0.76, 0.23, 2, 3, _main(WOOD).lightened(0.12))


func _build_nightstand() -> void:
	size = Vector3(0.45, 0.5, 0.4)
	_box(0.45, 0.5, 0.38, 0, 0.25, 0, _main(WOOD))
	_drawers(0.45, 0.08, 0.38, 0.19, 1, 2, _main(WOOD).lightened(0.12))


func _build_wardrobe() -> void:
	size = Vector3(1.3, 2.0, 0.58)
	_box(1.3, 2.0, 0.56, 0, 1.0, 0, _main(WOOD))
	for x in [-0.32, 0.32]:
		_box(0.6, 1.9, 0.02, x, 1.0, 0.28, _main(WOOD).lightened(0.12))
		_box(0.02, 0.25, 0.03, x * 0.15, 1.05, 0.3, METAL)


func _build_pet_bed() -> void:
	in_the_way = false
	size = Vector3(0.75, 0.16, 0.6)
	_box(0.75, 0.14, 0.6, 0, 0.07, 0, _main(Color("7d5a6e")))
	_box(0.55, 0.04, 0.42, 0, 0.14, 0, Color("e6ddcf"))
	_spot("rest", 0, 0.15, 0, 90)


# ---------- bathroom ----------
func _build_bathtub() -> void:
	size = Vector3(1.7, 0.56, 0.78)
	_box(1.7, 0.5, 0.78, 0, 0.25, 0, WHITE)
	_box(1.7, 0.06, 0.1, 0, 0.53, -0.34, WHITE)
	_box(1.7, 0.06, 0.1, 0, 0.53, 0.34, WHITE)
	for x in [-0.8, 0.8]:
		_box(0.1, 0.06, 0.78, x, 0.53, 0, WHITE)
	_box(1.5, 0.01, 0.58, 0, 0.51, 0, Color("9fc6d6"))
	_box(0.05, 0.25, 0.05, 0.72, 0.68, 0, METAL)
	_box(0.18, 0.04, 0.04, 0.64, 0.79, 0, METAL)


func _build_toilet() -> void:
	size = Vector3(0.42, 0.8, 0.68)
	_tube(0.14, 0.36, 0, 0.18, 0.08, WHITE, 0.19)
	_tube(0.21, 0.04, 0, 0.39, 0.1, WHITE)
	_tube(0.13, 0.01, 0, 0.415, 0.1, Color("8fb3c0"))
	_box(0.42, 0.42, 0.18, 0, 0.59, -0.24, WHITE)
	_box(0.05, 0.02, 0.05, 0, 0.81, -0.24, METAL)


func _build_basin() -> void:
	size = Vector3(0.75, 0.85, 0.46)
	_box(0.7, 0.78, 0.42, 0, 0.39, 0, _main(Color("6d8791")))
	_box(0.75, 0.06, 0.46, 0, 0.82, 0, WHITE)
	_box(0.42, 0.012, 0.26, 0, 0.852, 0.03, Color("c4ced2"))
	_box(0.03, 0.16, 0.03, 0, 0.93, -0.16, METAL)
	_box(0.03, 0.03, 0.12, 0, 1.0, -0.11, METAL)
	_box(0.6, 0.8, 0.03, 0, 1.6, -0.21, METAL)
	_box(0.55, 0.75, 0.01, 0, 1.6, -0.19, Color("a9c3cc"))


# ---------- office ----------
func _build_desk() -> void:
	_table(1.5, 0.74, 0.7, _main(WOOD))
	_box(0.62, 0.37, 0.03, 0, 1.08, -0.18, BLACK)
	_box(0.58, 0.33, 0.005, 0, 1.08, -0.162, Shapes.paint(Color("3a7bd5"), 0.5))
	_box(0.05, 0.16, 0.05, 0, 0.82, -0.19, BLACK)
	_box(0.24, 0.015, 0.16, 0, 0.75, -0.18, BLACK)
	_box(0.42, 0.02, 0.14, 0, 0.75, 0.12, Color("34363d"))
	_tube(0.035, 0.09, 0.5, 0.785, 0.1, Color("c0392b"))


func _build_office_chair() -> void:
	size = Vector3(0.55, 0.95, 0.55)
	_tube(0.25, 0.04, 0, 0.05, 0, BLACK)
	_tube(0.03, 0.36, 0, 0.25, 0, METAL)
	_box(0.5, 0.08, 0.48, 0, 0.46, 0, _main(Color("2d3036")))
	_box(0.46, 0.5, 0.07, 0, 0.78, -0.22, _main(Color("2d3036")))
	_spot("sit", 0, 0.48, 0.02)


func _build_bookshelf() -> void:
	size = Vector3(1.0, 1.9, 0.3)
	var wood := _main(WOOD)
	_box(1.0, 1.9, 0.02, 0, 0.95, -0.14, wood.darkened(0.3))
	for x in [-0.49, 0.49]:
		_box(0.03, 1.9, 0.3, x, 0.95, 0, wood)
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for shelf in 6:
		var y := 0.03 + shelf * 0.374
		_box(1.0, 0.03, 0.3, 0, minf(y, 1.885), 0, wood)
		if shelf == 5:
			break
		var x := -0.45
		while x < 0.4:
			var thick := dice.randf_range(0.03, 0.06)
			var tall := dice.randf_range(0.2, 0.3)
			_box(thick - 0.004, tall, 0.2, x + thick / 2, y + 0.015 + tall / 2, 0,
				Color.from_hsv(dice.randf(), dice.randf_range(0.3, 0.7), dice.randf_range(0.35, 0.8)))
			x += thick
			if dice.randf() < 0.08:
				x += 0.12


# ---------- living room ----------
func _sofa(w: float, seats: int, cloth: Color) -> void:
	size = Vector3(w, 0.82, 0.9)
	_box(w, 0.3, 0.88, 0, 0.18, 0, cloth.darkened(0.25))
	_box(w, 0.5, 0.2, 0, 0.57, -0.35, cloth)
	for x in [-1, 1]:
		_box(0.17, 0.32, 0.88, x * (w / 2 - 0.085), 0.46, 0, cloth)
	var inner := w - 0.36
	for i in seats:
		var x := (i + 0.5) * inner / seats - inner / 2
		_box(inner / seats - 0.015, 0.14, 0.66, x, 0.39, 0.1, cloth.lightened(0.1))
		_box(inner / seats - 0.03, 0.34, 0.12, x, 0.62, -0.2, cloth.lightened(0.1))
		_spot("sit", x, 0.46, 0.1)


func _build_couch() -> void:
	_sofa(2.2, 3, _main(Color("8f3f3c")))
	_box(0.34, 0.3, 0.1, -0.75, 0.62, -0.06, Color("e0b04b"))


func _build_armchair() -> void:
	_sofa(0.95, 1, _main(Color("50705f")))


func _build_coffee_table() -> void:
	_table(1.1, 0.42, 0.6, _main(DARK_WOOD))
	_box(0.26, 0.03, 0.19, -0.25, 0.435, 0.05, Color("2e6f8e"))
	_box(0.24, 0.03, 0.17, -0.24, 0.465, 0.05, Color("d9a441"))
	_tube(0.035, 0.09, 0.3, 0.465, 0, WHITE)


func _build_tv() -> void:
	size = Vector3(1.6, 1.3, 0.4)
	_box(1.6, 0.42, 0.4, 0, 0.23, 0, _main(DARK_WOOD))
	_drawers(1.6, 0.05, 0.34, 0.2, 3, 1, _main(DARK_WOOD).lightened(0.15))
	_box(0.4, 0.04, 0.2, 0, 0.46, -0.03, BLACK)
	_box(1.36, 0.8, 0.04, 0, 0.9, -0.05, BLACK)
	_box(1.3, 0.74, 0.005, 0, 0.9, -0.027, Color("0b0d14"))


func _build_rug() -> void:
	in_the_way = false
	size = Vector3(2.6, 0.02, 1.8)
	var cloth := _main(Color("b5483a"))
	_box(2.6, 0.012, 1.8, 0, 0.006, 0, cloth.lightened(0.45))
	_box(2.45, 0.014, 1.65, 0, 0.007, 0, cloth)
	_box(1.9, 0.016, 1.1, 0, 0.008, 0, cloth.lightened(0.2))


func _build_plant() -> void:
	size = Vector3(0.42, 1.25, 0.42)
	_tube(0.13, 0.34, 0, 0.17, 0, _main(Color("b8653f")), 0.18)
	_tube(0.16, 0.02, 0, 0.34, 0, Color("3b2a1c"))
	for i in 9:
		var leaf := _ball(0.12, 0, 0, 0, Color("3c8a45").lightened(0.03 * (i % 4)))
		var turn := i * 2.4
		var up := 0.6 + 0.07 * i
		leaf.position = Vector3(cos(turn) * 0.13, up, sin(turn) * 0.13)
		leaf.scale = Vector3(0.45, 1.9, 0.9)
		leaf.rotation = Vector3(0.5 * sin(turn), -turn, -0.5 * cos(turn))


func _build_picture() -> void:
	in_the_way = false
	size = Vector3(0.8, 0.55, 0.03)
	_box(0.8, 0.55, 0.03, 0, 0, 0, DARK_WOOD)
	_box(0.72, 0.47, 0.01, 0, 0, 0.015, Color("9cc4d9"))
	_box(0.72, 0.18, 0.012, 0, -0.145, 0.015, _main(Color("5f8f58")))
	_tube(0.06, 0.012, 0.18, 0.1, 0.016, Color("f3c04b")).rotation.x = PI / 2


# ---------- kitchen ----------
func _build_counter() -> void:
	size = Vector3(1.2, 0.92, 0.62)
	_box(1.2, 0.88, 0.6, 0, 0.44, 0, _main(Color("58707a")))
	for x in [-0.3, 0.3]:
		_box(0.56, 0.7, 0.02, x, 0.46, 0.3, _main(Color("58707a")).lightened(0.12))
		_box(0.02, 0.14, 0.02, x * 0.25, 0.68, 0.32, METAL)
	_box(1.2, 0.04, 0.64, 0, 0.9, 0.01, Color("ddd8cd"))
	_spot("stand", 0, 0, 0.65, 180)


func _build_sink_counter() -> void:
	_build_counter()
	_box(0.6, 0.012, 0.38, 0, 0.922, 0.02, METAL)
	_box(0.54, 0.014, 0.32, 0, 0.923, 0.02, Color("6f777d"))
	_box(0.03, 0.26, 0.03, 0, 1.05, -0.22, METAL)
	_box(0.03, 0.03, 0.18, 0, 1.17, -0.14, METAL)


func _build_stove() -> void:
	size = Vector3(0.62, 0.93, 0.62)
	_box(0.62, 0.9, 0.6, 0, 0.45, 0, METAL)
	_box(0.62, 0.03, 0.62, 0, 0.915, 0, BLACK)
	_box(0.5, 0.42, 0.02, 0, 0.42, 0.3, BLACK)
	_box(0.46, 0.025, 0.03, 0, 0.68, 0.33, WHITE)
	for x in [-0.15, 0.15]:
		_ball(0.022, x, 0.8, 0.31, BLACK)
		for z in [-0.14, 0.14]:
			_tube(0.095, 0.01, x, 0.932, z, Color("4a3b3b"))
	_tube(0.09, 0.1, -0.15, 0.985, 0.14, Color("c0392b"))
	_spot("stand", 0, 0, 0.65, 180)


func _build_wall_cabinet() -> void:
	in_the_way = false
	size = Vector3(1.2, 0.7, 0.34)
	_box(1.2, 0.7, 0.34, 0, 0, 0, _main(Color("58707a")))
	for x in [-0.3, 0.3]:
		_box(0.56, 0.62, 0.02, x, 0, 0.17, _main(Color("58707a")).lightened(0.12))
		_box(0.02, 0.12, 0.02, x * 0.25, -0.2, 0.19, METAL)


func _build_fridge() -> void:
	size = Vector3(0.76, 1.85, 0.7)
	_box(0.76, 1.85, 0.66, 0, 0.925, 0, _main(Color("cfd4d8")))
	_box(0.74, 1.2, 0.03, 0, 0.64, 0.34, _main(Color("cfd4d8")).lightened(0.2))
	_box(0.74, 0.56, 0.03, 0, 1.54, 0.34, _main(Color("cfd4d8")).lightened(0.2))
	for y in [1.0, 1.42]:
		_box(0.03, 0.3, 0.04, -0.3, y, 0.38, BLACK)
	_box(0.1, 0.13, 0.005, 0.12, 1.55, 0.36, Color("f2d544"))
	_box(0.12, 0.09, 0.005, 0.0, 1.0, 0.36, Color("e8748a"))


func _build_dining_table() -> void:
	_table(1.6, 0.75, 0.95, _main(WOOD).lightened(0.08))
	_tube(0.08, 0.07, 0, 0.785, 0, WHITE, 0.16)
	for i in 4:
		_ball(0.05, cos(i * 1.6) * 0.07, 0.84, sin(i * 1.6) * 0.07, [Color("e67e22"), Color("c0392b"),
			Color("e67e22"), Color("9bbf3b")][i])


func _build_chair() -> void:
	size = Vector3(0.44, 0.92, 0.44)
	var wood := _main(WOOD)
	_box(0.44, 0.04, 0.44, 0, 0.45, 0, wood.lightened(0.1))
	for x in [-0.19, 0.19]:
		_box(0.04, 0.45, 0.04, x, 0.225, 0.19, wood)
		_box(0.04, 0.92, 0.04, x, 0.46, -0.19, wood)
	for y in [0.62, 0.82]:
		_box(0.36, 0.08, 0.025, 0, y, -0.19, wood)
	_spot("sit", 0, 0.47, 0.02)


func _build_trash_can() -> void:
	size = Vector3(0.34, 0.62, 0.34)
	_tube(0.14, 0.58, 0, 0.29, 0, _main(Color("7f868c")), 0.17)
	_tube(0.175, 0.04, 0, 0.6, 0, BLACK)


# ---------- hall ----------
func _build_bench() -> void:
	size = Vector3(1.1, 0.46, 0.36)
	_table(1.1, 0.46, 0.36, _main(WOOD))
	for x in [-0.25, -0.13]:
		_box(0.09, 0.08, 0.25, x, 0.04, 0.02, Color("37507a"))


# ---------- outside ----------
func _build_tree() -> void:
	size = Vector3(0.4, 3.6, 0.4)
	_tube(0.18, 1.8, 0, 0.9, 0, Color("5f452e"), 0.12)
	for i in 3:
		_tube(0.07, 1.1, 0.2 * cos(i * 2.1), 2.1, 0.2 * sin(i * 2.1), Color("5f452e"), 0.03).rotation = Vector3(0.5 * sin(i * 2.1), 0, -0.5 * cos(i * 2.1))
	for i in 9:
		var turn := i * 2.4
		var out := 0.75 - 0.05 * i
		_leaves(0.8 - 0.035 * i, cos(turn) * out, 2.3 + 0.21 * i, sin(turn) * out, _main(Color("47692f")).darkened(0.04 * (i % 3)))


func _build_bush() -> void:
	size = Vector3(0.9, 0.7, 0.6)
	for x in [-0.28, 0.0, 0.28]:
		_leaves(0.36, x, 0.28 + 0.1 * cos(x * 5.0), x * 0.3, Color("3f6630"))


static var _foliage: ShaderMaterial


func _leaves(radius: float, x: float, y: float, z: float, tint: Color) -> void:
	if _foliage == null:
		_foliage = ShaderMaterial.new()
		_foliage.shader = FOLIAGE
	var ball := _ball(radius, x, y, z, _foliage)
	ball.mesh.radial_segments = 32
	ball.set_meta("tint", Color(tint, radius * 0.6))  # how ragged it is goes along with the colour


## The house across the street, front towards +Z. It's only ever seen from a distance.
func _build_neighbour() -> void:
	size = Vector3(10, 5.4, 7)
	var walls := _main(Color("c9bfa8"))
	var tiles := Color("4b4340")
	_box(10, 2.9, 7, 0, 1.45, 0, walls)
	_box(4.2, 2.7, 1.6, -2.7, 1.35, 4.0, walls.darkened(0.06))
	for part: Array in [[Vector3(7.8, 2.2, 10.8), Vector3(0, 4.0, 0), PI / 2], [Vector3(4.9, 1.5, 3.2), Vector3(-2.7, 3.45, 3.6), 0.0]]:
		var roof := PrismMesh.new()
		roof.size = part[0]
		Shapes.add(self, roof, part[1], tiles).rotation.y = part[2]
	_box(0.6, 1.6, 0.6, 3.0, 4.9, -0.6, Color("7d5546"))
	_box(3.0, 2.1, 0.06, -2.7, 1.05, 4.82, Color("e8e6e0"))
	for y in [0.55, 1.05, 1.55]:
		_box(3.0, 0.03, 0.07, -2.7, y, 4.82, Color("b9b6ae"))
	_box(0.95, 2.05, 0.08, 0.7, 1.05, 3.52, Color("5c3a2c"))
	for x in [2.1, 3.9]:
		_box(1.35, 1.25, 0.08, x, 1.55, 3.52, WHITE)
		_box(1.2, 1.1, 0.1, x, 1.55, 3.52, Color("2a333b"))


func _build_fence() -> void:
	size = Vector3(2.0, 1.1, 0.08)
	for y in [0.35, 0.85]:
		_box(2.0, 0.07, 0.04, 0, y, 0, WHITE)
	for i in 10:
		_box(0.1, 1.05, 0.03, -0.9 + i * 0.2, 0.53, 0.03, WHITE)


func _build_mailbox() -> void:
	size = Vector3(0.25, 1.25, 0.45)
	_box(0.08, 1.0, 0.08, 0, 0.5, 0, DARK_WOOD)
	_box(0.24, 0.24, 0.45, 0, 1.12, 0, _main(Color("2c5aa0")))
	_box(0.02, 0.14, 0.05, 0.13, 1.24, -0.05, Color("c0392b"))


func _build_car() -> void:
	size = Vector3(1.8, 1.45, 4.2)
	var body := _main(Color("a93232"))
	_box(1.78, 0.5, 4.2, 0, 0.6, 0, body)
	_box(1.6, 0.2, 4.3, 0, 0.45, 0, Color("26282c"))
	# A cabin that narrows towards the roof: tubes with four sides, stretched along the car.
	var cabin := Node3D.new()
	cabin.position.z = -0.25
	cabin.scale = Vector3(1.12, 1, 1.85)
	add_child(cabin)
	for part: Array in [[1.02, 0.86, 0.5, 1.09, Color("1b242c")], [0.875, 0.82, 0.07, 1.375, body.darkened(0.05)]]:
		var tube := Shapes.tube(cabin, part[0], part[2], Vector3(0, part[3], 0), part[4], part[1])
		tube.mesh.radial_segments = 4
		tube.rotation.y = PI / 4
	for x in [-0.84, 0.84]:
		for z in [-1.3, 1.3]:
			_tube(0.33, 0.2, x, 0.33, z, BLACK).rotation.z = PI / 2
			_tube(0.17, 0.21, x, 0.33, z, METAL).rotation.z = PI / 2
	for x in [-0.65, 0.65]:
		_box(0.3, 0.14, 0.03, x, 0.68, 2.1, Color("fdf6dc"))
		_box(0.3, 0.12, 0.03, x, 0.7, -2.1, Color("c21d1d"))
