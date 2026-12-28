@tool
extends StaticBody3D
## A piece of furniture. `kind` picks the model. The node sits on the floor at its middle, facing +Z.
## `spots` are places somebody can sit, lie or stand: {pose, at, yaw}, relative to the piece.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const Clutter := preload("res://scripts/clutter.gd")
const FOLIAGE := preload("res://shaders/foliage.gdshader")

const WOOD := Color("7a5233")
const DARK_WOOD := Color("4f3524")
const WHITE := Color("e2dfd6")
const METAL := Color("b9bec4")
const BLACK := Color("191a1e")

@export var kind := "table"
## Main colour. Leave it fully transparent for the model's own.
@export var color := Color.TRANSPARENT
## How wide it is, for things that come in every width, like curtains.
@export var wide := 1.8

var size := Vector3.ONE
var spots: Array[Dictionary] = []
## Rugs, pictures and the like don't get in anyone's way.
var in_the_way := true
## Decides what lies around on it. Every piece has its own mess, and keeps it.
var _dice := RandomNumberGenerator.new()


func _enter_tree() -> void:
	add_to_group("furniture")


func _ready() -> void:
	collision_layer = Layers.FURNITURE
	collision_mask = 0
	if not has_method("_build_" + kind):
		push_error("%s: there is no furniture of kind '%s'" % [name, kind])
		return
	_dice.seed = hash(String(name))
	call("_build_" + kind)
	Shapes.weld(self)
	if in_the_way:
		Shapes.collide(self, size, Vector3(0, size.y / 2, 0))
		Shapes.contact(self, Vector2(size.x, size.z))


func _main(fallback: Color) -> Color:
	return color if color.a > 0.0 else fallback


func _box(w: float, h: float, d: float, x: float, y: float, z: float, look: Variant, soft := -1.0) -> MeshInstance3D:
	return Shapes.box(self, Vector3(w, h, d), Vector3(x, y, z), look, soft)


func _tube(radius: float, h: float, x: float, y: float, z: float, look: Variant, top := -1.0) -> MeshInstance3D:
	return Shapes.tube(self, radius, h, Vector3(x, y, z), look, top)


func _ball(radius: float, x: float, y: float, z: float, look: Variant) -> MeshInstance3D:
	return Shapes.ball(self, radius, Vector3(x, y, z), look)


func _cushion(w: float, h: float, d: float, x: float, y: float, z: float, tint: Color, firm := 0.0) -> MeshInstance3D:
	return Shapes.cushion(self, Vector3(w, h, d), Vector3(x, y, z), _cloth(tint), firm)


func _wood(tint: Color) -> Material:
	return Shapes.finish(tint, Shapes.WOOD)


func _cloth(tint: Color) -> Material:
	return Shapes.finish(tint, Shapes.CLOTH)


func _glaze(tint: Color) -> Material:
	return Shapes.finish(tint, Shapes.GLOSS)


func _metal(tint := METAL) -> Material:
	return Shapes.finish(tint, Shapes.METAL)


## Where a small thing stands. Unless told otherwise it is turned however somebody happened to put it down.
func _on(x: float, y: float, z: float, yaw := INF) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw) if is_finite(yaw) else _dice.randf() * TAU), Vector3(x, y, z))


func _any_color(strong := 0.4) -> Color:
	return Color.from_hsv(_dice.randf(), _dice.randf_range(0.1, strong), _dice.randf_range(0.35, 0.85))


func _spot(pose: String, x: float, y: float, z: float, yaw := 0.0) -> void:
	spots.append({"pose": pose, "at": Vector3(x, y, z), "yaw": deg_to_rad(yaw)})


## A table top on four legs.
func _table(w: float, h: float, d: float, wood: Color) -> void:
	size = Vector3(w, h, d)
	_box(w, 0.035, d, 0, h - 0.0175, 0, _wood(wood))
	var under := _wood(wood.darkened(0.15))
	for x: float in [-1, 1]:
		_box(0.022, 0.07, d - 0.16, x * (w / 2 - 0.06), h - 0.07, 0, under)
		_box(w - 0.16, 0.07, 0.022, 0, h - 0.07, x * (d / 2 - 0.06), under)
		for z: float in [-1, 1]:
			_box(0.055, h - 0.04, 0.055, x * (w / 2 - 0.06), (h - 0.04) / 2, z * (d / 2 - 0.06), under)


## Rows of drawer fronts with knobs, on the +Z face. They never all close.
func _drawers(w: float, bottom: float, h: float, z: float, columns: int, rows: int, wood: Color) -> void:
	for column in columns:
		for row in rows:
			var x := (column + 0.5) * w / columns - w / 2
			var y := bottom + (row + 0.5) * h / rows
			var ajar := _dice.randf_range(0.01, 0.05) if _dice.randf() < 0.2 else 0.0
			_box(w / columns - 0.025, h / rows - 0.025, 0.02 + ajar, x, y, z + ajar / 2, _wood(wood))
			_ball(0.016, x, y, z + 0.02 + ajar, _metal())


# ---------- bedroom ----------
func _build_bed() -> void:
	size = Vector3(1.6, 0.5, 2.1)
	var cover := _main(Color("3f5f96"))
	_box(1.58, 0.2, 2.08, 0, 0.2, 0, _wood(DARK_WOOD), 0.02)
	for x: float in [-0.72, 0.72]:
		for z: float in [-0.95, 0.95]:
			_box(0.07, 0.12, 0.07, x, 0.06, z, _wood(DARK_WOOD))
	_box(1.54, 0.2, 2.04, 0, 0.38, 0, _cloth(WHITE), 0.07)
	# The duvet hangs over both sides, and somebody pushed it back this morning.
	var line := PackedVector2Array([Vector2(-0.85, 0.2), Vector2(-0.84, 0.42), Vector2(-0.76, 0.52), Vector2(-0.4, 0.545), Vector2(0.0, 0.55),
		Vector2(0.42, 0.55), Vector2(0.77, 0.52), Vector2(0.845, 0.4), Vector2(0.86, 0.13)])
	Shapes.drape(self, line, 1.42, Vector3(0, 0, 0.36), _cloth(cover), 0.028).rotation = Vector3(0, PI / 2 + 0.03, 0)
	_cushion(1.6, 0.13, 0.3, 0.02, 0.57, -0.38, cover.lightened(0.45), 0.25).rotation.y = 0.05
	Shapes.drape(self, PackedVector2Array([Vector2(-0.88, 0.3), Vector2(-0.81, 0.575), Vector2(0.0, 0.625), Vector2(0.81, 0.58), Vector2(0.89, 0.24)]), 0.5,
		Vector3(0, 0, 0.72), _cloth(Color("b9ab92")), 0.02).rotation.y = PI / 2 - 0.07
	for x: float in [-0.38, 0.38]:
		_cushion(0.66, 0.19, 0.44, x, 0.55, -0.76, WHITE).rotation = Vector3(0.16, x * 0.35, 0)
		_spot("lie", x, 0.52, 0.0)
	_box(1.66, 0.62, 0.06, 0, 0.75, -1.05, _wood(DARK_WOOD), 0.02)
	for x: float in [-0.8, 0.8]:
		_box(0.08, 1.08, 0.08, x, 0.54, -1.05, _wood(DARK_WOOD))


func _build_dresser() -> void:
	size = Vector3(1.2, 0.85, 0.48)
	_box(1.18, 0.8, 0.45, 0, 0.43, -0.01, _wood(_main(WOOD)))
	_box(1.22, 0.025, 0.49, 0, 0.84, 0, _wood(_main(WOOD).lightened(0.06)))
	_drawers(1.18, 0.07, 0.74, 0.22, 2, 3, _main(WOOD).lightened(0.12))
	Clutter.folded(self, _on(-0.38, 0.852, 0.0, 6), 3, _dice)
	Clutter.frame(self, _on(0.1, 0.852, -0.1, -12), _dice)
	Clutter.bottle(self, _on(0.32, 0.852, -0.08), Color("8f7f9c"), 0.13)
	Clutter.bottle(self, _on(0.4, 0.852, -0.02), Color("c0a58a"), 0.1)
	Clutter.jar(self, _on(0.5, 0.852, -0.1), Color("cdb9a5"))
	Clutter.books(self, _on(0.3, 0.852, 0.12), 1, _dice)


func _build_nightstand() -> void:
	size = Vector3(0.45, 0.5, 0.4)
	_box(0.44, 0.47, 0.38, 0, 0.25, -0.01, _wood(_main(WOOD)))
	_box(0.46, 0.022, 0.41, 0, 0.49, 0, _wood(_main(WOOD).lightened(0.06)))
	_drawers(0.44, 0.06, 0.4, 0.18, 1, 2, _main(WOOD).lightened(0.12))
	Clutter.phone(self, _on(0.16, 0.501, 0.11, 24))
	Clutter.glass(self, _on(-0.17, 0.501, 0.13))
	Clutter.cable(self, _on(0, 0, 0, 0), PackedVector3Array([Vector3(0.16, 0.506, 0.03), Vector3(0.21, 0.506, -0.08), Vector3(0.23, 0.49, -0.16), Vector3(0.24, 0.1, -0.2)]), Color("d5d3cc"))


func _build_wardrobe() -> void:
	size = Vector3(1.3, 2.0, 0.58)
	var wood := _main(WOOD)
	_box(1.28, 1.96, 0.54, 0, 0.99, -0.01, _wood(wood))
	_box(1.32, 0.03, 0.59, 0, 1.985, 0, _wood(wood.darkened(0.1)))
	for x: float in [-0.32, 0.32]:
		_box(0.615, 1.84, 0.022, x, 1.02, 0.27, _wood(wood.lightened(0.1)))
		for y: float in [0.6, 1.45]:
			_box(0.44, 0.68, 0.01, x, y, 0.283, _wood(wood.lightened(0.03)))
		_box(0.018, 0.2, 0.03, x * 0.13, 1.05, 0.3, _metal())
	Clutter.cardboard_box(self, _on(-0.3, 2.0, -0.02, 8), Vector3(0.5, 0.26, 0.38), false)
	_box(0.62, 0.2, 0.42, 0.28, 2.1, 0.0, Color("37414f"), 0.05).rotation.y = -0.1  # a suitcase
	_box(0.16, 0.025, 0.03, 0.28, 2.1, 0.225, BLACK).rotation.y = -0.1


func _build_pet_bed() -> void:
	in_the_way = false
	size = Vector3(0.75, 0.16, 0.6)
	var cloth := _main(Color("7d5a6e"))
	var edge := TorusMesh.new()
	edge.inner_radius = 0.21
	edge.outer_radius = 0.37
	edge.rings = 28
	edge.ring_segments = 12
	Shapes.add(self, edge, Vector3(0, 0.075, 0), _cloth(cloth)).scale = Vector3(1.0, 0.95, 0.82)
	_cushion(0.62, 0.12, 0.48, 0, 0.09, 0, Color("cfc4b2"), 0.3)
	_spot("rest", 0, 0.15, 0, 90)


func _build_laundry_basket() -> void:
	size = Vector3(0.48, 0.5, 0.38)
	_tube(0.17, 0.46, 0, 0.23, 0, _cloth(_main(Color("a58a64"))), 0.22).scale.z = 0.8
	for y: float in [0.1, 0.22, 0.34, 0.44]:
		_tube(0.172 + y * 0.115, 0.022, 0, y, 0, _cloth(_main(Color("a58a64")).darkened(0.2))).scale.z = 0.8
	Clutter.heap(self, _on(0, 0.4, 0), 0.4, _dice, 3)


## Whatever didn't make it into the basket.
func _build_clothes() -> void:
	in_the_way = false
	size = Vector3(0.6, 0.18, 0.5)
	Clutter.heap(self, _on(0, 0, 0), 0.5, _dice, 3)


# ---------- bathroom ----------
func _build_bathtub() -> void:
	size = Vector3(1.7, 0.56, 0.78)
	_box(1.68, 0.5, 0.76, 0, 0.26, 0, _glaze(WHITE), 0.05)
	for x: float in [-0.8, 0.8]:
		_box(0.1, 0.06, 0.78, x, 0.53, 0, _glaze(WHITE), 0.028)
	for z: float in [-0.34, 0.34]:
		_box(1.7, 0.06, 0.1, 0, 0.53, z, _glaze(WHITE), 0.028)
	_box(1.5, 0.01, 0.58, 0, 0.508, 0, _glaze(Color("a9bcc0")))
	_tube(0.016, 0.22, 0.76, 0.66, 0, _metal())
	_box(0.17, 0.028, 0.03, 0.69, 0.77, 0, _metal())
	for i in 3:
		Clutter.bottle(self, _on(-0.7 + i * 0.1, 0.56, -0.34), _any_color(0.6), _dice.randf_range(0.15, 0.22))
	Shapes.drape(self, PackedVector2Array([Vector2(0.18, 0.5), Vector2(0.27, 0.565), Vector2(0.36, 0.57), Vector2(0.405, 0.54), Vector2(0.41, 0.1)]), 0.42,
		Vector3(0.2, 0, 0), _cloth(Color("8aa39c")), 0.01)


func _build_toilet() -> void:
	size = Vector3(0.42, 0.8, 0.68)
	var white := _glaze(WHITE)
	Shapes.loft(self, [[0.0, 0.11, 0.17, 0, 0.02, 2.4], [0.1, 0.1, 0.15, 0, 0.02, 2.4], [0.24, 0.13, 0.17, 0, 0.05], [0.36, 0.185, 0.23, 0, 0.09], [0.4, 0.19, 0.235, 0, 0.09]], Vector3.ZERO, white, 20)
	Shapes.loft(self, [[0.402, 0.195, 0.24, 0, 0.09], [0.42, 0.195, 0.24, 0, 0.09], [0.43, 0.17, 0.21, 0, 0.09]], Vector3.ZERO, white, 20)
	_box(0.4, 0.36, 0.17, 0, 0.58, -0.24, white, 0.03)
	_box(0.42, 0.035, 0.19, 0, 0.775, -0.24, white, 0.014)
	_tube(0.022, 0.012, 0, 0.797, -0.24, _metal())
	Clutter.paper_roll(self, _on(0.1, 0.79, -0.24).scaled_local(Vector3.ONE * 0.5))


func _build_basin() -> void:
	size = Vector3(0.75, 0.85, 0.46)
	var tint := _main(Color("6d8791"))
	_box(0.7, 0.78, 0.42, 0, 0.4, -0.01, tint)
	for x: float in [-0.175, 0.175]:
		_box(0.335, 0.66, 0.02, x, 0.42, 0.205, tint.lightened(0.1))
		_ball(0.013, x * 0.18, 0.58, 0.225, _metal())
	_box(0.76, 0.045, 0.47, 0, 0.827, 0, _glaze(WHITE), 0.018)
	_tube(0.16, 0.012, 0, 0.849, 0.03, _glaze(Color("b5bcbd")), 0.19).scale.z = 0.72
	_tube(0.013, 0.17, 0, 0.93, -0.16, _metal())
	_box(0.026, 0.024, 0.13, 0, 1.01, -0.11, _metal())
	_box(0.6, 0.8, 0.025, 0, 1.6, -0.215, _metal(Color("8b8f92")))
	_box(0.55, 0.75, 0.01, 0, 1.6, -0.2, _glaze(Color("93a3a6")))
	Clutter.mug(self, _on(-0.28, 0.85, -0.1), Color("5d7f86"))
	for i in 2:
		_box(0.008, 0.17, 0.008, -0.285 + i * 0.02, 0.96, -0.1, [Color("c94f4f"), Color("4f7fc9")][i]).rotation.z = 0.2 - 0.4 * i
	Clutter.bottle(self, _on(0.28, 0.85, -0.1), Color("d9d4c6"), 0.17)
	Clutter.bottle(self, _on(0.3, 0.85, 0.02), Color("6d9a8c"), 0.11)


func _build_towels() -> void:
	in_the_way = false
	size = Vector3(0.6, 0.7, 0.1)
	_tube(0.009, 0.62, 0, 0, 0.06, _metal()).rotation.z = PI / 2
	for part: Array in [[-0.14, 0.27, _main(Color("7f9aa3")), 0.52], [0.16, 0.24, Color("d6cfc0"), 0.42]]:
		Shapes.drape(self, PackedVector2Array([Vector2(0.045, -part[3] * 0.8), Vector2(0.046, -0.02), Vector2(0.06, 0.013), Vector2(0.075, -0.02), Vector2(0.08, -part[3])]), part[1],
			Vector3(part[0], 0, 0), _cloth(part[2]), 0.006)


# ---------- office ----------
func _build_desk() -> void:
	_table(1.5, 0.74, 0.7, _main(WOOD))
	_box(0.62, 0.37, 0.025, 0, 1.08, -0.18, BLACK, 0.008)
	Shapes.slab(self, Vector3(0.58, 0.33, 0.005), Vector3(0, 1.08, -0.165), Shapes.paint(Color("3a7bd5"), 0.5))
	_box(0.05, 0.16, 0.04, 0, 0.82, -0.195, BLACK)
	_box(0.24, 0.012, 0.17, 0, 0.746, -0.18, BLACK)
	Clutter.keyboard(self, _on(-0.02, 0.74, 0.12, 2.5))
	Clutter.mouse(self, _on(0.33, 0.74, 0.14, -4))
	Clutter.mug(self, _on(0.52, 0.74, 0.06), Color("b0392b"))
	Clutter.papers(self, _on(-0.45, 0.74, 0.14, 12), 5, _dice)
	Clutter.books(self, _on(0.58, 0.74, -0.18, 15), 3, _dice)
	Clutter.headphones(self, _on(-0.33, 0.74, -0.05, 40))
	Clutter.phone(self, _on(0.42, 0.74, 0.27, 70))
	for i in 5:  # pens in a pot
		_box(0.007, 0.15, 0.007, 0.36 + 0.012 * cos(i * 1.3), 0.83, -0.2 + 0.012 * sin(i * 1.3), _any_color(0.8)).rotation = Vector3(0.12 * cos(i * 2.0), 0, 0.12 * sin(i * 2.0))
	_tube(0.036, 0.09, 0.36, 0.785, -0.2, _metal(Color("4b4e55")))
	Clutter.cable(self, _on(0, 0, 0, 0), PackedVector3Array([Vector3(0.02, 0.76, -0.25), Vector3(0.05, 0.75, -0.33), Vector3(0.06, 0.6, -0.36), Vector3(0.16, 0.25, -0.35),
		Vector3(0.3, 0.02, -0.33), Vector3(0.52, 0.01, -0.36)]))


func _build_office_chair() -> void:
	size = Vector3(0.55, 0.95, 0.55)
	var cloth := _main(Color("2d3036"))
	for i in 5:
		var foot := _box(0.27, 0.025, 0.035, cos(i * TAU / 5) * 0.13, 0.075, sin(i * TAU / 5) * 0.13, BLACK)
		foot.rotation = Vector3(0, -i * TAU / 5, -0.1)
		_ball(0.028, cos(i * TAU / 5) * 0.25, 0.03, sin(i * TAU / 5) * 0.25, BLACK)
	_tube(0.028, 0.32, 0, 0.25, 0, _metal())
	_cushion(0.52, 0.12, 0.5, 0, 0.45, 0.01, cloth, 0.7)
	_cushion(0.47, 0.1, 0.56, 0, 0.8, -0.215, cloth, 0.6).rotation.x = PI / 2 - 0.1
	for x: float in [-0.27, 0.27]:
		_box(0.03, 0.22, 0.04, x, 0.55, -0.02, BLACK)
		_box(0.055, 0.028, 0.26, x, 0.67, 0.0, BLACK, 0.012)
	Shapes.drape(self, PackedVector2Array([Vector2(-0.3, 0.42), Vector2(-0.29, 0.98), Vector2(-0.24, 1.09), Vector2(-0.17, 1.05), Vector2(-0.14, 0.78)]), 0.4,
		Vector3(0.02, 0, 0), _cloth(Color("5a6d5b")), 0.02)
	_spot("sit", 0, 0.48, 0.02)


func _build_bookshelf() -> void:
	size = Vector3(1.0, 1.9, 0.3)
	var wood := _main(WOOD)
	_box(1.0, 1.88, 0.012, 0, 0.95, -0.142, _wood(wood.darkened(0.3)))
	for x: float in [-0.488, 0.488]:
		_box(0.024, 1.9, 0.3, x, 0.95, 0, _wood(wood))
	for shelf in 6:
		var y := 0.03 + shelf * 0.374
		_box(0.97, 0.024, 0.29, 0, minf(y, 1.885), 0, _wood(wood))
		if shelf == 5:
			break
		var x := -0.455
		while x < 0.4:
			var roll := _dice.randf()
			if roll < 0.06 and x < 0.2:
				Clutter.books(self, _on(x + 0.13, y + 0.012, 0.01, 90), 3, _dice)
				x += 0.27
			elif roll < 0.1 and x < 0.3:
				[Clutter.little_plant, Clutter.frame][_dice.randi() % 2].call(self, _on(x + 0.1, y + 0.012, 0.02, 0), _dice)
				x += 0.2
			elif roll < 0.13 and x < 0.3:
				Clutter.vase(self, _on(x + 0.08, y + 0.012, 0), _any_color(0.5), _dice.randf_range(0.16, 0.26))
				x += 0.16
			else:
				var thick := _dice.randf_range(0.018, 0.05)
				var tall := _dice.randf_range(0.18, 0.3)
				var deep := _dice.randf_range(0.14, 0.2)
				var lean := 0.0 if _dice.randf() < 0.85 else _dice.randf_range(0.06, 0.2)
				_box(thick - 0.002, tall, deep, x + thick / 2 + lean * tall / 2, y + 0.012 + tall / 2, _dice.randf_range(-0.03, 0.01),
					Color.from_hsv(_dice.randf(), _dice.randf_range(0.15, 0.65), _dice.randf_range(0.2, 0.75))).rotation.z = -lean
				x += thick + lean * tall * 0.9


## A few boxes that were going to be unpacked some day.
func _build_boxes() -> void:
	size = Vector3(0.6, 0.62, 0.45)
	Clutter.cardboard_box(self, _on(0, 0, 0, 0), Vector3(0.56, 0.36, 0.42), false)
	Clutter.cardboard_box(self, _on(-0.04, 0.36, 0.01, 11), Vector3(0.42, 0.24, 0.32))


func _build_backpack() -> void:
	size = Vector3(0.34, 0.46, 0.26)
	var cloth := _main(Color("3c4a5e"))
	Shapes.loft(self, [[0.0, 0.14, 0.09, 0, 0, 3.2], [0.08, 0.165, 0.115, 0, 0, 3.0], [0.26, 0.155, 0.1, 0, -0.01, 2.8], [0.4, 0.12, 0.07, 0, -0.025, 2.5], [0.45, 0.06, 0.035, 0, -0.03]], Vector3.ZERO, _cloth(cloth), 20)
	_cushion(0.25, 0.08, 0.21, 0, 0.15, 0.105, cloth.lightened(0.1), 0.5).rotation.x = PI / 2
	Clutter.cable(self, _on(0, 0, 0, 0), PackedVector3Array([Vector3(0.1, 0.4, -0.08), Vector3(0.16, 0.3, -0.14), Vector3(0.17, 0.12, -0.15), Vector3(0.12, 0.03, -0.12)]), cloth.darkened(0.3))


# ---------- living room ----------
func _sofa(w: float, seats: int, cloth: Color) -> void:
	size = Vector3(w, 0.82, 0.9)
	_box(w - 0.06, 0.2, 0.8, 0, 0.2, 0, _cloth(cloth.darkened(0.18)), 0.03)
	_box(w - 0.12, 0.58, 0.2, 0, 0.52, -0.34, _cloth(cloth), 0.08)
	for x: float in [-1, 1]:
		_box(0.19, 0.5, 0.87, x * (w / 2 - 0.095), 0.36, 0.005, _cloth(cloth), 0.08)
		for z: float in [-0.35, 0.35]:
			_tube(0.022, 0.1, x * (w / 2 - 0.12), 0.05, z, _wood(DARK_WOOD), 0.03)
	var inner := w - 0.36
	for i in seats:
		var x := (i + 0.5) * inner / seats - inner / 2
		_cushion(inner / seats + 0.012, 0.2, 0.72, x, 0.385, 0.1 + _dice.randf_range(-0.012, 0.012), cloth.lightened(0.07), 0.75)
		_cushion(inner / seats + 0.01, 0.19, 0.44, x, 0.63, -0.17, cloth.lightened(0.07), 0.5).rotation = Vector3(PI / 2 - 0.22, _dice.randf_range(-0.04, 0.04), 0)
		_spot("sit", x, 0.46, 0.1)


## A blanket thrown over the back of a sofa and down its seat.
func _throw(x: float, tint: Color, wide_: float) -> void:
	Shapes.drape(self, PackedVector2Array([Vector2(-0.47, 0.36), Vector2(-0.465, 0.76), Vector2(-0.39, 0.85), Vector2(-0.27, 0.875), Vector2(-0.13, 0.84), Vector2(-0.04, 0.6),
		Vector2(0.02, 0.515), Vector2(0.28, 0.5), Vector2(0.44, 0.49), Vector2(0.485, 0.42), Vector2(0.49, 0.24)]), wide_, Vector3(x, 0, 0), _cloth(tint), 0.022).rotation.y = 0.05


func _build_couch() -> void:
	_sofa(2.2, 3, _main(Color("7d3f3c")))
	_throw(0.62, Color("c3b697"), 0.62)
	_cushion(0.44, 0.17, 0.44, -0.72, 0.64, 0.0, Color("c29a45")).rotation = Vector3(PI / 2 - 0.45, 0.35, 0.15)
	_cushion(0.4, 0.16, 0.4, -0.42, 0.62, 0.06, Color("5d7280")).rotation = Vector3(PI / 2 - 0.5, -0.12, -0.2)
	Clutter.remote(self, _on(0.12, 0.49, 0.22, 55))


func _build_armchair() -> void:
	_sofa(0.95, 1, _main(Color("50705f")))
	if _dice.randf() < 0.5:
		_throw(0.12, _any_color(0.35), 0.42)
	else:
		_cushion(0.38, 0.15, 0.38, 0.08, 0.62, 0.02, _any_color(0.5)).rotation = Vector3(PI / 2 - 0.45, 0.2, 0.1)


func _build_coffee_table() -> void:
	_table(1.1, 0.42, 0.6, _main(DARK_WOOD))
	_box(0.92, 0.018, 0.44, 0, 0.14, 0, _wood(_main(DARK_WOOD)))
	Clutter.books(self, _on(-0.28, 0.42, 0.03, 12), 4, _dice, true)
	Clutter.books(self, _on(0.1, 0.149, 0.02), 3, _dice)
	Clutter.mug(self, _on(0.32, 0.42, 0.12), WHITE)
	Clutter.remote(self, _on(0.1, 0.42, 0.16, -35))
	Clutter.candle(self, _on(0.06, 0.42, -0.12))
	Clutter.plate(self, _on(0.38, 0.42, -0.1).scaled_local(Vector3(0.7, 1, 0.7)))
	for i in 5:
		_box(0.012, 0.007, 0.01, 0.38 + 0.03 * cos(i * 2.2), 0.44, -0.1 + 0.03 * sin(i * 2.2), Color("a97a45")).rotation.y = i


func _build_tv() -> void:
	size = Vector3(1.6, 1.3, 0.4)
	var wood := _main(DARK_WOOD)
	_box(1.6, 0.03, 0.42, 0, 0.445, 0, _wood(wood.lightened(0.05)))
	_box(1.56, 0.36, 0.39, 0, 0.25, -0.005, _wood(wood))
	_drawers(1.56, 0.08, 0.34, 0.19, 3, 1, wood.lightened(0.15))
	_box(0.4, 0.014, 0.22, 0.02, 0.467, -0.03, BLACK)
	_box(0.07, 0.1, 0.03, 0.02, 0.51, -0.05, BLACK)
	_box(1.36, 0.79, 0.035, 0.02, 0.91, -0.05, _glaze(BLACK), 0.006)
	_box(1.33, 0.75, 0.004, 0.02, 0.913, -0.031, _glaze(Color("0a0b0f")))
	_box(0.72, 0.055, 0.07, 0.02, 0.488, 0.1, BLACK, 0.015)
	Clutter.controller(self, _on(-0.58, 0.46, 0.08, 25))
	Clutter.books(self, _on(0.62, 0.46, 0.02), 2, _dice)
	Clutter.little_plant(self, _on(-0.72, 0.46, -0.06), _dice)
	Clutter.cable(self, _on(0, 0, 0, 0), PackedVector3Array([Vector3(0.2, 0.62, -0.08), Vector3(0.24, 0.48, -0.16), Vector3(0.32, 0.3, -0.215), Vector3(0.42, 0.03, -0.215), Vector3(0.8, 0.01, -0.2), Vector3(0.9, 0.02, -0.12)]))


func _build_rug() -> void:
	in_the_way = false
	size = Vector3(2.6, 0.02, 1.8)
	var tint := _main(Color("9a4a3e"))
	_box(2.6, 0.012, 1.74, 0, 0.006, 0, _cloth(tint.darkened(0.25)), 0.004)
	_box(2.48, 0.013, 1.62, 0, 0.0065, 0, _cloth(tint.lightened(0.42)), 0.004)
	_box(2.4, 0.014, 1.54, 0, 0.007, 0, _cloth(tint), 0.004)
	for i in 9:  # a worn pattern down the middle
		var x := -1.04 + i * 0.26
		_box(0.15, 0.017, 0.15, x, 0.0085, 0, _cloth(tint.lightened(0.3 if i % 2 else 0.12)), 0.004).rotation.y = PI / 4
		for z: float in [-0.48, 0.48]:
			_box(0.09, 0.017, 0.09, x, 0.0085, z, _cloth(tint.lightened(0.2)), 0.004).rotation.y = PI / 4
	for i in 58:  # fringe
		for x: float in [-1.0, 1.0]:
			Shapes.slab(self, Vector3(_dice.randf_range(0.04, 0.07), 0.004, 0.008), Vector3(x * 1.325, 0.004, -0.86 + i * 0.03), _cloth(Color("c9bfa8"))).rotation.y = _dice.randf_range(-0.35, 0.35)


## A small mat: `wide` along x, by a bit more than half that.
func _build_mat() -> void:
	in_the_way = false
	size = Vector3(wide, 0.02, minf(wide * 0.6, 0.85))
	var tint := _main(Color("6a5f52"))
	_box(size.x, 0.014, size.z, 0, 0.007, 0, _cloth(tint), 0.005)
	_box(size.x - 0.08, 0.016, size.z - 0.08, 0, 0.008, 0, _cloth(tint.lightened(0.14)), 0.005)


func _build_runner() -> void:
	in_the_way = false
	size = Vector3(wide, 0.02, 0.72)
	var tint := _main(Color("5d6a78"))
	_box(wide, 0.012, 0.72, 0, 0.006, 0, _cloth(tint), 0.004)
	for z: float in [-0.29, 0.29]:
		_box(wide - 0.06, 0.014, 0.03, 0, 0.007, z, _cloth(tint.lightened(0.4)), 0.004)
	for i in int(wide / 0.4):
		_box(0.13, 0.014, 0.13, -wide / 2 + 0.25 + i * 0.4, 0.007, 0, _cloth(tint.lightened(0.22)), 0.004).rotation.y = PI / 4


func _build_plant() -> void:
	size = Vector3(0.42, 1.25, 0.42)
	_tube(0.13, 0.32, 0, 0.17, 0, _main(Color("a9654a")), 0.17)
	_tube(0.18, 0.045, 0, 0.32, 0, _main(Color("a9654a")).lightened(0.05))
	_tube(0.155, 0.01, 0, 0.34, 0, Color("2b2018"))
	_tube(0.19, 0.02, 0, 0.01, 0, _main(Color("a9654a")).darkened(0.2))
	for stem in 5:
		var turn := stem * 2.4 + _dice.randf()
		var lean := Basis.from_euler(Vector3(0.16 * cos(turn), 0, -0.16 * sin(turn)))
		var tall := _dice.randf_range(0.45, 0.85)
		_tube(0.009, tall, 0, 0, 0, Color("5d5a35"), 0.006).transform = Transform3D(lean, Vector3(0.05 * sin(turn), 0.33, 0.05 * cos(turn))) * Transform3D(Basis.IDENTITY, Vector3(0, tall / 2, 0))
		for i in 6:
			var up := tall * (0.35 + 0.13 * i)
			var from := Transform3D(lean, Vector3(0.05 * sin(turn), 0.33, 0.05 * cos(turn))) * Vector3(0, up, 0)
			Clutter.leaf(self, Transform3D(Basis(Vector3.UP, turn + i * 2.2), from), _dice.randf_range(0.2, 0.32), _dice.randf_range(0.035, 0.055), _dice.randf_range(0.9, 1.7),
				Color("3f6b38").lightened(_dice.randf() * 0.16).lerp(Color("8a7a3a"), 0.6 if _dice.randf() < 0.06 else 0.0))


func _build_picture() -> void:
	in_the_way = false
	size = Vector3(0.8, 0.55, 0.03)
	_box(0.8, 0.55, 0.03, 0, 0, 0, _wood(DARK_WOOD))
	_box(0.73, 0.48, 0.01, 0, 0, 0.012, Color("ded9cb"))
	_box(0.57, 0.34, 0.01, 0, 0, 0.0135, Color("97acb6"))
	var hills := _main(Color("5f7f58"))
	for i in 7:  # a painting of some hills
		var h := 0.2 - i * 0.026
		var tilt := _dice.randf_range(-0.05, 0.05)
		_box(0.56 - absf(tilt) * 0.4, 0.05, 0.01, 0, h - 0.17 - 0.012, 0.0138 + i * 0.0002, hills.lerp(Color("97acb6"), 0.65 - i * 0.1).darkened(0.05 * i), 0.0)
	_tube(0.028, 0.01, 0.15, 0.1, 0.0142, Color("dcc08a")).rotation.x = PI / 2


## A cluster of small frames, hung by eye.
func _build_pictures() -> void:
	in_the_way = false
	size = Vector3(1.0, 0.8, 0.03)
	for part: Array in [[-0.3, 0.14, 0.26, 0.34], [0.06, 0.22, 0.32, 0.24], [0.02, -0.12, 0.22, 0.28], [0.34, -0.02, 0.24, 0.3], [-0.29, -0.23, 0.3, 0.22]]:
		var hang := _dice.randf_range(-0.03, 0.03)
		_box(part[2], part[3], 0.022, part[0], part[1], 0, _wood([DARK_WOOD, BLACK, WHITE][_dice.randi() % 3])).rotation.z = hang
		_box(part[2] - 0.035, part[3] - 0.035, 0.01, part[0], part[1], 0.0085, Color("dfdacd")).rotation.z = hang
		_box(part[2] - 0.1, part[3] - 0.1, 0.01, part[0], part[1], 0.01, _any_color(0.45).darkened(0.2)).rotation.z = hang


func _build_curtains() -> void:
	in_the_way = false
	size = Vector3(wide + 0.6, 2.25, 0.14)
	_tube(0.013, wide + 0.75, 0, 2.27, 0.08, _metal(Color("6b5d4c"))).rotation.z = PI / 2
	for side: float in [-1, 1]:
		_ball(0.024, side * (wide / 2 + 0.385), 2.27, 0.08, _metal(Color("6b5d4c")))
		var drawn := _dice.randf_range(0.28, 0.42)
		Shapes.pleats(self, drawn, 2.2, Vector3(side * (wide / 2 + 0.24 - drawn / 2 + 0.02), 2.26, 0.08), _cloth(_main(Color("8d8a7c"))), 0.032)


## A roller blind that isn't quite straight.
func _build_blind() -> void:
	in_the_way = false
	size = Vector3(wide + 0.1, 0.5, 0.06)
	_tube(0.028, wide + 0.1, 0, 0, 0.04, _cloth(_main(Color("c4b99f")))).rotation.z = PI / 2
	_box(wide + 0.06, 0.38, 0.004, 0, -0.19, 0.045, _cloth(_main(Color("c4b99f"))), 0.0).rotation.z = 0.008
	_box(wide + 0.06, 0.022, 0.012, 0, -0.38, 0.045, WHITE).rotation.z = 0.008


func _build_basket() -> void:
	size = Vector3(0.46, 0.34, 0.46)
	var straw := _main(Color("9c7d52"))
	_tube(0.18, 0.28, 0, 0.14, 0, _cloth(straw), 0.22)
	for y: float in [0.04, 0.11, 0.18, 0.25]:
		_tube(0.183 + y * 0.145, 0.018, 0, y, 0, _cloth(straw.darkened(0.18)))
	Clutter.heap(self, _on(0, 0.2, 0), 0.32, _dice, 3)


func _build_side_table() -> void:
	size = Vector3(0.42, 0.55, 0.42)
	_tube(0.21, 0.025, 0, 0.54, 0, _wood(_main(WOOD)))
	_tube(0.025, 0.5, 0, 0.27, 0, _wood(_main(WOOD).darkened(0.2)))
	_tube(0.14, 0.02, 0, 0.01, 0, _wood(_main(WOOD).darkened(0.2)))
	Clutter.books(self, _on(-0.05, 0.553, 0.03), 2, _dice)
	Clutter.mug(self, _on(0.11, 0.553, -0.06), Color("6e8791"))


func _build_clock() -> void:
	in_the_way = false
	size = Vector3(0.32, 0.32, 0.04)
	_tube(0.16, 0.035, 0, 0, 0, BLACK).rotation.x = PI / 2
	_tube(0.145, 0.004, 0, 0, 0.018, Color("e3dfd2")).rotation.x = PI / 2
	for i in 12:
		_box(0.006, 0.02, 0.003, sin(i * TAU / 12) * 0.122, cos(i * TAU / 12) * 0.122, 0.021, BLACK, 0.0).rotation.z = -i * TAU / 12


# ---------- kitchen ----------
func _base_cabinet() -> void:
	size = Vector3(1.2, 0.92, 0.62)
	var tint := _main(Color("58707a"))
	_box(1.2, 0.8, 0.57, 0, 0.48, -0.01, tint.darkened(0.1))
	_box(1.16, 0.1, 0.5, 0, 0.05, -0.02, BLACK)
	for x: float in [-0.3, 0.3]:
		_box(0.585, 0.55, 0.02, x, 0.4, 0.285, tint.lightened(0.08))
		_box(0.44, 0.4, 0.006, x, 0.4, 0.297, tint.lightened(0.02))
		_box(0.585, 0.15, 0.02, x, 0.77, 0.285, tint.lightened(0.08))
		_box(0.12, 0.012, 0.022, x, 0.77, 0.305, _metal())
		_box(0.012, 0.12, 0.022, x * 0.2, 0.58, 0.305, _metal())
	_box(1.2, 0.035, 0.63, 0, 0.9, 0.01, _glaze(Color("b7ada0")))
	_box(1.2, 0.09, 0.015, 0, 0.96, -0.295, _glaze(Color("b7ada0")))


func _build_counter() -> void:
	_base_cabinet()
	_spot("stand", 0, 0, 0.65, 180)
	if _dice.randf() < 0.5:
		Clutter.kettle(self, _on(-0.42, 0.918, -0.1, 30))
		Clutter.paper_roll(self, _on(-0.18, 0.918, -0.18))
		Clutter.packet(self, _on(0.4, 0.918, -0.17, 8), Color("b98a3e"))
		Clutter.packet(self, _on(0.24, 0.918, -0.19, -14), Color("50789a"), Vector3(0.14, 0.23, 0.06))
		Clutter.mug(self, _on(-0.3, 0.918, 0.1), Color("5f7d72"))
		Clutter.mug(self, _on(0.1, 0.918, 0.02), Color("cfc7b8"))
		Clutter.papers(self, _on(0.38, 0.918, 0.13, 20), 3, _dice)
	else:
		Clutter.toaster(self, _on(0.36, 0.918, -0.12, -6))
		Clutter.knife_block(self, _on(-0.5, 0.918, -0.15, 15))
		Clutter.chopping_board(self, _on(-0.24, 0.92, -0.21, 0))
		for i in 3:
			Clutter.jar(self, _on(-0.04 + i * 0.105, 0.918, -0.2), [Color("b9a27c"), Color("8a6a4a"), Color("c9c1ad")][i])
		Clutter.bottle(self, _on(0.12, 0.918, -0.08), Color("6b6a2f"), 0.27)
		Clutter.plate(self, _on(-0.2, 0.918, 0.1))
		_box(0.1, 0.03, 0.08, -0.2, 0.945, 0.1, Color("b5895a"), 0.012).rotation.y = 0.5  # a slice of toast


func _build_sink_counter() -> void:
	_base_cabinet()
	_spot("stand", 0, 0, 0.65, 180)
	_box(0.6, 0.012, 0.4, 0.05, 0.917, 0.01, _metal())
	_box(0.34, 0.013, 0.32, 0.16, 0.918, 0.01, _metal(Color("6d7276")))
	_tube(0.014, 0.25, 0.1, 1.04, -0.22, _metal())
	_box(0.026, 0.024, 0.19, 0.1, 1.165, -0.135, _metal())
	Clutter.dish_rack(self, _on(-0.36, 0.918, 0.0, 0), _dice)
	Clutter.bottle(self, _on(0.44, 0.918, -0.2), Color("5c9a6a"), 0.2)
	_box(0.09, 0.03, 0.06, 0.46, 0.934, -0.08, _cloth(Color("c9b23c"))).rotation.y = 0.4
	Clutter.plate(self, _on(0.14, 0.93, 0.03))
	Clutter.plate(self, _on(0.18, 0.945, 0.0).scaled_local(Vector3(0.8, 1, 0.8)))
	Clutter.mug(self, _on(0.27, 0.925, -0.08), Color("8c5a4a"))


func _build_stove() -> void:
	size = Vector3(0.62, 0.93, 0.62)
	_box(0.61, 0.89, 0.58, 0, 0.455, -0.01, _metal())
	_box(0.62, 0.022, 0.61, 0, 0.912, 0, _glaze(BLACK))
	_box(0.56, 0.46, 0.025, 0, 0.42, 0.29, _metal(Color("8f959b")))
	_box(0.44, 0.28, 0.006, 0, 0.42, 0.304, _glaze(BLACK))
	_tube(0.011, 0.5, 0, 0.68, 0.335, _metal()).rotation.z = PI / 2
	for x: float in [-0.22, -0.1, 0.1, 0.22]:
		_tube(0.02, 0.025, x, 0.8, 0.29, BLACK).rotation.x = PI / 2
	for x: float in [-0.15, 0.15]:
		for z: float in [-0.14, 0.14]:
			_tube(0.095, 0.006, x, 0.925, z, Color("332b2b"))
			for turn: float in [0.0, PI / 2]:
				_box(0.21, 0.012, 0.012, x, 0.934, z, BLACK).rotation.y = turn
	Clutter.pot(self, _on(-0.15, 0.94, 0.14, 20), Color("a8372b"))
	Clutter.pan(self, _on(0.15, 0.94, -0.13, 150), Color("3b3c40"))
	Shapes.drape(self, PackedVector2Array([Vector2(0.322, 0.42), Vector2(0.322, 0.67), Vector2(0.335, 0.694), Vector2(0.35, 0.67), Vector2(0.354, 0.33)]), 0.24,
		Vector3(0.1, 0, 0), _cloth(Color("a7b0a0")), 0.006)
	_spot("stand", 0, 0, 0.65, 180)


func _build_wall_cabinet() -> void:
	in_the_way = false
	size = Vector3(1.2, 0.7, 0.34)
	var tint := _main(Color("58707a"))
	_box(1.2, 0.7, 0.31, 0, 0, -0.015, tint.darkened(0.1))
	for x: float in [-0.3, 0.3]:
		_box(0.585, 0.67, 0.02, x, 0, 0.15, tint.lightened(0.08))
		_box(0.44, 0.52, 0.006, x, 0, 0.162, tint.lightened(0.02))
		_box(0.012, 0.12, 0.022, x * 0.2, -0.22, 0.17, _metal())
	Clutter.cardboard_box(self, _on(0.3, 0.35, 0.0, 10), Vector3(0.36, 0.18, 0.24), false)
	Clutter.vase(self, _on(-0.3, 0.35, 0.0), Color("8c7a66"), 0.22)


func _build_fridge() -> void:
	size = Vector3(0.76, 1.85, 0.7)
	var tint := _main(Color("c2c5c4"))
	_box(0.75, 1.82, 0.62, 0, 0.93, -0.03, _glaze(tint.darkened(0.08)), 0.02)
	_box(0.75, 1.2, 0.05, 0, 0.65, 0.31, _glaze(tint), 0.02)
	_box(0.75, 0.56, 0.05, 0, 1.55, 0.31, _glaze(tint), 0.02)
	for part: Array in [[1.05, 0.34], [1.42, 0.24]]:
		_box(0.024, part[1], 0.024, -0.31, part[0], 0.365, _metal(Color("8b9095")))
	# Everything a family sticks on a fridge.
	for note: Array in [[0.13, 1.6, 0.15, 0.2, Color("ddd8c8")], [0.0, 1.2, 0.21, 0.15, Color("cfd6d2")], [0.2, 1.12, 0.1, 0.13, Color("d8c65c")], [-0.12, 1.02, 0.1, 0.15, Color("c98f86")], [0.24, 0.95, 0.09, 0.12, Color("8fa9b8")], [-0.08, 1.62, 0.08, 0.08, Color("7fa06b")]]:
		_box(note[2], note[3], 0.003, note[0], note[1], 0.337, note[4], 0.0).rotation.z = _dice.randf_range(-0.12, 0.12)
		_tube(0.012, 0.008, note[0], note[1] + note[3] * 0.4, 0.34, _any_color(0.9)).rotation.x = PI / 2
	Clutter.packet(self, _on(-0.2, 1.84, 0.0, 12), Color("8d5a4a"))
	Clutter.basket_of(self, _on(0.14, 1.84, -0.02), _dice)


func _build_dining_table() -> void:
	_table(1.6, 0.75, 0.95, _main(WOOD).lightened(0.08))
	Clutter.fruit_bowl(self, _on(0.03, 0.75, -0.03), _dice)
	Clutter.papers(self, _on(-0.5, 0.75, 0.18, 24), 4, _dice)
	Clutter.mug(self, _on(-0.3, 0.75, 0.24), Color("7a8f98"))
	Clutter.glass(self, _on(0.42, 0.75, 0.22))
	Clutter.plate(self, _on(0.5, 0.75, -0.2))
	Clutter.jar(self, _on(0.22, 0.75, -0.12).scaled_local(Vector3.ONE * 0.6), WHITE)
	Clutter.jar(self, _on(0.27, 0.75, -0.1).scaled_local(Vector3.ONE * 0.55), Color("6b5a48"))


func _build_chair() -> void:
	size = Vector3(0.44, 0.92, 0.44)
	var wood := _main(WOOD)
	_box(0.44, 0.03, 0.43, 0, 0.455, 0.005, _wood(wood.lightened(0.1)))
	for x: float in [-0.19, 0.19]:
		_box(0.036, 0.45, 0.036, x, 0.225, 0.185, _wood(wood))
		_box(0.036, 0.94, 0.036, x, 0.465, -0.195, _wood(wood)).rotation.x = -0.035
		_box(0.022, 0.022, 0.36, x, 0.2, 0, _wood(wood))
	for y: float in [0.6, 0.73, 0.86]:
		_box(0.36, 0.055, 0.02, 0, y, -0.195 - (y - 0.46) * 0.035, _wood(wood))
	var roll := _dice.randf()
	if roll < 0.6:
		_cushion(0.41, 0.05, 0.39, 0, 0.485, 0.01, Color("8b8f7f"), 0.5)
	if roll < 0.3:  # somebody's cardigan
		Shapes.drape(self, PackedVector2Array([Vector2(-0.25, 0.42), Vector2(-0.245, 0.88), Vector2(-0.205, 0.95), Vector2(-0.165, 0.9), Vector2(-0.15, 0.56)]), 0.42, Vector3.ZERO, _cloth(Color("6c4f58")), 0.016)
	_spot("sit", 0, 0.47, 0.02)


func _build_trash_can() -> void:
	size = Vector3(0.34, 0.62, 0.34)
	_tube(0.135, 0.56, 0, 0.28, 0, _metal(_main(Color("7f868c"))), 0.165)
	_tube(0.168, 0.05, 0, 0.565, 0, _cloth(Color("c9c9c4")), 0.176)
	_tube(0.155, 0.01, 0, 0.592, 0, BLACK)
	for i in 3:
		_ball(0.05, cos(i * 2.2) * 0.07, 0.59, sin(i * 2.2) * 0.07, _any_color(0.2)).scale = Vector3(1, 0.7, 0.9)


## Shopping that still has to be put away.
func _build_grocery_bag() -> void:
	size = Vector3(0.3, 0.36, 0.2)
	Shapes.loft(self, [[0.0, 0.14, 0.085, 0, 0, 5.0], [0.14, 0.145, 0.09, 0, 0, 4.0], [0.34, 0.15, 0.095, 0, 0, 5.0]], Vector3.ZERO, Clutter.CARDBOARD.lightened(0.1), 20)
	Clutter.bottle(self, _on(-0.07, 0.24, 0.01), Color("7a9a6a"), 0.24)
	Clutter.packet(self, _on(0.05, 0.2, 0.0, 10), Color("ab4c3b"), Vector3(0.13, 0.24, 0.05))


# ---------- hall ----------
func _build_bench() -> void:
	_table(1.1, 0.46, 0.36, _main(WOOD))
	_box(0.98, 0.02, 0.28, 0, 0.12, 0, _wood(_main(WOOD)))
	_cushion(1.04, 0.07, 0.34, 0, 0.485, 0, Color("77806f"), 0.8)
	Clutter.pair_of_shoes(self, _on(-0.34, 0.13, 0.0, 180), Color("3a4557"), _dice)
	Clutter.pair_of_shoes(self, _on(0.0, 0.13, 0.01, 180), Color("8a5a3c"), _dice)
	Clutter.pair_of_shoes(self, _on(0.33, 0.13, 0.0, 180), Color("b9b4a8"), _dice, 0.9)
	Clutter.heap(self, _on(0.36, 0.5, 0.0), 0.26, _dice, 2)


func _build_shoes() -> void:
	in_the_way = false
	size = Vector3(0.3, 0.12, 0.3)
	Clutter.pair_of_shoes(self, _on(0, 0, 0, 0), _main(Color("4a4a4c")), _dice)


func _build_coat_rack() -> void:
	in_the_way = false
	size = Vector3(1.0, 1.0, 0.25)
	_box(1.0, 0.1, 0.022, 0, 0, 0.011, _wood(_main(WOOD)))
	for i in 5:
		var x := -0.4 + i * 0.2
		_tube(0.008, 0.07, x, -0.01, 0.05, _metal()).rotation.x = PI / 2 - 0.4
		if i == 3:
			continue
		var tint: Color = [Color("39424e"), Color("7b6a4a"), Color("6d3a38"), Color.BLACK, Color("4e5a46")][i]
		var tall := _dice.randf_range(0.7, 0.98)
		var z := 0.09 + 0.02 * (i % 2)
		Shapes.loft(self, [[-tall, 0.15, 0.065, x, z, 2.6], [-tall * 0.55, 0.125, 0.06, x, z, 2.4], [-0.2, 0.12, 0.055, x, z], [-0.08, 0.075, 0.045, x, z - 0.01], [-0.01, 0.03, 0.025, x, z - 0.03]], Vector3.ZERO, _cloth(tint), 18)
		for side: float in [-1, 1]:
			Shapes.loft(self, [[-tall * 0.72, 0.034, 0.036, x + side * 0.125, z + 0.02], [-tall * 0.4, 0.04, 0.042, x + side * 0.125, z + 0.015], [-0.12, 0.035, 0.04, x + side * 0.085, z]], Vector3.ZERO, _cloth(tint.darkened(0.08)), 10)


func _build_console() -> void:
	_table(0.8, 0.78, 0.26, _main(WOOD))
	Clutter.little_plant(self, _on(-0.28, 0.78, 0), _dice)
	Clutter.frame(self, _on(0.26, 0.78, -0.02, 10), _dice)
	_tube(0.05, 0.03, 0.02, 0.795, 0.02, _glaze(Color("9aa7a0")), 0.075)
	_box(0.05, 0.006, 0.02, 0.02, 0.815, 0.02, _metal()).rotation.y = 0.7
	Clutter.papers(self, _on(-0.07, 0.78, 0.03, 80).scaled_local(Vector3(0.6, 1, 0.6)), 3, _dice)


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
